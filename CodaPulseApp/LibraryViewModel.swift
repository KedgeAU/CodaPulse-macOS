import Foundation
import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case nowPlaying = "Now Playing"
    case albums = "Albums"
    case artists = "Artists"
    case playlists = "Playlists"
    case search = "Search"
    case liked = "Liked"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .nowPlaying: return "waveform.circle.fill"
        case .albums: return "square.stack.fill"
        case .artists: return "person.2.fill"
        case .playlists: return "music.note.list"
        case .search: return "magnifyingglass"
        case .liked: return "heart.fill"
        }
    }
}

enum ConnectionStatus: Equatable {
    case unconfigured
    case connecting
    case connected(String)
    case error(String)

    var label: String {
        switch self {
        case .unconfigured: return "Not Configured"
        case .connecting: return "Connecting..."
        case .connected: return "Connected"
        case .error(let msg): return msg
        }
    }

    var dotColor: Color {
        switch self {
        case .unconfigured: return CodaTheme.textMuted
        case .connecting: return CodaTheme.amber
        case .connected: return CodaTheme.green
        case .error: return CodaTheme.red
        }
    }
}

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published var config: CodaServerConfig = CodaSharedStore.shared.loadConfig()
    @Published var connectionStatus: ConnectionStatus = .unconfigured
    @Published var selectedSection: SidebarSection = .nowPlaying

    @Published var albums: [SubsonicAlbum] = []
    @Published var artists: [SubsonicArtist] = []
    @Published var playlists: [SubsonicPlaylist] = []
    @Published var likedSongs: [SubsonicSong] = []

    @Published var selectedAlbumDetail: SubsonicAlbum?
    @Published var selectedArtistDetail: SubsonicArtist?
    @Published var selectedPlaylistDetail: SubsonicPlaylist?

    @Published var searchQuery: String = ""
    @Published var searchSongs: [SubsonicSong] = []
    @Published var searchAlbums: [SubsonicAlbum] = []
    @Published var searchArtists: [SubsonicArtist] = []

    @Published var isLoading: Bool = false
    @Published var coverURLs: [String: URL] = [:]

    private let client = SubsonicClient.shared
    private var inFlightCoverIDs: Set<String> = []
    private var failedCoverIDs: Set<String> = []

    func bootstrap(player: AudioPlayerController) async {
        config = CodaSharedStore.shared.loadConfig()
        player.updateServerConfig(config)
        guard config.isConfigured else {
            connectionStatus = .unconfigured
            return
        }
        await connectAndRefresh(player: player)
    }

    func saveAndReconnect(newConfig: CodaServerConfig, player: AudioPlayerController) async throws {
        try CodaSharedStore.shared.saveConfig(newConfig)
        config = newConfig
        player.updateServerConfig(newConfig)
        await connectAndRefresh(player: player)
    }

    func connectAndRefresh(player: AudioPlayerController) async {
        guard config.isConfigured else {
            connectionStatus = .unconfigured
            return
        }
        connectionStatus = .connecting
        do {
            let version = try await client.ping(config: config)
            connectionStatus = .connected(version)
            await loadAllLibraryTabs()
        } catch {
            connectionStatus = .error(error.localizedDescription)
        }
    }

    func loadAllLibraryTabs() async {
        guard config.isConfigured else { return }
        isLoading = true
        defer { isLoading = false }

        async let fetchedAlbums = try? client.getAlbums(config: config, type: "newest", size: 60)
        async let fetchedArtists = try? client.getArtists(config: config)
        async let fetchedPlaylists = try? client.getPlaylists(config: config)
        async let fetchedStarred = try? client.getStarredSongs(config: config)

        let (a, ar, p, s) = await (fetchedAlbums, fetchedArtists, fetchedPlaylists, fetchedStarred)
        if let a { albums = a }
        if let ar { artists = ar }
        if let p { playlists = p }
        if let s { likedSongs = s }

        prefetchCovers(ids: albums.prefix(24).compactMap(\.coverArt) + artists.prefix(24).compactMap(\.coverArt))
    }

    func openAlbum(_ album: SubsonicAlbum) async {
        guard config.isConfigured else { return }
        isLoading = true
        defer { isLoading = false }
        if let full = try? await client.getAlbum(id: album.id, config: config) {
            selectedAlbumDetail = full
            if let cover = full.coverArt {
                prefetchCovers(ids: [cover])
            }
        }
    }

    func openArtist(_ artist: SubsonicArtist) async {
        guard config.isConfigured else { return }
        isLoading = true
        defer { isLoading = false }
        if let full = try? await client.getArtist(id: artist.id, config: config) {
            selectedArtistDetail = full
            prefetchCovers(ids: (full.album ?? []).compactMap(\.coverArt))
        }
    }

    func openPlaylist(_ playlist: SubsonicPlaylist) async {
        guard config.isConfigured else { return }
        isLoading = true
        defer { isLoading = false }
        if let full = try? await client.getPlaylist(id: playlist.id, config: config) {
            selectedPlaylistDetail = full
        }
    }

    func navigateToAlbum(id: String?, name: String?) async {
        guard config.isConfigured else { return }
        selectedSection = .albums
        selectedArtistDetail = nil
        selectedPlaylistDetail = nil

        let resolvedID: String?
        if let id, !id.isEmpty {
            resolvedID = id
        } else if let name, !name.isEmpty {
            resolvedID = albums.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?.id
        } else {
            resolvedID = nil
        }

        guard let targetID = resolvedID else { return }
        isLoading = true
        defer { isLoading = false }
        if let full = try? await client.getAlbum(id: targetID, config: config) {
            selectedAlbumDetail = full
            if let cover = full.coverArt {
                prefetchCovers(ids: [cover])
            }
        }
    }

    func navigateToArtist(id: String?, name: String?) async {
        guard config.isConfigured else { return }
        selectedSection = .artists
        selectedAlbumDetail = nil
        selectedPlaylistDetail = nil

        let resolvedID: String?
        if let id, !id.isEmpty {
            resolvedID = id
        } else if let name, !name.isEmpty {
            resolvedID = artists.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?.id
        } else {
            resolvedID = nil
        }

        guard let targetID = resolvedID else { return }
        isLoading = true
        defer { isLoading = false }
        if let full = try? await client.getArtist(id: targetID, config: config) {
            selectedArtistDetail = full
            prefetchCovers(ids: (full.album ?? []).compactMap(\.coverArt))
        }
    }

    func performSearch() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, config.isConfigured else {
            searchSongs = []
            searchAlbums = []
            searchArtists = []
            return
        }
        isLoading = true
        defer { isLoading = false }
        if let result = try? await client.search(query: trimmed, config: config) {
            searchSongs = result.songs
            searchAlbums = result.albums
            searchArtists = result.artists
            prefetchCovers(ids: result.albums.prefix(12).compactMap(\.coverArt))
        }
    }

    func toggleLike(song: SubsonicSong, player: AudioPlayerController) async {
        guard config.isConfigured else { return }
        let currentlyLiked = likedSongs.contains(where: { $0.id == song.id }) || song.isStarred
        let targetState = !currentlyLiked
        do {
            try await client.setStarred(songID: song.id, starred: targetState, config: config)
            if targetState {
                if !likedSongs.contains(where: { $0.id == song.id }) {
                    likedSongs.insert(song, at: 0)
                }
            } else {
                likedSongs.removeAll(where: { $0.id == song.id })
            }
            if player.currentTrack?.id == song.id {
                player.updateCurrentTrackStarred(targetState)
            }
        } catch {
            // Silently ignore transient star errors
        }
    }

    func isSongLiked(_ song: SubsonicSong) -> Bool {
        likedSongs.contains(where: { $0.id == song.id }) || song.isStarred
    }

    func coverURL(for coverArtID: String?) -> URL? {
        guard let coverArtID, !coverArtID.isEmpty else { return nil }
        if let url = coverURLs[coverArtID] { return url }
        let diskURL = CodaSharedStore.shared.coverArtFileURL(for: coverArtID)
        if FileManager.default.fileExists(atPath: diskURL.path) {
            return diskURL
        }
        return nil
    }

    func prefetchCovers(ids: [String]) {
        let cfg = config
        guard cfg.isConfigured else { return }
        let unique = Array(Set(ids)).filter {
            !$0.isEmpty && coverURLs[$0] == nil && !inFlightCoverIDs.contains($0) && !failedCoverIDs.contains($0)
        }
        guard !unique.isEmpty else { return }
        for coverID in unique {
            inFlightCoverIDs.insert(coverID)
        }
        Task {
            for coverID in unique {
                defer { inFlightCoverIDs.remove(coverID) }
                if let url = await client.fetchAndCacheCoverArt(coverArtID: coverID, size: 320, config: cfg) {
                    coverURLs[coverID] = url
                } else {
                    failedCoverIDs.insert(coverID)
                }
            }
        }
    }
}
