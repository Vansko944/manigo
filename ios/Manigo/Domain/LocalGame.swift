import Foundation

/// Une partie jouée sur un seul téléphone, sans réseau.
struct LocalGame: Codable, Equatable {
    enum Phase: Codable, Equatable {
        case briefing, secret(Int), table, speaking(Int), debate, vote, accuse, reveal, journal
    }

    let names: [String]
    let settings: GameSettings
    let deck: [String]
    private(set) var index = 0
    private(set) var phase = Phase.briefing
    private(set) var deal: Rules.Deal
    private(set) var speechEndsAt: Date?
    private(set) var debateStartedAt: Date?
    private(set) var picked: Int?
    private(set) var accused: Set<Int> = []
    private(set) var gains: [Int] = []
    private(set) var scores: [Int]
    private(set) var stats: [Stats]
    private(set) var dare: Dare?
    private(set) var journal: [JournalEntry] = []

    struct Dare: Codable, Equatable { let player: Int; let text: String }

    init(names: [String], settings: GameSettings, catalog: Catalog, played: Set<String>) {
        var rng = SystemRandomNumberGenerator()
        self.names = names
        self.settings = settings.clamped(players: names.count)
        deck = Rules.deck(catalog.scenarios, packs: settings.packs, rounds: settings.rounds, played: played, using: &rng)
        scores = names.map { _ in 0 }
        stats = names.map { _ in Stats() }
        deal = Rules.deal(players: names.count, saboteurs: self.settings.saboteurs, manipulators: self.settings.manipulators, using: &rng)
    }

    // MARK: Lecture

    func fill(_ text: String) -> String {
        text.replacingOccurrences(of: "{A}", with: names[deal.a]).replacingOccurrences(of: "{B}", with: names[deal.b])
    }

    func scenario(in catalog: Catalog) -> Scenario { catalog.scenarios.first { $0.id == deck[index] }! }

    func scene(in catalog: Catalog) -> Scene {
        let s = scenario(in: catalog)
        return Scene(title: s.title, problem: fill(s.problem), twist: fill(s.twist),
                     choices: deal.order.map { .init(text: fill(s.solutions[$0].text), risk: fill(s.solutions[$0].risk)) })
    }

    func role(of player: Int) -> Role {
        if deal.saboteurs.contains(player) {
            return Role(kind: .saboteur, target: position(deal.trap), allies: deal.saboteurs.filter { $0 != player }.map { names[$0] })
        }
        if let target = deal.manipulators[player] { return Role(kind: .manipulateur, target: position(target), allies: []) }
        return Role(kind: .innocent, target: nil, allies: [])
    }

    var cast: [Face] { Face.cast(names.joined(separator: "/") + deck.joined() + "\(index)", players: names.count) }

    func position(_ solution: Int) -> Int { deal.order.firstIndex(of: solution)! }

    /// La première personne à parler change à chaque manche.
    func speaker(_ turn: Int) -> Int { (index + turn) % names.count }

    var debateEndsAt: Date? { debateStartedAt?.addingTimeInterval(Double(settings.debateSeconds)) }
    var twistAt: Date? { debateStartedAt?.addingTimeInterval(Double(settings.debateSeconds) / 2) }
    var isLastRound: Bool { index + 1 >= deck.count }

    // MARK: Actions

    mutating func dealSecrets() { phase = .secret(0) }

    mutating func secretSeen() {
        guard case .secret(let p) = phase else { return }
        phase = p + 1 < names.count ? .secret(p + 1) : .table
    }

    mutating func leaveTable(now: Date) {
        if settings.speechSeconds > 0 { phase = .speaking(0) } else { openDebate(now: now) }
    }

    mutating func startSpeech(now: Date) { speechEndsAt = now.addingTimeInterval(Double(settings.speechSeconds)) }

    mutating func endSpeech(now: Date) {
        guard case .speaking(let turn) = phase else { return }
        speechEndsAt = nil
        if turn + 1 < names.count { phase = .speaking(turn + 1) } else { openDebate(now: now) }
    }

    private mutating func openDebate(now: Date) {
        phase = .debate
        debateStartedAt = now
    }

    mutating func openVote() { if phase == .debate { phase = .vote } }

    mutating func pick(position: Int) {
        picked = deal.order[position]
        phase = .accuse
    }

    mutating func accuse(_ players: Set<Int>, catalog: Catalog) {
        guard phase == .accuse, let picked else { return }
        accused = players
        gains = Rules.gains(players: names.count, deal: deal, picked: picked, accused: players)
        for p in names.indices {
            scores[p] += gains[p]
            stats[p] = Rules.updated(stats[p], player: p, deal: deal, picked: picked, accused: players)
        }
        if settings.dares, let player = names.indices.filter({ gains[$0] == gains.min() }).randomElement(), let text = catalog.dares.randomElement() {
            dare = Dare(player: player, text: text)
        }
        let s = scenario(in: catalog)
        journal.append(JournalEntry(title: s.title, text: fill(s.solutions[picked].consequence)))
        phase = .reveal
    }

    mutating func next() {
        guard phase == .reveal else { return }
        guard !isLastRound else { phase = .journal; return }
        var rng = SystemRandomNumberGenerator()
        index += 1
        deal = Rules.deal(players: names.count, saboteurs: settings.saboteurs, manipulators: settings.manipulators, using: &rng)
        speechEndsAt = nil; debateStartedAt = nil; picked = nil; accused = []; gains = []; dare = nil
        phase = .briefing
    }
}
