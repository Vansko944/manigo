import Foundation

/// Le personnage dessiné d'un joueur pour une manche. Il ne dit rien du rôle.
struct Face: Equatable {
    static let characters = 15, backdrops = 3
    let character: Int
    let backdrop: Int

    /// Tous différents. Tirés d'informations publiques seulement : ni le rôle ni le piège n'entrent ici,
    /// et tous les téléphones d'une même partie obtiennent le même résultat.
    static func cast(_ key: String, players: Int) -> [Face] {
        var rng = Seeded(key.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 1_000_003 })
        var order = Array(0..<characters)
        for i in stride(from: characters - 1, to: 0, by: -1) { order.swapAt(i, Int(rng.next() % UInt64(i + 1))) }
        return (0..<players).map { Face(character: order[$0 % characters], backdrop: Int(rng.next() % UInt64(backdrops))) }
    }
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
