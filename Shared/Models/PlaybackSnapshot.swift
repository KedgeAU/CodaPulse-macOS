import Foundation

public enum WidgetPlaybackCommand: String, Codable, Sendable {
    case togglePlayPause
    case nextTrack
    case previousTrack
}

public struct WidgetCommandEnvelope: Codable, Sendable {
    public let command: WidgetPlaybackCommand
    public let timestamp: TimeInterval
}

public struct PlaybackSnapshot: Codable, Equatable, Sendable {
    public let trackID: String
    public let title: String
    public let artist: String
    public let album: String
    public let coverArtID: String?
    public let audioSpec: String
    public let duration: Double
    public let elapsed: Double
    public var isPlaying: Bool
    public let updatedAt: Date

    public init(
        trackID: String,
        title: String,
        artist: String,
        album: String,
        coverArtID: String?,
        audioSpec: String,
        duration: Double,
        elapsed: Double,
        isPlaying: Bool,
        updatedAt: Date = Date()
    ) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.coverArtID = coverArtID
        self.audioSpec = audioSpec
        self.duration = duration
        self.elapsed = elapsed
        self.isPlaying = isPlaying
        self.updatedAt = updatedAt
    }

    public var estimatedElapsed: Double {
        guard isPlaying else { return min(max(elapsed, 0), max(duration, 1)) }
        let delta = max(0, Date().timeIntervalSince(updatedAt))
        return min(elapsed + delta, max(duration, 1))
    }

    public var progressFraction: Double {
        guard duration > 0 else { return 0 }
        return min(max(estimatedElapsed / duration, 0), 1)
    }

    /// Short codec label (e.g. "FLAC", "MP3", "AAC") for compact widget badges.
    public var codecBadge: String {
        let first = audioSpec
            .components(separatedBy: "•")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return first.isEmpty ? "AUDIO" : first.uppercased()
    }

    public static let sample = PlaybackSnapshot(
        trackID: "sample-1",
        title: "Midnight Telemetry",
        artist: "Synthwave Collective",
        album: "Neon Horizons",
        coverArtID: nil,
        audioSpec: "FLAC • 16-bit • 44.1 kHz • 982 kbps",
        duration: 248,
        elapsed: 94,
        isPlaying: true,
        updatedAt: Date()
    )
}
