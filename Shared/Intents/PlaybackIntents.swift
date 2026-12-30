import AppIntents
import Foundation
import WidgetKit

public struct TogglePlayPauseIntent: AppIntent {
    public static var title: LocalizedStringResource = "Play or Pause CodaPulse"
    public static var description = IntentDescription("Toggles playback in CodaPulse.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        if var snapshot = CodaSharedStore.shared.loadPlaybackSnapshot() {
            let now = Date()
            snapshot = PlaybackSnapshot(
                trackID: snapshot.trackID,
                title: snapshot.title,
                artist: snapshot.artist,
                album: snapshot.album,
                coverArtID: snapshot.coverArtID,
                audioSpec: snapshot.audioSpec,
                duration: snapshot.duration,
                elapsed: snapshot.estimatedElapsed,
                isPlaying: !snapshot.isPlaying,
                updatedAt: now
            )
            CodaSharedStore.shared.savePlaybackSnapshot(snapshot)
        }
        CodaSharedStore.shared.enqueueRemoteCommand(.togglePlayPause)
        WidgetCenter.shared.reloadTimelines(ofKind: CodaConstants.nowPlayingWidgetKind)
        return .result()
    }
}

public struct NextTrackIntent: AppIntent {
    public static var title: LocalizedStringResource = "Next Track in CodaPulse"
    public static var description = IntentDescription("Skips to the next track in CodaPulse.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        CodaSharedStore.shared.enqueueRemoteCommand(.nextTrack)
        WidgetCenter.shared.reloadTimelines(ofKind: CodaConstants.nowPlayingWidgetKind)
        return .result()
    }
}

public struct PreviousTrackIntent: AppIntent {
    public static var title: LocalizedStringResource = "Previous Track in CodaPulse"
    public static var description = IntentDescription("Skips to the previous track in CodaPulse.")

    public init() {}

    public func perform() async throws -> some IntentResult {
        CodaSharedStore.shared.enqueueRemoteCommand(.previousTrack)
        WidgetCenter.shared.reloadTimelines(ofKind: CodaConstants.nowPlayingWidgetKind)
        return .result()
    }
}
