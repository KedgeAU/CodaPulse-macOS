import Foundation

// MARK: - Subsonic Envelope

public struct SubsonicEnvelope<Body: Decodable>: Decodable {
    public let subsonicResponse: SubsonicResponsePayload<Body>

    enum CodingKeys: String, CodingKey {
        case subsonicResponse = "subsonic-response"
    }
}

public struct SubsonicResponsePayload<Body: Decodable>: Decodable {
    public let status: String
    public let version: String?
    public let error: SubsonicAPIErrorPayload?
    public let body: Body?

    enum CodingKeys: String, CodingKey {
        case status
        case version
        case error
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decode(String.self, forKey: .status)
        version = try container.decodeIfPresent(String.self, forKey: .version)
        error = try container.decodeIfPresent(SubsonicAPIErrorPayload.self, forKey: .error)
        if status.lowercased() == "ok" {
            body = try? Body(from: decoder)
        } else {
            body = nil
        }
    }
}

public struct SubsonicAPIErrorPayload: Decodable, Sendable {
    public let code: Int
    public let message: String
}

public struct EmptySubsonicBody: Decodable, Sendable {}

// MARK: - Domain Models

public struct SubsonicSong: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let album: String?
    public let albumId: String?
    public let artist: String?
    public let artistId: String?
    public let track: Int?
    public let year: Int?
    public let genre: String?
    public let coverArt: String?
    public let duration: Int?
    public let bitRate: Int?
    public let samplingRate: Int?
    public let bitDepth: Int?
    public let suffix: String?
    public let contentType: String?
    public let starred: String?

    public var isStarred: Bool {
        starred != nil && !(starred?.isEmpty ?? true)
    }

    public var displayArtist: String {
        artist?.isEmpty == false ? artist! : "Unknown Artist"
    }

    public var displayAlbum: String {
        album?.isEmpty == false ? album! : "Unknown Album"
    }

    public var audioSpecSummary: String {
        var parts: [String] = []
        if let suffix, !suffix.isEmpty {
            parts.append(suffix.uppercased())
        }
        if let bitDepth, bitDepth > 0 {
            parts.append("\(bitDepth)-bit")
        }
        if let sr = samplingRate, sr > 0 {
            let khz = Double(sr) / 1000.0
            if khz.truncatingRemainder(dividingBy: 1) == 0 {
                parts.append(String(format: "%.0f kHz", khz))
            } else {
                parts.append(String(format: "%.1f kHz", khz))
            }
        }
        if let br = bitRate, br > 0 {
            parts.append("\(br) kbps")
        }
        return parts.isEmpty ? "STREAM" : parts.joined(separator: " • ")
    }

    public var formattedDuration: String {
        SubsonicSong.formatTime(Double(duration ?? 0))
    }

    public static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }

    public static let sampleTracks: [SubsonicSong] = [
        SubsonicSong(
            id: "sample-1",
            title: "Midnight Telemetry",
            album: "Neon Horizons",
            albumId: "alb-1",
            artist: "Synthwave Collective",
            artistId: "art-1",
            track: 1,
            year: 2025,
            genre: "Electronic",
            coverArt: nil,
            duration: 248,
            bitRate: 982,
            samplingRate: 44100,
            bitDepth: 16,
            suffix: "flac",
            contentType: "audio/flac",
            starred: "2026-01-01T00:00:00Z"
        ),
        SubsonicSong(
            id: "sample-2",
            title: "Tokyo Rain Protocol",
            album: "Neon Horizons",
            albumId: "alb-1",
            artist: "Synthwave Collective",
            artistId: "art-1",
            track: 2,
            year: 2025,
            genre: "Electronic",
            coverArt: nil,
            duration: 215,
            bitRate: 1024,
            samplingRate: 48000,
            bitDepth: 24,
            suffix: "flac",
            contentType: "audio/flac",
            starred: nil
        ),
        SubsonicSong(
            id: "sample-3",
            title: "Pulse Over WireGuard",
            album: "Neon Horizons",
            albumId: "alb-1",
            artist: "Synthwave Collective",
            artistId: "art-1",
            track: 3,
            year: 2025,
            genre: "Electronic",
            coverArt: nil,
            duration: 274,
            bitRate: 940,
            samplingRate: 44100,
            bitDepth: 16,
            suffix: "flac",
            contentType: "audio/flac",
            starred: nil
        ),
        SubsonicSong(
            id: "sample-4",
            title: "Static Drift",
            album: "Neon Horizons",
            albumId: "alb-1",
            artist: "Synthwave Collective",
            artistId: "art-1",
            track: 4,
            year: 2025,
            genre: "Electronic",
            coverArt: nil,
            duration: 198,
            bitRate: 320,
            samplingRate: 44100,
            bitDepth: nil,
            suffix: "mp3",
            contentType: "audio/mpeg",
            starred: nil
        ),
    ]
}

public struct SubsonicAlbum: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let artist: String?
    public let artistId: String?
    public let coverArt: String?
    public let songCount: Int?
    public let duration: Int?
    public let year: Int?
    public let genre: String?
    public let song: [SubsonicSong]?

    public var displayArtist: String {
        artist?.isEmpty == false ? artist! : "Unknown Artist"
    }
}

public struct SubsonicArtist: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let coverArt: String?
    public let albumCount: Int?
    public let album: [SubsonicAlbum]?
}

public struct SubsonicPlaylist: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let comment: String?
    public let songCount: Int?
    public let duration: Int?
    public let coverArt: String?
    public let entry: [SubsonicSong]?
}

// MARK: - Response Wrappers

public struct AlbumList2Body: Decodable {
    public let albumList2: AlbumContainer?
    public struct AlbumContainer: Decodable {
        public let album: [SubsonicAlbum]?
    }
}

public struct SingleAlbumBody: Decodable {
    public let album: SubsonicAlbum?
}

public struct SingleSongBody: Decodable {
    public let song: SubsonicSong?
}

public struct ArtistsBody: Decodable {
    public let artists: ArtistsIndexContainer?
    public struct ArtistsIndexContainer: Decodable {
        public let index: [ArtistIndex]?
    }
    public struct ArtistIndex: Decodable {
        public let name: String?
        public let artist: [SubsonicArtist]?
    }
}

public struct SingleArtistBody: Decodable {
    public let artist: SubsonicArtist?
}

public struct PlaylistsBody: Decodable {
    public let playlists: PlaylistsContainer?
    public struct PlaylistsContainer: Decodable {
        public let playlist: [SubsonicPlaylist]?
    }
}

public struct SinglePlaylistBody: Decodable {
    public let playlist: SubsonicPlaylist?
}

public struct SearchResult3Body: Decodable {
    public let searchResult3: SearchContainer?
    public struct SearchContainer: Decodable {
        public let artist: [SubsonicArtist]?
        public let album: [SubsonicAlbum]?
        public let song: [SubsonicSong]?
    }
}

public struct Starred2Body: Decodable {
    public let starred2: StarredContainer?
    public struct StarredContainer: Decodable {
        public let artist: [SubsonicArtist]?
        public let album: [SubsonicAlbum]?
        public let song: [SubsonicSong]?
    }
}
