import Foundation

/// Tirage et barème. Mêmes règles que `server/src/domain`.
enum Rules {
    static let players = 3...10
    static let undecided = 4

    static func maxSaboteurs(_ players: Int) -> Int { min(3, (players - 1) / 2) }
    static func maxManipulators(_ players: Int, saboteurs: Int) -> Int { min(3, players - saboteurs - 1) }
    static func solutionCount(_ players: Int) -> Int { players < 6 ? 4 : 5 }

    struct Deal: Codable, Equatable {
        /// Joueurs cités dans le scénario.
        var a: Int
        var b: Int
        var saboteurs: [Int]
        /// joueur → solution à faire gagner
        var manipulators: [Int: Int]
        var trap: Int
        /// Ordre d'affichage : la position 0 est la lettre A.
        var order: [Int]
    }

    static func deal<G: RandomNumberGenerator>(players n: Int, saboteurs: Int, manipulators: Int, using rng: inout G) -> Deal {
        let cast = (0..<n).shuffled(using: &rng)
        let dealt = (0..<n).shuffled(using: &rng)
        let nSab = min(saboteurs, maxSaboteurs(n))
        let nMan = min(manipulators, maxManipulators(n, saboteurs: nSab))
        let order = Array([0, 1, 2, 3].shuffled(using: &rng).prefix(solutionCount(n) - 1)) + [undecided]
        let trap = order.randomElement(using: &rng)!
        let free = order.filter { $0 != trap }.shuffled(using: &rng)
        var targets: [Int: Int] = [:]
        for (k, p) in dealt[nSab..<(nSab + nMan)].enumerated() { targets[p] = free[k % free.count] }
        return Deal(a: cast[0], b: cast[1], saboteurs: Array(dealt.prefix(nSab)), manipulators: targets, trap: trap, order: order)
    }

    /// Un scénario de chaque paquet à tour de rôle, les jamais joués d'abord.
    static func deck<G: RandomNumberGenerator>(_ scenarios: [Scenario], packs: [String], rounds: Int, played: Set<String>, using rng: inout G) -> [String] {
        let piles = packs.shuffled(using: &rng).map { pack in
            let ids = scenarios.filter { $0.pack == pack }.map(\.id).shuffled(using: &rng)
            return ids.filter { !played.contains($0) } + ids.filter { played.contains($0) }
        }
        var deck: [String] = []
        for turn in 0..<(piles.map(\.count).max() ?? 0) {
            for pile in piles where turn < pile.count && deck.count < rounds { deck.append(pile[turn]) }
        }
        return deck
    }

    static func gains(players n: Int, deal: Deal, picked: Int, accused: Set<Int>) -> [Int] {
        let trapped = picked == deal.trap
        let caught = deal.saboteurs.filter(accused.contains).count
        return (0..<n).map { p in
            let exposed = accused.contains(p)
            if deal.saboteurs.contains(p) { return trapped ? (exposed ? 1 : 3) : (exposed ? 0 : 1) }
            let target = deal.manipulators[p]
            var points = caught
            if !trapped { points += target == picked ? 4 : 2 }
            if target != nil && exposed { points += 2 }
            return points
        }
    }

    static func updated(_ stats: Stats, player p: Int, deal: Deal, picked: Int, accused: Set<Int>) -> Stats {
        var s = stats
        let exposed = accused.contains(p)
        if deal.saboteurs.contains(p) {
            if exposed { s.busted += 1 } else { s.liar += 1 }
        } else if let target = deal.manipulators[p] {
            if target == picked { s.liar += 1 }
            if exposed { s.bluff += 1 }
        } else if exposed { s.pigeon += 1 }
        return s
    }

    static func nameKey(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
    }
}
