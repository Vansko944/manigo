import SwiftUI

struct GoldButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.label(18))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.gold.opacity(enabled ? 1 : 0.35), in: .rect(cornerRadius: 12))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.label(16))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.chalk)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.ink.opacity(configuration.isPressed ? 0.8 : 0.5), in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.chalk.opacity(0.3)) }
    }
}

/// Cadre commun : mur, contenu qui défile, actions toujours sous le pouce.
struct Stage<Content: View, Actions: View>: View {
    var color: Color = .innocent
    var heat: Double = 0
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) { actions }
                .frame(maxWidth: 560)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(alignment: .bottom) {
                    // Le fondu se termine avant le premier bouton : rien ne se lit au travers.
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.ink.opacity(0), .ink], startPoint: .top, endPoint: .bottom).frame(height: 36)
                        Color.ink
                    }
                    .padding(.top, -26).ignoresSafeArea().allowsHitTesting(false)
                }
        }
        .foregroundStyle(Color.chalk)
        .background { Wall(color: color, heat: heat) }
    }
}

struct Title: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.poster(30)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.callout).foregroundStyle(Color.chalk.opacity(0.75)).fixedSize(horizontal: false, vertical: true) }
}

/// Une solution sur sa bande de papier.
struct ChoiceStrip: View {
    let position: Int
    let choice: Scene.Choice
    var selected = false
    var dimmed = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(letters[position]).font(.poster(32)).foregroundStyle(Color.bloodInk).frame(minWidth: 30)
            VStack(alignment: .leading, spacing: 5) {
                Text(choice.text).font(.headline).foregroundStyle(Color.ink)
                Text(choice.risk).font(.subheadline).foregroundStyle(Color.ink.opacity(0.78))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.leading, 16).padding(.trailing, 20).padding(.vertical, 14)
        .paper(seed: position * 7 + 3, color: selected ? .gold : .parchment)
        .opacity(dimmed ? 0.55 : 1)
        .offset(x: selected ? 8 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Solution \(letters[position]). \(choice.text). Risque : \(choice.risk)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Un personnage sur son fond, avec son rôle sur une étiquette déchirée.
struct Portrait: View {
    let face: Face
    let kind: RoleKind

    var body: some View {
        GeometryReader { g in
            // Au moins 72 % du dessin reste visible : jamais de visage coupé, même dans un cadre bas.
            let width = min(g.size.width, g.size.height / 0.72 * Self.ratio), tag = min(g.size.width * 0.08, 26)
            ZStack(alignment: .top) {
                Color.backdrops[face.backdrop]
                RadialGradient(colors: [.clear, .ink.opacity(0.45)], center: .init(x: 0.5, y: 0.35), startRadius: g.size.width * 0.3, endRadius: g.size.width)
                Image("perso-\(face.character)").resizable().frame(width: width, height: width / Self.ratio)
                    .mask {
                        let edge = width < g.size.width - 1 ? 0.1 : 0
                        LinearGradient(stops: [.init(color: edge > 0 ? .clear : .black, location: 0), .init(color: .black, location: edge),
                                               .init(color: .black, location: 1 - edge), .init(color: edge > 0 ? .clear : .black, location: 1)],
                                       startPoint: .leading, endPoint: .trailing)
                    }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
            .clipped()
            .overlay(alignment: .bottom) {
                Text(kind.title.uppercased()).font(.custom("Superclarendon-Black", fixedSize: tag)).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(kind.color)
                    .padding(.vertical, tag * 0.5).padding(.horizontal, tag * 0.5)
                    .frame(maxWidth: min(g.size.width * 0.9, 300))
                    .paper(seed: face.character + 70)
                    .padding(.bottom, tag * 0.5)
            }
        }
        .accessibilityHidden(true)
    }

    static let ratio: CGFloat = 420 / 685
}

/// La carte secrète : visible seulement tant que le doigt reste posé.
struct SecretCard: View {
    let role: Role
    let choices: [Scene.Choice]
    let portrait: Face
    var onSeen: () -> Void = {}

    @GestureState private var holding = false
    @State private var pinned = false
    @Environment(\.accessibilityReduceMotion) private var calm
    private var open: Bool { holding || pinned }

    var body: some View {
        ZStack {
            back.opacity(open ? 0 : 1)
            face.opacity(open ? 1 : 0).rotation3DEffect(.degrees(calm ? 0 : 180), axis: (0, 1, 0))
        }
        .frame(maxWidth: .infinity)
        // Toujours entière entre le titre et le bouton, même sur le plus petit iPhone.
        .containerRelativeFrame(.vertical) { height, _ in min(560, max(380, height - 110)) }
        .rotation3DEffect(.degrees(open && !calm ? 180 : 0), axis: (0, 1, 0), perspective: 0.4)
        .animation(.spring(duration: 0.38, bounce: 0.18), value: open)
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0).updating($holding) { _, s, _ in s = true })
        .onChange(of: open) { _, now in
            Feedback.shared.thud()
            if now { onSeen() }
        }
        .privacySensitive()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(open ? spoken : "Carte secrète, cachée")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { pinned.toggle() }
    }

    private var back: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(Color.ink)
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.gold.opacity(0.6), lineWidth: 2).padding(9) }
            .overlay {
                VStack(spacing: 14) {
                    DevilMark().frame(width: 150)
                    Text("Garde le doigt appuyé pour voir ton rôle").font(.label(17)).multilineTextAlignment(.center).padding(.horizontal, 30)
                }
                .foregroundStyle(Color.chalk)
            }
            .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
    }

    private var face: some View {
        VStack(spacing: 0) {
            Portrait(face: portrait, kind: role.kind)
            VStack(alignment: .leading, spacing: 8) {
                if let target = role.target {
                    Text("Fais voter la solution \(letters[target])").font(.label(19))
                    Text(choices[target].text).font(.callout)
                }
                Text(mission).font(.callout).opacity(0.85)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(role.kind.color)
        }
        .foregroundStyle(Color.chalk)
        .clipShape(.rect(cornerRadius: 14))
    }

    private var mission: String {
        switch role.kind {
        case .innocent: "Trouve la meilleure solution. L'une d'elles est un piège : repère qui vous y pousse."
        case .saboteur: role.allies.isEmpty ? "C'est le piège. Ne te fais pas repérer." : "C'est le piège. Avec toi : \(role.allies.formatted(.list(type: .and)))."
        case .manipulateur: "Tu gagnes 2 points de plus si elle passe, et 2 autres si on t'accuse à tort."
        }
    }

    private var spoken: String {
        var s = "Tu es \(role.kind.title). "
        if let t = role.target { s += "Fais voter la solution \(letters[t]) : \(choices[t].text). " }
        return s + mission
    }
}

/// Compte à rebours. `urgent` sous dix secondes.
struct Countdown: View {
    let end: Date
    let total: Double

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { t in
            let left = max(0, end.timeIntervalSince(t.date)), s = Int(left.rounded(.up))
            VStack(spacing: 8) {
                Text(String(format: "%d:%02d", s / 60, s % 60))
                    .font(.poster(84, .largeTitle)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    .contentTransition(.numericText(countsDown: true))
                    .foregroundStyle(s <= 10 ? Color.gold : .chalk)
                GeometryReader { g in
                    Capsule().fill(Color.chalk.opacity(0.18))
                    Capsule().fill(s <= 10 ? Color.gold : .chalk).frame(width: g.size.width * min(1, left / total))
                }
                .frame(height: 5)
            }
            .animation(.linear(duration: 0.25), value: s)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Temps restant : \(s) secondes")
            .accessibilityAddTraits(.updatesFrequently)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Appelle `action` une fois à l'heure dite, même si l'app revient de l'arrière-plan.
struct Alarm: ViewModifier {
    let date: Date?
    let action: () -> Void
    func body(content: Content) -> some View {
        content.task(id: date) {
            guard let date else { return }
            try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
            if !Task.isCancelled { action() }
        }
    }
}
extension View {
    func alarm(at date: Date?, _ action: @escaping () -> Void) -> some View { modifier(Alarm(date: date, action: action)) }
}

struct RankLine: Identifiable, Equatable { let id: Int; let name: String; let score: Int; let gain: Int? }

struct Ranking: View {
    let lines: [RankLine]
    var body: some View {
        let sorted = lines.sorted { ($0.score, $1.id) > ($1.score, $0.id) }
        VStack(spacing: 0) {
            ForEach(sorted) { line in
                HStack(alignment: .firstTextBaseline) {
                    Text(line.name).font(line.score == sorted[0].score ? .label(19) : .body)
                    Spacer()
                    if let gain = line.gain { Text("+\(gain)").font(.callout).opacity(0.7) }
                    Text("\(line.score)").font(.poster(22)).monospacedDigit().frame(minWidth: 40, alignment: .trailing)
                }
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) { if line != sorted.last { Rectangle().fill(Color.ink.opacity(0.18)).frame(height: 1) } }
                .accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 22).padding(.vertical, 12)
        .paper(seed: 41)
    }
}

struct NamePicker: View {
    let names: [(id: String, name: String)]
    let seats: Int
    @Binding var chosen: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
            ForEach(Array(names.enumerated()), id: \.element.id) { i, person in
                let on = chosen.contains(person.id)
                Button {
                    withAnimation(.spring(duration: 0.25)) {
                        if on { chosen.removeAll { $0 == person.id } }
                        else { if chosen.count == seats { chosen.removeFirst() }; chosen.append(person.id) }
                    }
                } label: {
                    Text(person.name).font(.label(18)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(on ? Color.chalk : .ink)
                        .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 60)
                        .paper(seed: i * 5 + 20, color: on ? .saboteur : .parchment)
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }
}
