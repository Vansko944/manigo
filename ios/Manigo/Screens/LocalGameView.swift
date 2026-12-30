import SwiftUI

@MainActor @Observable
final class LocalSession {
    var game: LocalGame? { didSet { Storage.save(game, "partie") } }
    var names: [String] { didSet { Storage.save(names, "prenoms") } }
    var settings: GameSettings { didSet { Storage.save(settings, "reglages") } }
    let catalog = Catalog.bundled

    init() {
        game = Storage.load(LocalGame.self, "partie")
        names = Storage.load([String].self, "prenoms") ?? ["", "", ""]
        settings = Storage.load(GameSettings.self, "reglages") ?? GameSettings()
    }

    /// Message d'erreur, ou nil si la partie a démarré.
    func start() -> String? {
        let clean = names.map { $0.trimmingCharacters(in: .whitespaces) }
        if clean.contains(where: { Rules.nameKey($0).isEmpty }) { return "Remplissez tous les prénoms." }
        if Set(clean.map(Rules.nameKey)).count < clean.count { return "Deux joueurs ont le même prénom. Ajoutez une initiale." }
        names = clean
        var played = Set(Storage.load([String].self, "scenarios-joues") ?? [])
        let available = catalog.scenarios.filter { settings.packs.contains($0.pack) }.map(\.id)
        if available.filter({ !played.contains($0) }).count < settings.rounds { played.subtract(available) }
        game = LocalGame(names: clean, settings: settings, catalog: catalog, played: played)
        Storage.save(Array(played), "scenarios-joues")
        return nil
    }

    func accuse(_ players: Set<Int>) {
        game?.accuse(players, catalog: catalog)
        if let game { Storage.save((Storage.load([String].self, "scenarios-joues") ?? []) + [game.deck[game.index]], "scenarios-joues") }
    }
}

struct LocalGameView: View {
    @Bindable var session: LocalSession
    let onQuit: () -> Void
    @State private var twist = false
    @State private var seen = false

    var body: some View {
        if let game = session.game {
            screen(game)
                .id(key(game))
                .transition(.opacity)
                .animation(.easeOut(duration: 0.25), value: key(game))
                .gameChrome(quitMessage: "Tu pourras la reprendre depuis l'accueil.", onQuit: onQuit)
        }
    }

    private func key(_ g: LocalGame) -> String { "\(g.index)-\(g.phase)" }
    private func act(_ change: (inout LocalGame) -> Void) {
        guard var g = session.game else { return }
        change(&g)
        session.game = g
    }

    @ViewBuilder private func screen(_ g: LocalGame) -> some View {
        let scene = g.scene(in: session.catalog)
        let people = g.names.enumerated().map { (id: String($0.offset), name: $0.element) }
        switch g.phase {
        case .briefing:
            BriefingScreen(progress: "Manche \(g.index + 1) sur \(g.deck.count)", scene: scene) {
                Button("Distribuer les rôles") { act { $0.dealSecrets() } }.buttonStyle(GoldButton())
            }
        case .secret(let p):
            Stage(color: .manipulateur) {
                Title("Passe le téléphone à \(g.names[p])")
                SecretCard(role: g.role(of: p), choices: scene.choices, portrait: g.index * 3 + p) { seen = true }
            } actions: {
                Button("C'est vu, au suivant") { seen = false; act { $0.secretSeen() } }.buttonStyle(GoldButton()).disabled(!seen)
            }
            .onAppear { seen = false }
        case .table:
            Stage(color: .innocent) {
                Title("Posez le téléphone au milieu")
                Text(g.settings.speechSeconds > 0
                     ? "Chacun parle \(g.settings.speechSeconds) secondes, puis vous débattez \(g.settings.debateSeconds / 60) min. Un imprévu tombera en route."
                     : "Vous débattez \(g.settings.debateSeconds / 60) min. Un imprévu tombera en route.")
                Choices(scene: scene)
            } actions: {
                Button(g.settings.speechSeconds > 0 ? "Lancer les tours de parole" : "Lancer le débat") { act { $0.leaveTable(now: .now) } }.buttonStyle(GoldButton())
            }
        case .speaking(let turn):
            SpeakingScreen(title: "\(g.names[g.speaker(turn)]) a la parole", scene: scene, end: g.speechEndsAt, seconds: g.settings.speechSeconds) {
                if g.speechEndsAt == nil { Button("Démarrer") { act { $0.startSpeech(now: .now) } }.buttonStyle(GoldButton()) }
                else { Button(turn + 1 < g.names.count ? "Au suivant" : "Lancer le débat") { act { $0.endSpeech(now: .now) } }.buttonStyle(GoldButton()) }
            }
        case .debate:
            DebateScreen(scene: scene, end: g.debateEndsAt ?? .now, seconds: g.settings.debateSeconds, twistVisible: twist) {
                Button("Passer au vote") { act { $0.openVote() } }.buttonStyle(GoldButton())
            }
            .onAppear { twist = (g.twistAt ?? .now) <= .now }
            .alarm(at: g.twistAt) { twist = true }
            .alarm(at: g.debateEndsAt) { Feedback.shared.play(.alert); act { $0.openVote() } }
        case .vote:
            VoteScreen(title: "À trois, montrez votre choix", hint: "Un doigt pour A, deux pour B… Touchez la solution qui a le plus de voix. Égalité ou hésitation : \(letters[scene.choices.count - 1]).", scene: scene) { p in act { $0.pick(position: p) } }
        case .accuse:
            AccuseScreen(hint: "Mettez-vous d'accord.", names: people, seats: g.deal.saboteurs.count) { ids in session.accuse(Set(ids.compactMap(Int.init))) }
        case .reveal:
            RevealScreen(verdict: verdict(g), scene: scene, portraitSeed: g.index * 3) {
                Button(g.isLastRound ? "Voir le lendemain" : "Manche suivante") { act { $0.next() } }.buttonStyle(GoldButton())
            }
        case .journal:
            JournalScreen(ranking: ranking(g, gains: false), entries: g.journal, trophies: Trophy.all(zip(g.names, g.stats).map { (name: $0, stats: $1) })) {
                Button("Rejouer") { _ = session.start() }.buttonStyle(GoldButton())
            }
        }
    }

    private func ranking(_ g: LocalGame, gains: Bool) -> [RankLine] {
        g.names.indices.map { RankLine(id: $0, name: g.names[$0], score: g.scores[$0], gain: gains ? g.gains[$0] : nil) }
    }

    private func verdict(_ g: LocalGame) -> Verdict {
        let picked = g.picked ?? Rules.undecided
        let sab = g.deal.saboteurs.map { Verdict.Suspect(id: $0, name: g.names[$0], kind: .saboteur, outcome: g.accused.contains($0) ? "Démasqué" : "Passé inaperçu") }
        let man = g.deal.manipulators.sorted { $0.key < $1.key }.map { p, target in
            Verdict.Suspect(id: p, name: g.names[p], kind: .manipulateur, outcome: Verdict.manipulatorOutcome(letter: letters[g.position(target)], won: target == picked, accused: g.accused.contains(p)))
        }
        return Verdict(trapped: picked == g.deal.trap, allCaught: g.deal.saboteurs.allSatisfy(g.accused.contains),
                       trap: g.position(g.deal.trap), picked: g.position(picked), suspects: sab + man,
                       dare: g.dare.map { (g.names[$0.player], $0.text) }, ranking: ranking(g, gains: true))
    }
}

extension Verdict {
    static func manipulatorOutcome(letter: String, won: Bool, accused: Bool) -> String {
        (won ? "A fait passer \(letter)" : "Voulait \(letter), raté") + (accused ? ", accusé à tort" : "")
    }
}

extension View {
    /// Bouton quitter et écran qui reste allumé pendant la partie.
    func gameChrome(quitMessage: String, onQuit: @escaping () -> Void) -> some View { modifier(GameChrome(message: quitMessage, onQuit: onQuit)) }
}

private struct GameChrome: ViewModifier {
    let message: String
    let onQuit: () -> Void
    @State private var asking = false
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Spacer()
                    Button { asking = true } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
                        .foregroundStyle(Color.chalk).accessibilityLabel("Quitter la partie")
                }
                .padding(.horizontal, 10)
                .background {
                    LinearGradient(stops: [.init(color: .ink, location: 0), .init(color: .ink.opacity(0.85), location: 0.6), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .top)
                        .allowsHitTesting(false)
                }
            }
            .confirmationDialog("Quitter la partie ?", isPresented: $asking, titleVisibility: .visible) {
                Button("Quitter", role: .destructive, action: onQuit)
            } message: { Text(message) }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}
