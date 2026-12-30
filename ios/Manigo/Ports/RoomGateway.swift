import Foundation

struct Seat: Codable, Equatable { let code: String; let token: String }

enum RoomAction {
    case settings(GameSettings), start, ready, startSpeech, endSpeech, vote(Int), accuse([String]), force, next, lobby, kick(String)
}

struct RoomFailure: LocalizedError {
    let code: String
    let message: String
    var errorDescription: String? { message }
    /// La place n'existe plus : inutile de réessayer.
    var isFinal: Bool { code == "ROOM_NOT_FOUND" || code == "UNAUTHORIZED" }
}

/// Une partie à plusieurs téléphones. Le serveur garde les secrets.
protocol RoomGateway: Sendable {
    func create(name: String, settings: GameSettings) async throws -> (Seat, RoomSnapshot)
    func join(code: String, name: String) async throws -> (Seat, RoomSnapshot)
    func fetch(_ seat: Seat) async throws -> RoomSnapshot
    func send(_ action: RoomAction, from seat: Seat) async throws -> RoomSnapshot
    func leave(_ seat: Seat) async throws
}

/// Ce que le serveur laisse voir à cette personne.
struct RoomSnapshot: Codable, Equatable {
    enum Phase: String, Codable { case lobby, briefing, speaking, debate, vote, accuse, reveal, journal }

    struct Player: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        let left: Bool
        let score: Int
        let stats: Stats?
    }

    struct Round: Codable, Equatable {
        struct Choice: Codable, Equatable { let text: String; let risk: String }
        struct RoleInfo: Codable, Equatable { let kind: RoleKind; let target: Int?; let allies: [String] }
        struct Manipulator: Codable, Equatable { let id: String; let target: Int }
        struct Dare: Codable, Equatable { let player: String; let text: String }
        struct Reveal: Codable, Equatable {
            let trap: Int
            let saboteurs: [String]
            let manipulators: [Manipulator]
            let accused: [String]
            let gains: [String: Int]
            let dare: Dare?
        }
        let title: String
        let problem: String
        let twist: String?
        let solutions: [Choice]
        let role: RoleInfo?
        let seats: Int
        let done: [String]
        let waitingFor: [String]
        let speakerId: String?
        let speechEndsAt: Double?
        let debateEndsAt: Double?
        let picked: Int?
        let reveal: Reveal?
    }

    let code: String
    let phase: Phase
    let now: Double
    let me: String
    let hostId: String
    let settings: GameSettings
    let players: [Player]
    let roundIndex: Int
    let roundCount: Int
    let journal: [JournalEntry]
    let round: Round?

    var isHost: Bool { me == hostId }
    func name(_ id: String) -> String { players.first { $0.id == id }?.name ?? "?" }
}
