import Foundation

struct Solution: Codable, Hashable {
    let text: String
    let risk: String
    let consequence: String
}

/// Les textes contiennent {A} et {B}, remplacés par deux joueurs tirés au sort.
struct Scenario: Codable, Hashable, Identifiable {
    let id: String
    let pack: String
    let title: String
    let problem: String
    let twist: String
    /// Toujours 5 : la dernière (indice 4) est « on ne tranche pas ».
    let solutions: [Solution]
}

struct Pack: Codable, Hashable, Identifiable {
    let id: String
    let name: String
}

struct Catalog: Codable {
    let packs: [Pack]
    let scenarios: [Scenario]
    let dares: [String]
}

struct GameSettings: Codable, Equatable {
    var saboteurs = 1
    var manipulators = 1
    var rounds = 5
    var packs = ["soiree", "couple", "coloc", "boulot", "trash"]
    var dares = false
    var speechSeconds = 30
    var debateSeconds = 180

    /// Ramène les rôles à ce que permet le nombre de joueurs.
    func clamped(players: Int) -> GameSettings {
        var s = self
        s.saboteurs = min(saboteurs, Rules.maxSaboteurs(players))
        s.manipulators = min(manipulators, Rules.maxManipulators(players, saboteurs: s.saboteurs))
        return s
    }
}

enum RoleKind: String, Codable {
    case innocent, saboteur, manipulateur
}

/// Ce qu'une personne sait de sa manche. `target` est une position : 0 = lettre A.
struct Role: Equatable {
    let kind: RoleKind
    let target: Int?
    let allies: [String]
}

/// Ce que tout le monde voit, quel que soit le mode de jeu.
struct Scene: Equatable {
    struct Choice: Equatable { let text: String; let risk: String }
    let title: String
    let problem: String
    let twist: String?
    let choices: [Choice]
}

struct Stats: Codable, Equatable {
    var liar = 0, pigeon = 0, busted = 0, bluff = 0
}

struct JournalEntry: Codable, Hashable {
    let title: String
    let text: String
}

let letters = ["A", "B", "C", "D", "E"]
