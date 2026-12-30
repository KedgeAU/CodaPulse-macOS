import CryptoKit
import Foundation

public enum SubsonicError: LocalizedError {
    case notConfigured
    case invalidURL
    case httpStatus(Int)
    case apiError(Int, String)
    case decodingFailed
    case networkFailure(String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Configure your Navidrome server in Settings."
        case .invalidURL:
            return "Invalid Navidrome server URL."
        case .httpStatus(let code):
            return "Navidrome HTTP \(code)"
        case .apiError(_, let message):
            return "Navidrome: \(message)"
        case .decodingFailed:
            return "Unexpected Subsonic API response."
        case .networkFailure(let message):
            return message
        }
    }
}

public final class SubsonicClient: Sendable {
    public static let shared = SubsonicClient()

    private let session: URLSession

    public init(timeout: TimeInterval = 12.0) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 8.0
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
    }

    // MARK: - Salted MD5 Auth

    private func makeSalt(length: Int = 12) -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        return String(bytes.map { chars[Int($0) % chars.count] })
    }

    private func md5Hex(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public func buildURL(
        endpoint: String,
        config: CodaServerConfig,
        extraParams: [String: String] = [:]
    ) throws -> URL {
        guard let baseURL = config.normalizedBaseURL, config.isConfigured else {
            throw SubsonicError.notConfigured
        }
        let endpointURL = baseURL.appendingPathComponent("rest/\(endpoint)")
        guard var components = URLComponents(url: endpointURL, resolvingAgainstBaseURL: false) else {
            throw SubsonicError.invalidURL
        }

        let salt = makeSalt()
        let token = md5Hex(config.password + salt)

        var items: [URLQueryItem] = [
            URLQueryItem(name: "u", value: config.username.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: salt),
            URLQueryItem(name: "v", value: CodaConstants.subsonicAPIVersion),
            URLQueryItem(name: "c", value: CodaConstants.subsonicClientName),
            URLQueryItem(name: "f", value: "json"),
        ]
        for (key, value) in extraParams {
            items.append(URLQueryItem(name: key, value: value))
        }
        components.queryItems = items

        guard let finalURL = components.url else {
            throw SubsonicError.invalidURL
        }
        return finalURL
    }

    private func request<Body: Decodable>(
        endpoint: String,
        config: CodaServerConfig,
        params: [String: String] = [:],
        as type: Body.Type
    ) async throws -> Body {
        let url = try buildURL(endpoint: endpoint, config: config, extraParams: params)
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch let urlError as URLError {
            switch urlError.code {
            case .timedOut:
                throw SubsonicError.networkFailure("Server timed out")
            case .cannotConnectToHost, .cannotFindHost, .notConnectedToInternet:
                throw SubsonicError.networkFailure("Server unreachable")
            default:
                throw SubsonicError.networkFailure("Network error")
            }
        } catch {
            throw SubsonicError.networkFailure("Network error")
        }

        guard let http = response as? HTTPURLResponse else {
            throw SubsonicError.networkFailure("Invalid HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SubsonicError.httpStatus(http.statusCode)
        }

        let envelope: SubsonicEnvelope<Body>
        do {
            envelope = try JSONDecoder().decode(SubsonicEnvelope<Body>.self, from: data)
        } catch {
            throw SubsonicError.decodingFailed
        }

        if envelope.subsonicResponse.status.lowercased() != "ok" {
            if let apiErr = envelope.subsonicResponse.error {
                throw SubsonicError.apiError(apiErr.code, apiErr.message)
            }
            throw SubsonicError.apiError(0, "Request failed")
        }

        if let body = envelope.subsonicResponse.body {
            return body
        }
        throw SubsonicError.decodingFailed
    }

    // MARK: - API Methods

    public func ping(config: CodaServerConfig) async throws -> String {
        let url = try buildURL(endpoint: "ping", config: config)
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw SubsonicError.networkFailure("Invalid HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SubsonicError.httpStatus(http.statusCode)
        }
        let envelope = try JSONDecoder().decode(SubsonicEnvelope<EmptySubsonicBody>.self, from: data)
        if envelope.subsonicResponse.status.lowercased() != "ok" {
            let err = envelope.subsonicResponse.error
            throw SubsonicError.apiError(err?.code ?? 0, err?.message ?? "Authentication failed")
        }
        return envelope.subsonicResponse.version ?? CodaConstants.subsonicAPIVersion
    }

    public func getAlbums(config: CodaServerConfig, type: String = "newest", size: Int = 60) async throws -> [SubsonicAlbum] {
        let body = try await request(
            endpoint: "getAlbumList2",
            config: config,
            params: ["type": type, "size": "\(size)"],
            as: AlbumList2Body.self
        )
        return body.albumList2?.album ?? []
    }

    public func getAlbum(id: String, config: CodaServerConfig) async throws -> SubsonicAlbum {
        let body = try await request(
            endpoint: "getAlbum",
            config: config,
            params: ["id": id],
            as: SingleAlbumBody.self
        )
        guard let album = body.album else { throw SubsonicError.decodingFailed }
        return album
    }

    public func getSong(id: String, config: CodaServerConfig) async throws -> SubsonicSong {
        let body = try await request(
            endpoint: "getSong",
            config: config,
            params: ["id": id],
            as: SingleSongBody.self
        )
        guard let song = body.song else { throw SubsonicError.decodingFailed }
        return song
    }

    public func getArtists(config: CodaServerConfig) async throws -> [SubsonicArtist] {
        let body = try await request(
            endpoint: "getArtists",
            config: config,
            as: ArtistsBody.self
        )
        return (body.artists?.index ?? []).flatMap { $0.artist ?? [] }
    }

    public func getArtist(id: String, config: CodaServerConfig) async throws -> SubsonicArtist {
        let body = try await request(
            endpoint: "getArtist",
            config: config,
            params: ["id": id],
            as: SingleArtistBody.self
        )
        guard let artist = body.artist else { throw SubsonicError.decodingFailed }
        return artist
    }

    public func getPlaylists(config: CodaServerConfig) async throws -> [SubsonicPlaylist] {
        let body = try await request(
            endpoint: "getPlaylists",
            config: config,
            as: PlaylistsBody.self
        )
        return body.playlists?.playlist ?? []
    }

    public func getPlaylist(id: String, config: CodaServerConfig) async throws -> SubsonicPlaylist {
        let body = try await request(
            endpoint: "getPlaylist",
            config: config,
            params: ["id": id],
            as: SinglePlaylistBody.self
        )
        guard let playlist = body.playlist else { throw SubsonicError.decodingFailed }
        return playlist
    }

    public func search(query: String, config: CodaServerConfig) async throws -> (songs: [SubsonicSong], albums: [SubsonicAlbum], artists: [SubsonicArtist]) {
        let body = try await request(
            endpoint: "search3",
            config: config,
            params: [
                "query": query,
                "songCount": "40",
                "albumCount": "20",
                "artistCount": "15",
            ],
            as: SearchResult3Body.self
        )
        return (
            body.searchResult3?.song ?? [],
            body.searchResult3?.album ?? [],
            body.searchResult3?.artist ?? []
        )
    }

    public func getStarredSongs(config: CodaServerConfig) async throws -> [SubsonicSong] {
        let body = try await request(
            endpoint: "getStarred2",
            config: config,
            as: Starred2Body.self
        )
        return body.starred2?.song ?? []
    }

    public func setStarred(songID: String, starred: Bool, config: CodaServerConfig) async throws {
        _ = try await request(
            endpoint: starred ? "star" : "unstar",
            config: config,
            params: ["id": songID],
            as: EmptySubsonicBody.self
        )
    }

    public func scrobble(songID: String, submission: Bool, config: CodaServerConfig) async {
        _ = try? await request(
            endpoint: "scrobble",
            config: config,
            params: ["id": songID, "submission": submission ? "true" : "false"],
            as: EmptySubsonicBody.self
        )
    }

    public func streamURL(for songID: String, config: CodaServerConfig) throws -> URL {
        try buildURL(endpoint: "stream", config: config, extraParams: ["id": songID])
    }

    public func fetchAndCacheCoverArt(coverArtID: String, size: Int = 512, config: CodaServerConfig) async -> URL? {
        let fileURL = CodaSharedStore.shared.coverArtFileURL(for: coverArtID)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            return fileURL
        }
        guard let url = try? buildURL(
            endpoint: "getCoverArt",
            config: config,
            extraParams: ["id": coverArtID, "size": "\(size)"]
        ) else {
            return nil
        }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  !data.isEmpty else {
                return nil
            }
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }
}
