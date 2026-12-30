import Foundation

struct HTTPRoomGateway: RoomGateway {
    let base: URL
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    init(base: URL) { self.base = base }

    /// Adresse fixée à la compilation. Absente : le mode à plusieurs téléphones n'est pas proposé.
    static func fromBundle() -> HTTPRoomGateway? {
        guard let s = Bundle.main.object(forInfoDictionaryKey: "ManigoAPIURL") as? String, !s.isEmpty, let url = URL(string: s) else { return nil }
        return HTTPRoomGateway(base: url)
    }

    private struct Entry: Decodable { let token: String; let view: RoomSnapshot }
    private struct Failure: Decodable { let error: String; let message: String }

    func create(name: String, settings: GameSettings) async throws -> (Seat, RoomSnapshot) {
        struct Body: Encodable { let name: String; let settings: GameSettings }
        return seat(try await call("POST", "v1/rooms", body: Body(name: name, settings: settings)))
    }

    func join(code: String, name: String) async throws -> (Seat, RoomSnapshot) {
        seat(try await call("POST", "v1/rooms/\(code)/players", body: ["name": name]))
    }

    func fetch(_ seat: Seat) async throws -> RoomSnapshot {
        try await call("GET", "v1/rooms/\(seat.code)", token: seat.token, body: nil as String?)
    }

    func send(_ action: RoomAction, from seat: Seat) async throws -> RoomSnapshot {
        try await call("POST", "v1/rooms/\(seat.code)/actions", token: seat.token, body: Wire(action))
    }

    func leave(_ seat: Seat) async throws {
        _ = try await data("DELETE", "v1/rooms/\(seat.code)/players/me", token: seat.token, body: nil as String?)
    }

    private func seat(_ e: Entry) -> (Seat, RoomSnapshot) { (Seat(code: e.view.code, token: e.token), e.view) }

    private func call<T: Decodable>(_ method: String, _ path: String, token: String? = nil, body: (some Encodable)?) async throws -> T {
        do { return try JSONDecoder().decode(T.self, from: try await data(method, path, token: token, body: body)) }
        catch is DecodingError { throw RoomFailure(code: "OUTDATED", message: "Mets Manigo à jour pour rejoindre cette partie.") }
    }

    private func data(_ method: String, _ path: String, token: String?, body: (some Encodable)?) async throws -> Data {
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONEncoder().encode(body) }
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await session.data(for: request) }
        catch let e as URLError where e.code != .cancelled {
            throw RoomFailure(code: "OFFLINE", message: "Connexion impossible. Vérifie ton réseau.")
        }
        guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
            let f = try? JSONDecoder().decode(Failure.self, from: data)
            throw RoomFailure(code: f?.error ?? "SERVER", message: f?.message ?? "Le serveur ne répond pas. Réessaie.")
        }
        return data
    }

    private struct Wire: Encodable {
        var type: String
        var settings: GameSettings?
        var position: Int?
        var players: [String]?
        var player: String?

        init(_ action: RoomAction) {
            switch action {
            case .settings(let s): type = "settings"; settings = s
            case .start: type = "start"
            case .ready: type = "ready"
            case .startSpeech: type = "startSpeech"
            case .endSpeech: type = "endSpeech"
            case .vote(let p): type = "vote"; position = p
            case .accuse(let ids): type = "accuse"; players = ids
            case .force: type = "force"
            case .next: type = "next"
            case .lobby: type = "lobby"
            case .kick(let id): type = "kick"; player = id
            }
        }
    }
}
