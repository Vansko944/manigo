import SwiftUI

// Écrans d'une manche, communs aux deux modes. Ils ne savent pas d'où viennent les données.

struct BriefingScreen<Actions: View>: View {
    let progress: String
    let scene: Scene
    @ViewBuilder var actions: Actions
    var body: some View {
        Stage(color: .saboteur) {
            Text(progress).font(.callout).opacity(0.75)
            Title(scene.title)
            Text(scene.problem).font(.title3).fixedSize(horizontal: false, vertical: true)
            Note("Lisez tout à voix haute, avec les risques.")
            Choices(scene: scene)
        } actions: { actions }
    }
}

struct Choices: View {
    let scene: Scene
    var body: some View {
        VStack(spacing: 14) { ForEach(scene.choices.indices, id: \.self) { ChoiceStrip(position: $0, choice: scene.choices[$0]) } }
    }
}

struct SpeakingScreen<Actions: View>: View {
    let title: String
    let scene: Scene
    let end: Date?
    let seconds: Int
    @ViewBuilder var actions: Actions
    var body: some View {
        Stage(color: .innocent) {
            Title(title)
            if let end { Countdown(end: end, total: Double(seconds)) } else { Note("\(seconds) secondes pour convaincre. Les autres écoutent sans interrompre.") }
            Choices(scene: scene)
        } actions: { actions }
        .alarm(at: end) { Feedback.shared.play(.alert) }
    }
}

struct DebateScreen<Actions: View>: View {
    let scene: Scene
    let end: Date
    let seconds: Int
    let twistVisible: Bool
    @ViewBuilder var actions: Actions
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            // La pièce vire au rouge à mesure que le temps file.
            let spent = 1 - max(0, end.timeIntervalSince(t.date)) / Double(seconds)
            Stage(color: .innocent, heat: min(1, max(0, spent * spent))) {
                Countdown(end: end, total: Double(seconds))
                if twistVisible, let twist = scene.twist {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Imprévu !").font(.poster(24)).foregroundStyle(Color.bloodInk)
                        Text(twist).font(.headline)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Color.ink)
                    .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    .paper(seed: 77, color: .gold)
                    .rotationEffect(.degrees(-1.2))
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
                }
                Text(scene.problem).fixedSize(horizontal: false, vertical: true)
                Choices(scene: scene)
            } actions: { actions }
        }
        .animation(.spring(duration: 0.45, bounce: 0.35), value: twistVisible)
        .onChange(of: twistVisible) { _, now in if now { Feedback.shared.play(.alert) } }
    }
}

struct VoteScreen: View {
    let title: String
    let hint: String
    let scene: Scene
    let onVote: (Int) -> Void
    @State private var selected: Int?
    var body: some View {
        Stage(color: .manipulateur) {
            Title(title)
            Note(hint)
            VStack(spacing: 14) {
                ForEach(scene.choices.indices, id: \.self) { i in
                    Button { withAnimation(.spring(duration: 0.25)) { selected = i } } label: {
                        ChoiceStrip(position: i, choice: scene.choices[i], selected: selected == i, dimmed: selected != nil && selected != i)
                    }
                    .buttonStyle(.plain)
                }
            }
            .sensoryFeedback(.selection, trigger: selected)
        } actions: {
            Button(selected.map { "Voter la solution \(letters[$0])" } ?? "Choisis une solution") { if let selected { onVote(selected) } }
                .buttonStyle(GoldButton()).disabled(selected == nil)
        }
    }
}

struct AccuseScreen: View {
    let hint: String
    let names: [(id: String, name: String)]
    let seats: Int
    let onAccuse: ([String]) -> Void
    @State private var chosen: [String] = []
    var body: some View {
        Stage(color: .saboteur) {
            Title(seats == 1 ? "Qui est le saboteur ?" : "Qui sont les \(seats) saboteurs ?")
            Note(hint)
            NamePicker(names: names, seats: seats, chosen: $chosen)
        } actions: {
            Button(chosen.count == seats ? "Accuser" : "Encore \(seats - chosen.count) à désigner") { onAccuse(chosen) }
                .buttonStyle(GoldButton()).disabled(chosen.count != seats)
        }
    }
}

struct Verdict {
    struct Suspect: Identifiable { let id: Int; let name: String; let kind: RoleKind; let outcome: String }
    let trapped: Bool
    let allCaught: Bool
    let trap: Int
    let picked: Int
    let suspects: [Suspect]
    let dare: (name: String, text: String)?
    let ranking: [RankLine]
}

struct RevealScreen<Actions: View>: View {
    let verdict: Verdict
    let scene: Scene
    let cast: [Face]
    @ViewBuilder var actions: Actions
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Stage(color: verdict.trapped ? .saboteur : .innocent) {
            Title(headline)
            Text(verdict.trapped ? "Vous avez voté le piège." : "Vous avez choisi \(letters[verdict.picked]). Voici le piège évité :")
            ChoiceStrip(position: verdict.trap, choice: scene.choices[verdict.trap])
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 14, alignment: .top)], spacing: 18) {
                ForEach(Array(verdict.suspects.enumerated()), id: \.element.id) { i, s in
                    VStack(spacing: 8) {
                        Portrait(face: cast[s.id], kind: s.kind).aspectRatio(Portrait.ratio, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 10)).frame(maxHeight: 290)
                        Text(s.name).font(.label(20))
                        Text(s.outcome).font(.subheadline).opacity(0.8).multilineTextAlignment(.center)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .opacity(shown ? 1 : 0)
                    .rotation3DEffect(.degrees(shown || calm ? 0 : -90), axis: (0, 1, 0), perspective: 0.5)
                    .animation(.spring(duration: 0.6, bounce: 0.25).delay(0.5 + Double(i) * 0.35), value: shown)
                }
            }
            if let dare = verdict.dare {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Gage pour \(dare.name)").font(.label(19))
                    Text(dare.text)
                    Text("On peut toujours passer.").font(.footnote).opacity(0.75)
                }
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color.ink).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .paper(seed: 58, color: .gold)
            }
            Ranking(lines: verdict.ranking)
        } actions: { actions }
        .onAppear {
            shown = true
            Feedback.shared.play(verdict.trapped ? (verdict.allCaught ? .neutral : .saboteurs) : .innocents)
        }
    }

    private var headline: String {
        if !verdict.trapped { return "Les innocents gagnent" }
        return verdict.allCaught ? "Piégés, mais les saboteurs sont démasqués" : "Les saboteurs gagnent"
    }
}

struct Trophy: Identifiable {
    let title: String
    let names: [String]
    var id: String { title }

    static func all(_ stats: [(name: String, stats: Stats)]) -> [Trophy] {
        let kinds: [(String, KeyPath<Stats, Int>)] = [("Le plus gros menteur", \.liar), ("Le pigeon, accusé à tort", \.pigeon), ("Le grillé", \.busted), ("Le roi du bluff", \.bluff)]
        return kinds.compactMap { title, key in
            let best = stats.map { $0.stats[keyPath: key] }.max() ?? 0
            return best > 0 ? Trophy(title: title, names: stats.filter { $0.stats[keyPath: key] == best }.map(\.name)) : nil
        }
    }
}

struct JournalScreen<Actions: View>: View {
    let ranking: [RankLine]
    let entries: [JournalEntry]
    let trophies: [Trophy]
    @ViewBuilder var actions: Actions
    @State private var image: Image?

    private var winners: String {
        let best = ranking.map(\.score).max()
        return ranking.filter { $0.score == best }.map(\.name).formatted(.list(type: .and))
    }

    var body: some View {
        Stage(color: .manipulateur) {
            Title("Victoire : \(winners)")
            Ranking(lines: ranking)
            if !trophies.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(trophies) { t in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.title).font(.callout).opacity(0.75)
                            Text(t.names.formatted(.list(type: .and))).font(.label(20))
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Title("Le lendemain")
            ForEach(entries, id: \.self) { e in
                VStack(alignment: .leading, spacing: 6) {
                    Text(e.title).font(.label(18))
                    Text(e.text)
                }
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color.ink).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .paper(seed: e.title.count)
            }
        } actions: {
            if let image {
                ShareLink(item: image, preview: SharePreview("Résultats Manigo", image: image)) { Text("Partager les résultats") }.buttonStyle(QuietButton())
            }
            actions
        }
        .onAppear {
            let renderer = ImageRenderer(content: ShareCard(ranking: ranking, trophies: trophies))
            renderer.scale = 3
            image = renderer.uiImage.map(Image.init(uiImage:))
        }
    }
}

private struct ShareCard: View {
    let ranking: [RankLine]
    let trophies: [Trophy]
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) { DevilMark().frame(width: 64, height: 64); Text("Manigo").font(.poster(40)) }
            Ranking(lines: ranking)
            ForEach(trophies) { t in
                VStack(alignment: .leading) { Text(t.title).font(.callout).opacity(0.75); Text(t.names.joined(separator: ", ")).font(.label(19)) }
            }
            Text("Un de tes potes veut ta perte.").font(.label(16)).foregroundStyle(Color.gold)
        }
        .foregroundStyle(Color.chalk)
        .padding(24)
        .frame(width: 360)
        .background { LinearGradient(colors: [.manipulateur, .ink], startPoint: .top, endPoint: .bottom) }
    }
}
