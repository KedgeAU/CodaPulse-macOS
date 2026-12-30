import Foundation

public struct RemoteCodaSession: Codable, Equatable, Sendable {
    public let active: Bool
    public let activeDeviceID: String
    public let activeDeviceName: String
    public let trackID: String?
    public let title: String?
    public let artist: String?
    public let album: String?
    public let artistID: String?
    public let albumID: String?
    public let queueIDs: [String]
    public let positionMs: Int
    public let durationMs: Int
    public let isPlaying: Bool
    public let volume: Double
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case active
        case activeDeviceID = "active_device_id"
        case activeDeviceName = "active_device_name"
        case trackID = "track_id"
        case title
        case artist
        case album
        case artistID = "artist_id"
        case albumID = "album_id"
        case queueIDs = "queue_ids"
        case positionMs = "position_ms"
        case durationMs = "duration_ms"
        case isPlaying = "is_playing"
        case volume
        case updatedAt = "updated_at"
    }
}

public struct CodaSessionUpdatePayload: Encodable, Sendable {
    public let deviceID: String
    public let deviceName: String
    public let claim: Bool
    public let trackID: String?
    public let title: String?
    public let artist: String?
    public let album: String?
    public let artistID: String?
    public let albumID: String?
    public let queueIDs: [String]?
    public let positionMs: Int?
    public let durationMs: Int?
    public let isPlaying: Bool?
    public let volume: Double?

    enum CodingKeys: String, CodingKey {
        case deviceID = "device_id"
        case deviceName = "device_name"
        case claim
        case trackID = "track_id"
        case title
        case artist
        case album
        case artistID = "artist_id"
        case albumID = "album_id"
        case queueIDs = "queue_ids"
        case positionMs = "position_ms"
        case durationMs = "duration_ms"
        case isPlaying = "is_playing"
        case volume
    }
}

public struct CodaSessionUpdateResponse: Decodable, Sendable {
    public let ok: Bool
    public let claimedByOther: Bool?
    public let session: RemoteCodaSession

    enum CodingKeys: String, CodingKey {
        case ok
        case claimedByOther = "claimed_by_other"
        case session
    }
}

public struct CodaRemoteCommandPayload: Codable, Sendable {
    public let positionMs: Int?
    public let volume: Double?
    public let queueIDs: [String]?
    public let trackID: String?

    enum CodingKeys: String, CodingKey {
        case positionMs = "position_ms"
        case volume
        case queueIDs = "queue_ids"
        case trackID = "track_id"
    }

    public init(positionMs: Int? = nil, volume: Double? = nil, queueIDs: [String]? = nil, trackID: String? = nil) {
        self.positionMs = positionMs
        self.volume = volume
        self.queueIDs = queueIDs
        self.trackID = trackID
    }
}

public struct CodaRemoteCommand: Decodable, Identifiable, Sendable {
    public let id: Int
    public let targetDeviceID: String
    public let action: String
    public let payload: CodaRemoteCommandPayload?
    public let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case targetDeviceID = "target_device_id"
        case action
        case payload
        case createdAt = "created_at"
    }
}

public struct CodaCommandsResponse: Decodable, Sendable {
    public let deviceID: String
    public let commands: [CodaRemoteCommand]

    enum CodingKeys: String, CodingKey {
        case deviceID = "device_id"
        case commands
    }
}

private struct CodaCommandRequestBody: Encodable {
    let action: String
    let payload: CodaRemoteCommandPayload?
    let targetDeviceID: String?

    enum CodingKeys: String, CodingKey {
        case action
        case payload
        case targetDeviceID = "target_device_id"
    }
}

public final class SessionSyncClient: Sendable {
    public static let shared = SessionSyncClient()

    private let session: URLSession

    public init(timeout: TimeInterval = 5.0) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 3.0
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
    }

    private func applyHeaders(_ request: inout URLRequest, config: CodaServerConfig) {
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = config.sessionToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: "X-Push-Token")
        }
    }

    public func fetchSession(config: CodaServerConfig) async throws -> RemoteCodaSession {
        guard let baseURL = config.normalizedSessionSyncURL else {
            throw SubsonicError.notConfigured
        }
        let url = baseURL.appendingPathComponent("api/coda/session")
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        applyHeaders(&req, config: config)

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SubsonicError.networkFailure("Session sync unreachable")
        }
        return try JSONDecoder().decode(RemoteCodaSession.self, from: data)
    }

    public func pushSession(_ payload: CodaSessionUpdatePayload, config: CodaServerConfig) async throws -> CodaSessionUpdateResponse {
        guard let baseURL = config.normalizedSessionSyncURL else {
            throw SubsonicError.notConfigured
        }
        let url = baseURL.appendingPathComponent("api/coda/session")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        applyHeaders(&req, config: config)
        req.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SubsonicError.networkFailure("Session push failed")
        }
        return try JSONDecoder().decode(CodaSessionUpdateResponse.self, from: data)
    }

    public func sendCommand(
        action: String,
        payload: CodaRemoteCommandPayload? = nil,
        targetDeviceID: String? = nil,
        config: CodaServerConfig
    ) async throws {
        guard let baseURL = config.normalizedSessionSyncURL else {
            throw SubsonicError.notConfigured
        }
        let url = baseURL.appendingPathComponent("api/coda/command")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        applyHeaders(&req, config: config)
        req.httpBody = try JSONEncoder().encode(
            CodaCommandRequestBody(action: action, payload: payload, targetDeviceID: targetDeviceID)
        )

        let (_, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SubsonicError.networkFailure("Command failed")
        }
    }

    public func pollCommands(deviceID: String, config: CodaServerConfig) async throws -> [CodaRemoteCommand] {
        guard let baseURL = config.normalizedSessionSyncURL else {
            throw SubsonicError.notConfigured
        }
        let endpoint = baseURL.appendingPathComponent("api/coda/commands")
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw SubsonicError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "device_id", value: deviceID)]
        guard let url = components.url else { throw SubsonicError.invalidURL }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        applyHeaders(&req, config: config)

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SubsonicError.networkFailure("Command poll failed")
        }
        let decoded = try JSONDecoder().decode(CodaCommandsResponse.self, from: data)
        return decoded.commands
    }
}
