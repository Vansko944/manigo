import XCTest
@testable import Manigo

final class RulesTests: XCTestCase {
    func testDeal() {
        var rng = Seeded(1)
        for n in Rules.players { for s in 1...Rules.maxSaboteurs(n) { for m in 0...Rules.maxManipulators(n, saboteurs: s) { for _ in 0..<30 {
            let d = Rules.deal(players: n, saboteurs: s, manipulators: m, using: &rng)
            XCTAssertEqual(d.saboteurs.count, s)
            XCTAssertEqual(d.manipulators.count, m)
            XCTAssertTrue(d.saboteurs.allSatisfy { d.manipulators[$0] == nil })
            XCTAssertEqual(d.order.count, Rules.solutionCount(n))
            XCTAssertEqual(d.order.last, Rules.undecided)
            XCTAssertTrue(d.manipulators.values.allSatisfy { $0 != d.trap && d.order.contains($0) })
            XCTAssertNotEqual(d.a, d.b)
        } } } }
    }

    /// Mêmes cas que server/test/domain.test.ts : les deux barèmes doivent rester identiques.
    func testGainsMatchServer() {
        let d = Rules.Deal(a: 0, b: 2, saboteurs: [0], manipulators: [1: 1], trap: 0, order: [0, 1, 2, 4])
        func g(_ picked: Int, _ accused: Int) -> [Int] { Rules.gains(players: 3, deal: d, picked: picked, accused: [accused]) }
        XCTAssertEqual(g(0, 2), [3, 0, 0]); XCTAssertEqual(g(0, 0), [1, 1, 1]); XCTAssertEqual(g(2, 2), [1, 2, 2])
        XCTAssertEqual(g(2, 0), [0, 3, 3]); XCTAssertEqual(g(1, 1), [1, 6, 2]); XCTAssertEqual(g(0, 1), [3, 2, 0])
    }

    func testFullLocalGame() throws {
        let catalog = Catalog.bundled
        XCTAssertEqual(catalog.scenarios.count, 30)
        var settings = GameSettings(); settings.rounds = 3; settings.dares = true; settings.saboteurs = 3
        var game = LocalGame(names: ["Léa", "Tom", "Inès"], settings: settings, catalog: catalog, played: [])
        XCTAssertEqual(game.deal.saboteurs.count, 1, "réduit à trois joueurs")
        for round in 0..<3 {
            XCTAssertFalse(game.scene(in: catalog).problem.contains("{"))
            game.dealSecrets()
            for _ in 0..<3 { game.secretSeen() }
            XCTAssertEqual(game.phase, .table)
            game.leaveTable(now: .now)
            for _ in 0..<3 { game.startSpeech(now: .now); game.endSpeech(now: .now) }
            XCTAssertEqual(game.phase, .debate)
            game.openVote(); game.pick(position: 1); game.accuse([0], catalog: catalog)
            XCTAssertEqual(game.phase, .reveal)
            XCTAssertNotNil(game.dare)
            XCTAssertEqual(game.journal.count, round + 1)
            game = try JSONDecoder().decode(LocalGame.self, from: JSONEncoder().encode(game))
            game.next()
        }
        XCTAssertEqual(game.phase, .journal)
    }

    /// Dix joueurs, dix personnages différents, et le même tirage sur chaque téléphone.
    func testCast() {
        for i in 0..<200 {
            let cast = Face.cast("ABCDE\(i)", players: 10)
            XCTAssertEqual(Set(cast.map(\.character)).count, 10)
            XCTAssertEqual(cast, Face.cast("ABCDE\(i)", players: 10))
        }
        XCTAssertEqual(Set((0..<200).map { Face.cast("ABCDE\($0)", players: 3)[0].character }).count, Face.characters)
    }
}
