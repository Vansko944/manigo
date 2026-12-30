import SwiftUI

/// Couleurs relevées sur les portraits. Vert, rouge et violet appartiennent aux rôles ; l'or, à l'action.
extension Color {
    static let ink = Color(red: 0.085, green: 0.062, blue: 0.058)
    static let parchment = Color(red: 0.87, green: 0.77, blue: 0.60)
    static let chalk = Color(red: 0.97, green: 0.93, blue: 0.86)
    static let gold = Color(red: 1, green: 0.78, blue: 0.24)
    static let innocent = Color(red: 0.16, green: 0.33, blue: 0.20)
    static let saboteur = Color(red: 0.62, green: 0.11, blue: 0.09)
    static let manipulateur = Color(red: 0.29, green: 0.16, blue: 0.52)
    static let bloodInk = Color(red: 0.50, green: 0.08, blue: 0.07)
}

extension Font {
    static func poster(_ size: CGFloat, _ style: TextStyle = .title) -> Font { .custom("Superclarendon-Black", size: size, relativeTo: style) }
    static func label(_ size: CGFloat, _ style: TextStyle = .headline) -> Font { .custom("Superclarendon-Bold", size: size, relativeTo: style) }
}

extension RoleKind {
    var color: Color { switch self { case .innocent: .innocent; case .saboteur: .saboteur; case .manipulateur: .manipulateur } }
    var portraits: Int { 4 }
    var title: String { switch self { case .innocent: "innocent·e"; case .saboteur: "saboteur"; case .manipulateur: "manipulateur" } }
}

/// Bruit reproductible : les bords déchirés ne bougent pas d'une image à l'autre.
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: Int) { state = UInt64(bitPattern: Int64(seed)) &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Le mur peint derrière les portraits. `heat` le fait virer au rouge.
struct Wall: View {
    var color: Color
    var heat: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.ink
                RadialGradient(colors: [color, color.opacity(0.55), .clear], center: .init(x: 0.5, y: 0.28), startRadius: 0, endRadius: geo.size.height * 0.75)
                RadialGradient(colors: [Color.saboteur, Color.saboteur.opacity(0.6), .clear], center: .init(x: 0.5, y: 0.28), startRadius: 0, endRadius: geo.size.height * 0.9)
                    .opacity(heat)
                Brushwork().equatable()
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private struct Brushwork: View, Equatable {
    var body: some View {
        Canvas { ctx, size in
            var rng = Seeded(11)
            for i in 0..<260 {
                let x = CGFloat.random(in: -40...size.width, using: &rng), y = CGFloat.random(in: 0...size.height, using: &rng)
                let w = CGFloat.random(in: 30...150, using: &rng), bend = CGFloat.random(in: -26...26, using: &rng)
                var p = Path()
                p.move(to: .init(x: x, y: y))
                p.addQuadCurve(to: .init(x: x + w, y: y + bend), control: .init(x: x + w / 2, y: y - bend))
                ctx.stroke(p, with: .color((i % 3 == 0 ? Color.white : .black).opacity(i % 3 == 0 ? 0.022 : 0.075)),
                           style: .init(lineWidth: .random(in: 3...20, using: &rng), lineCap: .round))
            }
        }
        .drawingGroup()
    }
}

/// Bande de papier déchiré, comme les étiquettes sous les portraits.
struct TornPaper: Shape {
    var seed: Int
    var roughness: CGFloat = 5

    func path(in r: CGRect) -> Path {
        var rng = Seeded(seed)
        var p = Path()
        func edge(_ from: CGPoint, _ to: CGPoint, step: CGFloat, depth: CGFloat) {
            let length = hypot(to.x - from.x, to.y - from.y), n = max(2, Int(length / step))
            for i in 1...n {
                let t = CGFloat(i) / CGFloat(n), j = i == n ? 0 : CGFloat.random(in: 0...depth, using: &rng)
                let horizontal = abs(to.x - from.x) > abs(to.y - from.y)
                let x = from.x + (to.x - from.x) * t, y = from.y + (to.y - from.y) * t
                let inward: CGPoint = horizontal ? .init(x: 0, y: to.x > from.x ? j : -j) : .init(x: to.y > from.y ? -j : j, y: 0)
                p.addLine(to: .init(x: x + inward.x, y: y + inward.y))
            }
        }
        let k = roughness
        let a = CGPoint(x: r.minX + k, y: r.minY), b = CGPoint(x: r.maxX - k * 0.4, y: r.minY + k * 0.5)
        let c = CGPoint(x: r.maxX - k, y: r.maxY), d = CGPoint(x: r.minX + k * 0.3, y: r.maxY - k * 0.5)
        p.move(to: a)
        edge(a, b, step: 13, depth: k * 0.55); edge(b, c, step: 7, depth: k * 1.7)
        edge(c, d, step: 13, depth: k * 0.55); edge(d, a, step: 7, depth: k * 1.7)
        p.closeSubpath()
        return p
    }
}

extension View {
    func paper(seed: Int, color: Color = .parchment) -> some View {
        background {
            TornPaper(seed: seed)
                .fill(LinearGradient(colors: [color, color.opacity(0.93)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .background { TornPaper(seed: seed + 1).fill(.black.opacity(0.45)).offset(x: 2, y: 4) }
        }
    }
}

/// L'emblème de Manigo : une bulle de dialogue avec des cornes.
struct DevilMark: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 512, y: size.height / 512)
            ctx.fill(Self.head, with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.9, blue: 0.54), .gold, Color(red: 1, green: 0.28, blue: 0.4)]),
                                                      startPoint: .init(x: 90, y: 60), endPoint: .init(x: 430, y: 460)))
            ctx.stroke(Self.face, with: .color(.ink), style: .init(lineWidth: 22, lineCap: .round, lineJoin: .round))
            ctx.fill(Path(ellipseIn: .init(x: 170, y: 264, width: 48, height: 48)), with: .color(.ink))
            ctx.fill(Path(ellipseIn: .init(x: 194, y: 272, width: 16, height: 16)), with: .color(.white))
            ctx.fill(Self.fang, with: .color(.white))
            ctx.stroke(Self.fang, with: .color(.ink), style: .init(lineWidth: 10, lineJoin: .round))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: x, y: y) }
    static let head = Path { p in
        p.move(to: pt(118, 190))
        p.addCurve(to: pt(112, 56), control1: pt(92, 150), control2: pt(88, 96))
        p.addCurve(to: pt(196, 138), control1: pt(128, 100), control2: pt(156, 124))
        p.addQuadCurve(to: pt(256, 130), control: pt(224, 130))
        p.addQuadCurve(to: pt(316, 138), control: pt(288, 130))
        p.addCurve(to: pt(400, 56), control1: pt(356, 124), control2: pt(384, 100))
        p.addCurve(to: pt(394, 190), control1: pt(424, 96), control2: pt(420, 150))
        p.addCurve(to: pt(434, 290), control1: pt(420, 218), control2: pt(434, 252))
        p.addCurve(to: pt(256, 438), control1: pt(434, 384), control2: pt(354, 438))
        p.addCurve(to: pt(188, 428), control1: pt(232, 438), control2: pt(209, 435))
        p.addLine(to: pt(96, 468)); p.addLine(to: pt(120, 390))
        p.addCurve(to: pt(78, 290), control1: pt(92, 364), control2: pt(78, 330))
        p.addCurve(to: pt(118, 190), control1: pt(78, 252), control2: pt(92, 218))
        p.closeSubpath()
    }
    static let face = Path { p in
        p.move(to: pt(150, 228)); p.addLine(to: pt(228, 258))
        p.move(to: pt(362, 214)); p.addLine(to: pt(286, 254))
        p.move(to: pt(304, 292)); p.addQuadCurve(to: pt(360, 288), control: pt(332, 268))
        p.move(to: pt(160, 340)); p.addQuadCurve(to: pt(364, 326), control: pt(262, 408))
    }
    static let fang = Path { p in
        p.move(to: pt(302, 368)); p.addLine(to: pt(322, 404)); p.addLine(to: pt(338, 354)); p.closeSubpath()
    }
}
