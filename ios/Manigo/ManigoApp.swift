import SwiftUI

@main
struct ManigoApp: App {
    var body: some SwiftUI.Scene { WindowGroup { RootView().preferredColorScheme(.dark).tint(.gold) } }
}

struct RootView: View {
    enum Route: Hashable { case setup, rules }
    @State private var local = LocalSession()
    @State private var online = HTTPRoomGateway.fromBundle().map(OnlineSession.init)
    @State private var path: [Route] = []
    @State private var playing: Mode?
    @AppStorage("adulte") private var adult = false

    enum Mode: String, Identifiable { case local, online; var id: String { rawValue } }

    var body: some View {
        NavigationStack(path: $path) {
            HomeView(canResume: local.game != nil && local.game?.phase != .journal, hasSeat: online?.seat != nil, onlineAvailable: online != nil,
                     onResume: { playing = .local }, onLocal: { path = [.setup] }, onOnline: { playing = .online }, onRules: { path = [.rules] })
                .navigationDestination(for: Route.self) { route in
                    Group {
                        switch route {
                        case .setup: SetupView(session: local) { playing = .local }
                        case .rules: RulesView()
                        }
                    }
                    .toolbarBackground(.hidden, for: .navigationBar)
                }
        }
        .fullScreenCover(item: $playing) { mode in
            switch mode {
            case .local: LocalGameView(session: local) { playing = nil; path = [] }
            case .online:
                if let online {
                    OnlineView(session: online) { playing = nil }
                        .overlay(alignment: .topTrailing) {
                            if online.seat == nil {
                                Button { playing = nil } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
                                    .foregroundStyle(Color.chalk).padding(.trailing, 10).accessibilityLabel("Fermer")
                            }
                        }
                }
            }
        }
        .overlay { if !adult { AdultGate { withAnimation { adult = true } } } }
    }
}

private struct AdultGate: View {
    let onAccept: () -> Void
    var body: some View {
        Stage(color: .saboteur) {
            DevilMark().frame(width: 170).frame(maxWidth: .infinity).padding(.top, 60)
            Title("Un jeu pour adultes")
            Text("Manigo parle de sexe, d'alcool et de très mauvaises décisions, pour rire. Il est réservé aux personnes de 18 ans et plus.")
        } actions: { Button("J'ai 18 ans ou plus", action: onAccept).buttonStyle(GoldButton()) }
    }
}

struct HomeView: View {
    let canResume: Bool, hasSeat: Bool, onlineAvailable: Bool
    let onResume: () -> Void, onLocal: () -> Void, onOnline: () -> Void, onRules: () -> Void
    @State private var dealt = false
    @State private var faces = Array(0..<Face.characters).shuffled().prefix(3).enumerated().map { Face(character: $1, backdrop: $0) }
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        VStack(spacing: 0) {
            lineup
            VStack(alignment: .leading, spacing: 4) {
                Text("Manigo").font(.poster(60, .largeTitle)).accessibilityAddTraits(.isHeader)
                Text("Un de tes potes veut ta perte.").font(.title3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 20)
            VStack(spacing: 10) {
                if canResume { Button("Reprendre la partie", action: onResume).buttonStyle(GoldButton()) }
                if canResume { Button("Un seul téléphone", action: onLocal).buttonStyle(QuietButton()) }
                else { Button("Un seul téléphone", action: onLocal).buttonStyle(GoldButton()) }
                if onlineAvailable { Button(hasSeat ? "Revenir dans la partie en ligne" : "Chacun son téléphone", action: onOnline).buttonStyle(QuietButton()) }
                Button("Règles du jeu", action: onRules).font(.callout.weight(.semibold)).frame(minHeight: 44)
            }
        }
        .foregroundStyle(Color.chalk)
        .padding(.horizontal, 20)
        .frame(maxWidth: 560).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Wall(color: .saboteur) }
        .onAppear { dealt = true }
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Les trois rôles, distribués comme des cartes à l'ouverture.
    private var lineup: some View {
        GeometryReader { g in
            let h = min(g.size.height * 0.94, g.size.width * 1.05), kinds: [RoleKind] = [.innocent, .manipulateur, .saboteur]
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Portrait(face: faces[i], kind: kinds[i])
                        .aspectRatio(Portrait.ratio, contentMode: .fit)
                        .frame(height: i == 2 ? h : h * 0.86)
                        .clipShape(.rect(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.6), radius: 12, y: 6)
                        .rotationEffect(.degrees(dealt ? [-9, 9, 0][i] : 0), anchor: .bottom)
                        .offset(x: dealt ? [-g.size.width * 0.22, g.size.width * 0.22, 0][i] : 0, y: dealt || calm ? 0 : g.size.height)
                        .animation(calm ? nil : .spring(duration: 0.7, bounce: 0.28).delay(Double(i) * 0.12), value: dealt)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
