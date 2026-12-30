import SwiftUI

@MainActor @Observable
final class OnlineSession {
    private(set) var snapshot: RoomSnapshot?
    private(set) var seat: Seat? { didSet { Storage.save(seat, "place") } }
    var error: String?
    private(set) var busy = false
    private(set) var offline = false
    /// Écart entre l'horloge du serveur et celle du téléphone.
    private var skew = 0.0
    private let gateway: any RoomGateway
    /// Écarte une lecture partie avant une action et arrivée après.
    private var stamp = 0

    init(gateway: any RoomGateway) {
        self.gateway = gateway
        seat = Storage.load(Seat.self, "place")
    }

    func date(_ ms: Double?) -> Date? { ms.map { Date(timeIntervalSince1970: $0 / 1000 - skew) } }

    private func accept(_ s: RoomSnapshot) {
        skew = s.now / 1000 - Date.now.timeIntervalSince1970
        offline = false
        if let old = snapshot, Content(old) == Content(s) { return }
        withAnimation(.easeOut(duration: 0.25)) { snapshot = s }
    }

    /// Un instantané sans son heure, pour ne redessiner que les vrais changements.
    private struct Content: Equatable {
        let phase: RoomSnapshot.Phase, round: RoomSnapshot.Round?, players: [RoomSnapshot.Player], host: String, index: Int, settings: GameSettings
        init(_ s: RoomSnapshot) { phase = s.phase; round = s.round; players = s.players; host = s.hostId; index = s.roundIndex; settings = s.settings }
    }

    private func run(_ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        stamp += 1
        do { try await work(); error = nil } catch { handle(error, loud: true) }
    }

    private func handle(_ failure: any Error, loud: Bool) {
        guard let f = failure as? RoomFailure else { return }
        if f.isFinal { snapshot = nil; seat = nil; error = f.message }
        else if loud { error = f.message }
        else { offline = true }
    }

    func create(name: String, settings: GameSettings) async {
        await run { let (s, v) = try await gateway.create(name: name, settings: settings); seat = s; accept(v) }
    }
    func join(code: String, name: String) async {
        await run { let (s, v) = try await gateway.join(code: code, name: name); seat = s; accept(v) }
    }
    func send(_ action: RoomAction) async {
        guard let seat else { return }
        await run { accept(try await gateway.send(action, from: seat)) }
    }
    func leave() async {
        guard let old = seat else { return }
        seat = nil; snapshot = nil; error = nil
        try? await gateway.leave(old)
    }

    func follow() async {
        while !Task.isCancelled {
            if let seat, !busy {
                let sent = stamp
                do { let v = try await gateway.fetch(seat); if sent == stamp && self.seat == seat { accept(v) } }
                catch { if !Task.isCancelled { handle(error, loud: false) } }
            }
            try? await Task.sleep(for: .seconds(1.5))
        }
    }
}

struct OnlineView: View {
    @Bindable var session: OnlineSession
    let onQuit: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let s = session.snapshot {
                OnlineGame(session: session, s: s)
                    .gameChrome(quitMessage: "Tu perds ta place et tes points.") { Task { await session.leave() }; onQuit() }
            } else if session.seat != nil {
                Stage { Title("On retrouve ta partie…"); if session.offline { Note("Connexion impossible. Nouvel essai en cours.") } } actions: {
                    Button("Abandonner cette partie") { Task { await session.leave() }; onQuit() }.buttonStyle(QuietButton())
                }
            } else { OnlineEntry(session: session) }
        }
        .overlay(alignment: .top) {
            if session.offline && session.snapshot != nil {
                Text("Reconnexion…").font(.callout.bold()).foregroundStyle(Color.ink).padding(.horizontal, 14).padding(.vertical, 8).background(Color.gold, in: .capsule)
            }
        }
        .task(id: scenePhase) { if scenePhase == .active { await session.follow() } }
    }
}

private struct OnlineEntry: View {
    @Bindable var session: OnlineSession
    @State private var name = Storage.load(String.self, "mon-prenom") ?? ""
    @State private var code = ""
    @State private var creating = false
    @State private var settings = Storage.load(GameSettings.self, "reglages") ?? GameSettings()

    private var ready: Bool { !Rules.nameKey(name).isEmpty && (creating || code.count == 5) && !session.busy }

    var body: some View {
        Stage(color: .manipulateur) {
            Title(creating ? "Créer une partie" : "Rejoindre une partie")
            NameField(text: $name, prompt: "Ton prénom")
            if creating { SettingsForm(settings: $settings, players: nil, packs: Catalog.bundled.packs) }
            else {
                TextField("Code", text: $code, prompt: Text("Code à 5 lettres").foregroundStyle(Color.ink.opacity(0.55)))
                    .font(.poster(26)).foregroundStyle(Color.ink).tint(.bloodInk)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable)
                    .padding(.horizontal, 18).frame(minHeight: 62).paper(seed: 91)
                    .onChange(of: code) { _, c in
                        let clean = String(c.uppercased().filter { $0.isASCII && $0.isLetter }.prefix(5))
                        if clean != c { code = clean }
                    }
            }
        } actions: {
            if let e = session.error { Text(e).font(.callout.bold()).foregroundStyle(Color.gold).multilineTextAlignment(.center) }
            Button(creating ? "Créer la partie" : "Rejoindre") {
                Storage.save(name, "mon-prenom"); Storage.save(settings, "reglages")
                Task { if creating { await session.create(name: name, settings: settings) } else { await session.join(code: code, name: name) } }
            }
            .buttonStyle(GoldButton()).disabled(!ready)
            Button(creating ? "J'ai déjà un code" : "Créer une partie") { creating.toggle(); session.error = nil }.buttonStyle(QuietButton())
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct OnlineGame: View {
    let session: OnlineSession
    let s: RoomSnapshot
    @State private var seen = false

    private func send(_ a: RoomAction) { Task { await session.send(a) } }
    private var done: Bool { s.round?.done.contains(s.me) ?? false }

    var body: some View {
        content
            .id("\(s.phase.rawValue)-\(s.roundIndex)-\(s.round?.speakerId ?? "")-\(done)")
            .transition(.opacity)
            .alert("Oups", isPresented: .init(get: { session.error != nil }, set: { if !$0 { session.error = nil } })) { Button("OK") {} } message: { Text(session.error ?? "") }
    }

    @ViewBuilder private var content: some View {
        if s.phase == .lobby { lobby }
        else if s.phase == .journal {
            JournalScreen(ranking: ranking(gains: false), entries: s.journal, trophies: Trophy.all(s.players.compactMap { p in p.stats.map { (name: p.name, stats: $0) } })) {
                hostButton("Rejouer", .lobby, waiting: "peut relancer une partie.")
            }
        } else if let r = s.round {
            let scene = Scene(title: r.title, problem: r.problem, twist: r.twist, choices: r.solutions.map { .init(text: $0.text, risk: $0.risk) })
            switch s.phase {
            case .briefing where done, .vote where done, .accuse where done: waiting(r)
            case .briefing: briefing(r, scene)
            case .speaking: speaking(r, scene)
            case .debate:
                DebateScreen(scene: scene, end: session.date(r.debateEndsAt) ?? .now, seconds: s.settings.debateSeconds, twistVisible: r.twist != nil) {
                    if s.isHost { Button("Passer au vote") { send(.force) }.buttonStyle(GoldButton()) }
                }
            case .vote where r.role != nil:
                VoteScreen(title: "Que faites-vous ?", hint: "Ton vote est secret. En cas d'égalité, on ne tranche pas.", scene: scene) { send(.vote($0)) }
            case .accuse where r.role != nil:
                AccuseScreen(hint: "Le groupe a choisi \(letters[r.picked ?? 0]). Ton accusation est secrète.",
                             names: s.players.filter { $0.id != s.me }.map { (id: $0.id, name: $0.name) }, seats: r.seats) { send(.accuse($0)) }
            case .reveal:
                if let v = verdict(r) {
                    RevealScreen(verdict: v, scene: scene, cast: cast(scene)) {
                        hostButton(s.roundIndex + 1 < s.roundCount ? "Manche suivante" : "Voir le lendemain", .next, waiting: "lance la suite.")
                    }
                }
            default: waiting(r)
            }
        }
    }

    private var lobby: some View {
        Stage(color: .innocent) {
            Title("Le code de la partie")
            Text(s.code).font(.poster(54, .largeTitle)).tracking(8).lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(Color.ink).frame(maxWidth: .infinity).padding(.vertical, 18).paper(seed: 12)
                .accessibilityLabel("Code : \(s.code.map(String.init).joined(separator: " "))")
            ShareLink(item: "Rejoins ma partie de Manigo avec le code \(s.code)") { Text("Envoyer le code") }.buttonStyle(QuietButton())
            VStack(alignment: .leading, spacing: 4) {
                ForEach(s.players) { p in
                    HStack {
                        Text(p.name).font(.label(20))
                        if p.id == s.hostId { Text("a créé la partie").font(.callout).opacity(0.7) }
                        Spacer()
                        if s.isHost && p.id != s.me {
                            Button { send(.kick(p.id)) } label: { Image(systemName: "minus.circle").frame(width: 44, height: 44) }.accessibilityLabel("Retirer \(p.name)")
                        }
                    }
                    .frame(minHeight: 44)
                }
            }
        } actions: {
            if s.isHost {
                let missing = Rules.players.lowerBound - s.players.count
                Button(missing > 0 ? "Encore \(missing) joueur\(missing > 1 ? "s" : "") à attendre" : "Lancer la soirée") { send(.start) }
                    .buttonStyle(GoldButton()).disabled(missing > 0 || session.busy)
            } else { Note("\(s.name(s.hostId)) lance la partie quand tout le monde est là.") }
        }
    }

    /// Le même tirage sur tous les téléphones.
    private func cast(_ scene: Scene) -> [Face] { Face.cast("\(s.code)\(s.roundIndex)\(scene.title)", players: max(1, s.players.count)) }

    private func briefing(_ r: RoomSnapshot.Round, _ scene: Scene) -> some View {
        BriefingWithRole(progress: "Manche \(s.roundIndex + 1) sur \(s.roundCount)", scene: scene,
                         role: r.role.map { Role(kind: $0.kind, target: $0.target, allies: $0.allies.map(s.name)) },
                         portrait: cast(scene)[s.players.firstIndex { $0.id == s.me } ?? 0]) { send(.ready) }
    }

    private func speaking(_ r: RoomSnapshot.Round, _ scene: Scene) -> some View {
        let mine = r.speakerId == s.me
        return SpeakingScreen(title: mine ? "Tu as la parole" : "\(s.name(r.speakerId ?? "")) a la parole", scene: scene, end: session.date(r.speechEndsAt), seconds: s.settings.speechSeconds) {
            if mine || s.isHost {
                if r.speechEndsAt == nil { Button("Démarrer") { send(.startSpeech) }.buttonStyle(GoldButton()) }
                else { Button("Au suivant") { send(.endSpeech) }.buttonStyle(GoldButton()) }
            }
        }
    }

    private func waiting(_ r: RoomSnapshot.Round) -> some View {
        Stage(color: .manipulateur) {
            Title("C'est noté")
            Text("On attend \(r.waitingFor.map(s.name).formatted(.list(type: .and))).")
            DevilMark().frame(width: 190).frame(maxWidth: .infinity).padding(.top, 40)
        } actions: {
            if s.isHost { Button("Continuer sans attendre") { send(.force) }.buttonStyle(QuietButton()) }
        }
    }

    @ViewBuilder private func hostButton(_ title: String, _ action: RoomAction, waiting: String) -> some View {
        if s.isHost { Button(title) { send(action) }.buttonStyle(GoldButton()).disabled(session.busy) }
        else { Note("\(s.name(s.hostId)) \(waiting)") }
    }

    private func ranking(gains: Bool) -> [RankLine] {
        s.players.enumerated().map { RankLine(id: $0.offset, name: $0.element.name, score: $0.element.score, gain: gains ? s.round?.reveal?.gains[$0.element.id] ?? 0 : nil) }
    }

    private func verdict(_ r: RoomSnapshot.Round) -> Verdict? {
        guard let v = r.reveal, let picked = r.picked else { return nil }
        func index(_ id: String) -> Int { s.players.firstIndex { $0.id == id } ?? 0 }
        let sab = v.saboteurs.map { Verdict.Suspect(id: index($0), name: s.name($0), kind: .saboteur, outcome: v.accused.contains($0) ? "Démasqué" : "Passé inaperçu") }
        let man = v.manipulators.map { m in Verdict.Suspect(id: index(m.id), name: s.name(m.id), kind: .manipulateur, outcome: Verdict.manipulatorOutcome(letter: letters[m.target], won: m.target == picked, accused: v.accused.contains(m.id))) }
        return Verdict(trapped: picked == v.trap, allCaught: v.saboteurs.allSatisfy(v.accused.contains), trap: v.trap, picked: picked,
                       suspects: sab + man, dare: v.dare.map { (s.name($0.player), $0.text) }, ranking: ranking(gains: true))
    }
}

/// Sur son propre téléphone : l'affaire, puis la carte, sur le même écran.
private struct BriefingWithRole: View {
    let progress: String
    let scene: Scene
    let role: Role?
    let portrait: Face
    let onReady: () -> Void
    @State private var seen = false

    var body: some View {
        Stage(color: .saboteur) {
            Text(progress).font(.callout).opacity(0.75)
            Title(scene.title)
            Text(scene.problem).font(.title3).fixedSize(horizontal: false, vertical: true)
            Choices(scene: scene)
            if let role { SecretCard(role: role, choices: scene.choices, portrait: portrait) { seen = true } }
            else { Note("Tu joueras à la prochaine manche.") }
        } actions: {
            if role != nil { Button(seen ? "Je suis prêt·e" : "Regarde ta carte en bas") { onReady() }.buttonStyle(GoldButton()).disabled(!seen) }
        }
    }
}
