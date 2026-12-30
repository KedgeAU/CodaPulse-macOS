import AppKit
import AVFoundation
import Combine
import Foundation
import MediaPlayer
import WidgetKit

enum RepeatMode: CaseIterable {
    case off
    case all
    case one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    var symbolName: String {
        switch self {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

@MainActor
final class AudioPlayerController: ObservableObject {
    @Published var currentTrack: SubsonicSong?
    @Published var queue: [SubsonicSong] = []
    @Published var currentIndex: Int = 0
    @Published var isPlaying: Bool = false
    @Published var elapsedTime: Double = 0
    @Published var duration: Double = 0
    @Published var volume: Double = 0.85 {
        didSet {
            player.volume = Float(min(max(volume, 0), 1))
        }
    }
    @Published var isShuffleEnabled: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var currentCoverURL: URL?
    @Published var statusError: String?
    @Published var remoteSession: RemoteCodaSession?
    @Published var isClaimingSession: Bool = false

    private let player = AVQueuePlayer()
    private var timeObserverToken: Any?
    private var itemDidEndObserver: NSObjectProtocol?
    private var appActiveObserver: NSObjectProtocol?
    private var appResignObserver: NSObjectProtocol?
    private var sessionSyncTask: Task<Void, Never>?
    private var isWindowActive: Bool = true
    private var serverConfig: CodaServerConfig = CodaSharedStore.shared.loadConfig()
    private var coverCache: [String: URL] = [:]
    private var lastWidgetSyncTime: Date = .distantPast
    private var lastSessionPushTime: Date = .distantPast
    private var lastSessionFetchTime: Date = .distantPast

    var isRemoteControlledByOtherDevice: Bool {
        guard serverConfig.isSessionSyncEnabled,
              let remote = remoteSession,
              remote.active,
              !remote.activeDeviceID.isEmpty else {
            return false
        }
        return remote.activeDeviceID != serverConfig.deviceID
    }

    var upNextTracks: [SubsonicSong] {
        guard !queue.isEmpty, currentIndex + 1 < queue.count else { return [] }
        return Array(queue[(currentIndex + 1)...])
    }

    var progressFraction: Double {
        guard duration > 0 else { return 0 }
        return min(max(elapsedTime / duration, 0), 1)
    }

    init() {
        player.volume = Float(volume)
        setupTimeObserver()
        setupRemoteCommandCenter()
        registerDarwinCommandObserver()
        observeAppLifecycle()
        startSessionSyncLoop()
    }

    deinit {
        sessionSyncTask?.cancel()
        if let token = timeObserverToken {
            player.removeTimeObserver(token)
        }
        if let endObs = itemDidEndObserver {
            NotificationCenter.default.removeObserver(endObs)
        }
        if let obs = appActiveObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = appResignObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterRemoveEveryObserver(center, Unmanaged.passUnretained(self).toOpaque())
    }

    func updateServerConfig(_ config: CodaServerConfig) {
        self.serverConfig = config
        if !config.isSessionSyncEnabled {
            remoteSession = nil
        } else {
            Task { await refreshRemoteSession() }
        }
    }

    // MARK: - Playback Control

    func play(tracks: [SubsonicSong], startingAt index: Int = 0) {
        guard !tracks.isEmpty else { return }
        let safeIndex = min(max(index, 0), tracks.count - 1)
        if isShuffleEnabled && tracks.count > 1 {
            let chosen = tracks[safeIndex]
            var remainder = tracks
            remainder.remove(at: safeIndex)
            remainder.shuffle()
            queue = [chosen] + remainder
            currentIndex = 0
        } else {
            queue = tracks
            currentIndex = safeIndex
        }
        loadAndPlayCurrentIndex()
    }

    func enqueueNext(_ track: SubsonicSong) {
        if queue.isEmpty {
            play(tracks: [track], startingAt: 0)
            return
        }
        let insertIndex = min(currentIndex + 1, queue.count)
        queue.insert(track, at: insertIndex)
    }

    func jumpToQueueTrack(_ track: SubsonicSong) {
        if let idx = queue.firstIndex(of: track) {
            currentIndex = idx
            loadAndPlayCurrentIndex()
        }
    }

    func togglePlayPause() {
        if currentTrack == nil {
            if !queue.isEmpty {
                loadAndPlayCurrentIndex()
            }
            return
        }
        if isPlaying {
            player.pause()
            isPlaying = false
            pushSessionState(claim: false)
        } else {
            player.play()
            isPlaying = true
            pushSessionState(claim: true)
        }
        updateNowPlayingInfo()
        syncWidgetSnapshot(forceReload: true)
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
        syncWidgetSnapshot(forceReload: true)
        pushSessionState(claim: false)
    }

    func resume() {
        guard currentTrack != nil else { return }
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
        syncWidgetSnapshot(forceReload: true)
        pushSessionState(claim: true)
    }

    func nextTrack() {
        guard !queue.isEmpty else { return }
        if repeatMode == .one {
            seek(to: 0)
            resume()
            return
        }
        if currentIndex + 1 < queue.count {
            currentIndex += 1
            loadAndPlayCurrentIndex()
        } else if repeatMode == .all {
            currentIndex = 0
            loadAndPlayCurrentIndex()
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previousTrack() {
        guard !queue.isEmpty else { return }
        if elapsedTime > 3.0 {
            seek(to: 0)
            return
        }
        if currentIndex > 0 {
            currentIndex -= 1
            loadAndPlayCurrentIndex()
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            loadAndPlayCurrentIndex()
        } else {
            seek(to: 0)
        }
    }

    func seek(to seconds: Double) {
        let clamped = min(max(seconds, 0), max(duration, 0))
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        elapsedTime = clamped
        updateNowPlayingInfo()
        syncWidgetSnapshot(forceReload: true)
        pushSessionState(claim: false)
    }

    func toggleShuffle() {
        isShuffleEnabled.toggle()
        guard isShuffleEnabled, queue.count > 2, currentIndex < queue.count else { return }
        let current = queue[currentIndex]
        var remaining = Array(queue[(currentIndex + 1)...])
        remaining.shuffle()
        let prefix = Array(queue[0..<currentIndex])
        queue = prefix + [current] + remaining
    }

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
    }

    func updateCurrentTrackStarred(_ starred: Bool) {
        guard let current = currentTrack else { return }
        let updated = SubsonicSong(
            id: current.id,
            title: current.title,
            album: current.album,
            albumId: current.albumId,
            artist: current.artist,
            artistId: current.artistId,
            track: current.track,
            year: current.year,
            genre: current.genre,
            coverArt: current.coverArt,
            duration: current.duration,
            bitRate: current.bitRate,
            samplingRate: current.samplingRate,
            bitDepth: current.bitDepth,
            suffix: current.suffix,
            contentType: current.contentType,
            starred: starred ? ISO8601DateFormatter().string(from: Date()) : nil
        )
        currentTrack = updated
        if currentIndex < queue.count && queue[currentIndex].id == updated.id {
            queue[currentIndex] = updated
        }
    }

    // MARK: - Internal Loading

    private func loadAndPlayCurrentIndex() {
        guard currentIndex >= 0 && currentIndex < queue.count else { return }
        let track = queue[currentIndex]
        currentTrack = track
        elapsedTime = 0
        duration = Double(track.duration ?? 0)
        statusError = nil

        do {
            let streamURL = try SubsonicClient.shared.streamURL(for: track.id, config: serverConfig)
            let item = AVPlayerItem(url: streamURL)
            if let existingObs = itemDidEndObserver {
                NotificationCenter.default.removeObserver(existingObs)
            }
            itemDidEndObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleTrackEnded()
                }
            }

            player.removeAllItems()
            player.insert(item, after: nil)
            player.play()
            isPlaying = true

            loadCoverArt(for: track)
            updateNowPlayingInfo()
            syncWidgetSnapshot(forceReload: true)
            pushSessionState(claim: true)

            let cfg = serverConfig
            Task {
                await SubsonicClient.shared.scrobble(songID: track.id, submission: false, config: cfg)
            }
        } catch {
            statusError = error.localizedDescription
            isPlaying = false
        }
    }

    private func handleTrackEnded() {
        if let track = currentTrack {
            let cfg = serverConfig
            Task {
                await SubsonicClient.shared.scrobble(songID: track.id, submission: true, config: cfg)
            }
        }
        nextTrack()
    }

    private func loadCoverArt(for track: SubsonicSong) {
        guard let coverID = track.coverArt, !coverID.isEmpty else {
            currentCoverURL = nil
            return
        }
        if let cached = coverCache[coverID] {
            currentCoverURL = cached
            return
        }
        let cfg = serverConfig
        let trackID = track.id
        Task {
            let url = await SubsonicClient.shared.fetchAndCacheCoverArt(coverArtID: coverID, size: 512, config: cfg)
            if let url {
                coverCache[coverID] = url
                if currentTrack?.id == trackID {
                    currentCoverURL = url
                    updateNowPlayingInfo()
                    syncWidgetSnapshot(forceReload: true)
                }
            }
        }
    }

    func cachedCoverURL(for coverArtID: String?) -> URL? {
        guard let coverArtID, !coverArtID.isEmpty else { return nil }
        if let url = coverCache[coverArtID] { return url }
        let diskURL = CodaSharedStore.shared.coverArtFileURL(for: coverArtID)
        if FileManager.default.fileExists(atPath: diskURL.path) {
            coverCache[coverArtID] = diskURL
            return diskURL
        }
        return nil
    }

    private func setupTimeObserver() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let secs = time.seconds
                if secs.isFinite && secs >= 0 {
                    self.elapsedTime = secs
                }
                if let itemDuration = self.player.currentItem?.duration.seconds,
                   itemDuration.isFinite && itemDuration > 0 {
                    self.duration = itemDuration
                }
                if Date().timeIntervalSince(self.lastWidgetSyncTime) >= 15 {
                    self.syncWidgetSnapshot(forceReload: false)
                }
            }
        }
    }

    // MARK: - macOS Now Playing & Media Keys

    private func setupRemoteCommandCenter() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }

        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }

        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextTrack() }
            return .success
        }

        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousTrack() }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: posEvent.positionTime) }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        let center = MPNowPlayingInfoCenter.default()
        guard let track = currentTrack else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.displayArtist,
            MPMediaItemPropertyAlbumTitle: track.displayAlbum,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsedTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]

        if let coverURL = currentCoverURL, let image = NSImage(contentsOf: coverURL) {
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            info[MPMediaItemPropertyArtwork] = artwork
        }

        center.nowPlayingInfo = info
        center.playbackState = isPlaying ? .playing : .paused
    }

    // MARK: - App Group Widget Sync & Darwin Commands

    private func syncWidgetSnapshot(forceReload: Bool) {
        guard let track = currentTrack else { return }
        let snapshot = PlaybackSnapshot(
            trackID: track.id,
            title: track.title,
            artist: track.displayArtist,
            album: track.displayAlbum,
            coverArtID: track.coverArt,
            audioSpec: track.audioSpecSummary,
            duration: duration,
            elapsed: elapsedTime,
            isPlaying: isPlaying,
            updatedAt: Date()
        )
        CodaSharedStore.shared.savePlaybackSnapshot(snapshot)
        lastWidgetSyncTime = Date()
        if forceReload {
            WidgetCenter.shared.reloadTimelines(ofKind: CodaConstants.nowPlayingWidgetKind)
        }
    }

    private func registerDarwinCommandObserver() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        let name = CodaConstants.darwinCommandNotification as CFString

        CFNotificationCenterAddObserver(
            center,
            observer,
            { _, observerPointer, _, _, _ in
                guard let observerPointer else { return }
                let controller = Unmanaged<AudioPlayerController>.fromOpaque(observerPointer).takeUnretainedValue()
                Task { @MainActor in
                    controller.handleIncomingWidgetCommand()
                }
            },
            name,
            nil,
            .deliverImmediately
        )
    }

    private func handleIncomingWidgetCommand() {
        guard let command = CodaSharedStore.shared.consumeRemoteCommand() else { return }
        switch command {
        case .togglePlayPause:
            togglePlayPause()
        case .nextTrack:
            nextTrack()
        case .previousTrack:
            previousTrack()
        }
    }

    // MARK: - Spotify Connect-Style Session Sync & Remote Control

    private func observeAppLifecycle() {
        appActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isWindowActive = true
                await self?.refreshRemoteSession()
            }
        }

        appResignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isWindowActive = false
            }
        }
    }

    private func startSessionSyncLoop() {
        sessionSyncTask?.cancel()
        sessionSyncTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let self else { break }
                await self.performSessionSyncTick()
            }
        }
    }

    private func performSessionSyncTick() async {
        let cfg = serverConfig
        guard cfg.isSessionSyncEnabled, (isPlaying || isWindowActive) else { return }

        // 1. Poll pending remote commands for this device (~2s cadence)
        if let commands = try? await SessionSyncClient.shared.pollCommands(deviceID: cfg.deviceID, config: cfg),
           !commands.isEmpty {
            for cmd in commands {
                await executeRemoteCommand(cmd)
            }
        }

        // 2. While playing locally, heartbeat session state every ~5s
        if isPlaying && Date().timeIntervalSince(lastSessionPushTime) >= 5.0 {
            pushSessionState(claim: false)
        }

        // 3. Refresh remote session state every ~4s so handoff pill stays current
        if Date().timeIntervalSince(lastSessionFetchTime) >= 4.0 {
            await refreshRemoteSession()
        }
    }

    func refreshRemoteSession() async {
        let cfg = serverConfig
        guard cfg.isSessionSyncEnabled else { return }
        lastSessionFetchTime = Date()
        if let session = try? await SessionSyncClient.shared.fetchSession(config: cfg) {
            remoteSession = session
        }
    }

    func pushSessionState(claim: Bool) {
        let cfg = serverConfig
        guard cfg.isSessionSyncEnabled else { return }
        lastSessionPushTime = Date()

        let track = currentTrack
        let queueIDs = queue.prefix(80).map(\.id)
        let payload = CodaSessionUpdatePayload(
            deviceID: cfg.deviceID,
            deviceName: cfg.effectiveDeviceName,
            claim: claim,
            trackID: track?.id,
            title: track?.title,
            artist: track?.displayArtist,
            album: track?.displayAlbum,
            artistID: track?.artistId,
            albumID: track?.albumId,
            queueIDs: queueIDs.isEmpty ? nil : queueIDs,
            positionMs: Int((elapsedTime * 1000.0).rounded()),
            durationMs: Int((duration * 1000.0).rounded()),
            isPlaying: isPlaying,
            volume: volume
        )

        Task { [weak self] in
            guard let response = try? await SessionSyncClient.shared.pushSession(payload, config: cfg) else {
                return
            }
            self?.remoteSession = response.session
            if response.claimedByOther == true && self?.isPlaying == true {
                self?.player.pause()
                self?.isPlaying = false
                self?.updateNowPlayingInfo()
                self?.syncWidgetSnapshot(forceReload: true)
            }
        }
    }

    func sendRemoteCommand(_ action: String, payload: CodaRemoteCommandPayload? = nil) async {
        let cfg = serverConfig
        guard cfg.isSessionSyncEnabled else { return }
        let target = remoteSession?.activeDeviceID
        try? await SessionSyncClient.shared.sendCommand(
            action: action,
            payload: payload,
            targetDeviceID: (target?.isEmpty == false) ? target : nil,
            config: cfg
        )
        try? await Task.sleep(nanoseconds: 500_000_000)
        await refreshRemoteSession()
    }

    func claimRemoteSession() async {
        let cfg = serverConfig
        guard cfg.isSessionSyncEnabled, cfg.isConfigured, !isClaimingSession else { return }
        isClaimingSession = true
        defer { isClaimingSession = false }

        let claimPayload = CodaSessionUpdatePayload(
            deviceID: cfg.deviceID,
            deviceName: cfg.effectiveDeviceName,
            claim: true,
            trackID: nil,
            title: nil,
            artist: nil,
            album: nil,
            artistID: nil,
            albumID: nil,
            queueIDs: nil,
            positionMs: nil,
            durationMs: nil,
            isPlaying: true,
            volume: volume
        )

        guard let response = try? await SessionSyncClient.shared.pushSession(claimPayload, config: cfg) else {
            statusError = "Unable to claim session from Terminal Hub"
            return
        }

        let session = response.session
        remoteSession = session

        var orderedIDs = session.queueIDs
        if let activeID = session.trackID, !activeID.isEmpty, !orderedIDs.contains(activeID) {
            orderedIDs.insert(activeID, at: 0)
        }
        guard !orderedIDs.isEmpty else { return }

        let limitedIDs = Array(orderedIDs.prefix(40))
        var hydrated: [SubsonicSong] = []
        for songID in limitedIDs {
            if let song = try? await SubsonicClient.shared.getSong(id: songID, config: cfg) {
                hydrated.append(song)
            }
        }
        guard !hydrated.isEmpty else { return }

        let startIndex = session.trackID.flatMap { id in hydrated.firstIndex(where: { $0.id == id }) } ?? 0
        let wasShuffle = isShuffleEnabled
        isShuffleEnabled = false
        play(tracks: hydrated, startingAt: startIndex)
        isShuffleEnabled = wasShuffle

        if session.positionMs > 1000 {
            let targetSeconds = Double(session.positionMs) / 1000.0
            try? await Task.sleep(nanoseconds: 250_000_000)
            seek(to: targetSeconds)
        }
    }

    private func executeRemoteCommand(_ cmd: CodaRemoteCommand) async {
        switch cmd.action {
        case "play":
            resume()
        case "pause":
            player.pause()
            isPlaying = false
            updateNowPlayingInfo()
            syncWidgetSnapshot(forceReload: true)
            await refreshRemoteSession()
        case "toggle":
            togglePlayPause()
        case "next":
            nextTrack()
        case "prev":
            previousTrack()
        case "seek":
            if let ms = cmd.payload?.positionMs {
                seek(to: Double(ms) / 1000.0)
            }
        case "volume":
            if let vol = cmd.payload?.volume {
                volume = min(max(vol, 0), 1)
                pushSessionState(claim: false)
            }
        case "load_queue":
            if let ids = cmd.payload?.queueIDs, !ids.isEmpty {
                let cfg = serverConfig
                var songs: [SubsonicSong] = []
                for songID in ids.prefix(40) {
                    if let song = try? await SubsonicClient.shared.getSong(id: songID, config: cfg) {
                        songs.append(song)
                    }
                }
                if !songs.isEmpty {
                    let startIdx = cmd.payload?.trackID.flatMap { id in songs.firstIndex(where: { $0.id == id }) } ?? 0
                    play(tracks: songs, startingAt: startIdx)
                }
            }
        default:
            break
        }
    }
}
