import AppKit
import SwiftUI

struct MainWindowView: View {
    @StateObject private var player = AudioPlayerController()
    @StateObject private var library = LibraryViewModel()
    @ObservedObject private var themeStore = CodaThemeStore.shared
    @State private var showingSettings = false

    var body: some View {
        let _ = themeStore.preset
        ZStack {
            RadialMicroDashBackground()
                .ignoresSafeArea()

            WindowChromeConfigurator()
                .frame(width: 0, height: 0)

            HStack(spacing: 0) {
                sidebar
                Divider()
                    .background(CodaTheme.border.opacity(0.6))
                mainRightPane
            }
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        CodaTheme.isBasalt
                            ? AnyShapeStyle(CodaTheme.border)
                            : AnyShapeStyle(CodaTheme.edgeGlowGradient.opacity(0.32)),
                        lineWidth: CodaTheme.isBasalt ? 1 : 1.5
                    )
                    .allowsHitTesting(false)
            )
        }
        .frame(minWidth: 860, minHeight: 520)
        .foregroundStyle(CodaTheme.textPrimary)
        .sheet(isPresented: $showingSettings) {
            SettingsSheetView(library: library, player: player)
        }
        .task {
            await library.bootstrap(player: player)
        }
    }

    // MARK: - Narrow Left Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(CodaTheme.panel)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(CodaTheme.edgeGlowGradient.opacity(0.7), lineWidth: 1)
                        )
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(CodaTheme.edgeGlowGradient)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text("CodaPulse")
                        .font(CodaTheme.heading(13, weight: .bold))
                        .foregroundStyle(CodaTheme.textPrimary)
                    Text("NAVIDROME")
                        .font(CodaTheme.mono(8.5, weight: .semibold))
                        .foregroundStyle(CodaTheme.cyan)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 26)

            VStack(spacing: 4) {
                ForEach(SidebarSection.allCases, id: \.self) { section in
                    sidebarRow(for: section)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // Connection Status Pill + Settings Trigger
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    showingSettings = true
                } label: {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(library.connectionStatus.dotColor)
                            .frame(width: 7, height: 7)
                            .shadow(color: library.connectionStatus.dotColor.opacity(0.75), radius: CodaTheme.glowRadius(3))
                        Text(library.connectionStatus.label)
                            .font(CodaTheme.mono(9.5, weight: .semibold))
                            .foregroundStyle(CodaTheme.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(CodaTheme.purple)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(CodaTheme.panel)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(CodaTheme.border, lineWidth: 0.9)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 14)
        }
        .frame(width: 186)
        .background(CodaTheme.bgDeep.opacity(0.88))
    }

    private func sidebarRow(for section: SidebarSection) -> some View {
        let isSelected = library.selectedSection == section
        return Button {
            library.selectedSection = section
            if section == .albums { library.selectedAlbumDetail = nil }
            if section == .artists { library.selectedArtistDetail = nil }
            if section == .playlists { library.selectedPlaylistDetail = nil }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: section.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? CodaTheme.cyan : CodaTheme.textMuted)
                    .frame(width: 16)
                Text(section.rawValue)
                    .font(CodaTheme.mono(11.5, weight: isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? CodaTheme.textPrimary : CodaTheme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? CodaTheme.panel : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                isSelected
                                    ? AnyShapeStyle(CodaTheme.edgeGlowGradient.opacity(0.55))
                                    : AnyShapeStyle(Color.clear),
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Main Right Pane

    private var mainRightPane: some View {
        Group {
            switch library.selectedSection {
            case .nowPlaying:
                nowPlayingPane
            case .albums:
                albumsPane
            case .artists:
                artistsPane
            case .playlists:
                playlistsPane
            case .search:
                searchPane
            case .liked:
                likedPane
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Now Playing Compact Landscape Deck

    private var nowPlayingPane: some View {
        let track = player.currentTrack
        return VStack(spacing: 14) {
            if player.isRemoteControlledByOtherDevice, let remote = player.remoteSession {
                remoteHandoffBanner(remote)
            }

            // Top Deck: Album Art Square + Metadata + Audio Spec + Waveform + Transport
            HStack(alignment: .center, spacing: 22) {
                CodaCoverArtImage(fileURL: player.currentCoverURL, cornerRadius: 16, iconSize: 48)
                    .frame(width: 220, height: 220)
                    .shadow(color: CodaTheme.purple.opacity(0.24), radius: CodaTheme.glowRadius(18), x: -4, y: 6)
                    .shadow(color: CodaTheme.cyan.opacity(0.18), radius: CodaTheme.glowRadius(18), x: 4, y: 6)

                VStack(alignment: .leading, spacing: 12) {
                    // Audio Format & Bitrate Badge + Like
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "hifispeaker.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(CodaTheme.cyan)
                            Text(track?.audioSpecSummary ?? "READY • CONFIGURE NAVIDROME")
                                .font(CodaTheme.mono(9.5, weight: .bold))
                                .foregroundStyle(CodaTheme.cyan)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(CodaTheme.panel)
                        .overlay(
                            Capsule().strokeBorder(CodaTheme.cyan.opacity(0.4), lineWidth: 0.8)
                        )
                        .clipShape(Capsule())

                        Spacer()

                        if let track {
                            let liked = library.isSongLiked(track)
                            Button {
                                Task { await library.toggleLike(song: track, player: player) }
                            } label: {
                                Image(systemName: liked ? "heart.fill" : "heart")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(liked ? CodaTheme.red : CodaTheme.textMuted)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Track Title / Clickable Artist / Clickable Album
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track?.title ?? "Nothing Playing")
                            .font(CodaTheme.heading(21, weight: .bold))
                            .foregroundStyle(CodaTheme.textPrimary)
                            .lineLimit(2)

                        if let track {
                            HoverLinkButton(
                                text: track.displayArtist,
                                font: CodaTheme.body(13, weight: .semibold),
                                normalColor: CodaTheme.purple,
                                hoverColor: CodaTheme.cyan
                            ) {
                                Task {
                                    await library.navigateToArtist(id: track.artistId, name: track.artist)
                                }
                            }

                            HoverLinkButton(
                                text: track.displayAlbum,
                                font: CodaTheme.mono(11, weight: .regular),
                                normalColor: CodaTheme.textSecondary,
                                hoverColor: CodaTheme.textPrimary
                            ) {
                                Task {
                                    await library.navigateToAlbum(id: track.albumId, name: track.album)
                                }
                            }
                        } else {
                            Text(library.config.isConfigured ? "Pick a track from Albums, Playlists, or Search" : "Open Settings to connect your Navidrome server")
                                .font(CodaTheme.mono(13, weight: .semibold))
                                .foregroundStyle(CodaTheme.purple)
                                .lineLimit(1)
                        }
                    }

                    // Waveform-Style Seek Bar
                    WaveformSeekBar(
                        trackID: track?.id ?? "idle-waveform",
                        elapsed: player.elapsedTime,
                        duration: player.duration,
                        onSeek: { seconds in
                            player.seek(to: seconds)
                        }
                    )

                    // Transport Controls + Volume
                    HStack(spacing: 14) {
                        transportButton(
                            symbol: "shuffle",
                            active: player.isShuffleEnabled,
                            size: 13
                        ) {
                            player.toggleShuffle()
                        }

                        transportButton(symbol: "backward.fill", active: false, size: 15) {
                            player.previousTrack()
                        }

                        Button {
                            player.togglePlayPause()
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(CodaTheme.edgeGlowGradient)
                                    .frame(width: 42, height: 42)
                                    .shadow(color: CodaTheme.purple.opacity(0.45), radius: CodaTheme.glowRadius(8))
                                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(CodaTheme.bgDeep)
                                    .offset(x: player.isPlaying ? 0 : 1)
                            }
                        }
                        .buttonStyle(.plain)

                        transportButton(symbol: "forward.fill", active: false, size: 15) {
                            player.nextTrack()
                        }

                        transportButton(
                            symbol: player.repeatMode.symbolName,
                            active: player.repeatMode != .off,
                            size: 13
                        ) {
                            player.cycleRepeatMode()
                        }

                        Spacer()

                        HStack(spacing: 6) {
                            Image(systemName: player.volume <= 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(CodaTheme.textMuted)
                            Slider(value: $player.volume, in: 0...1)
                                .tint(CodaTheme.cyan)
                                .frame(width: 84)
                        }
                    }

                    if let err = player.statusError {
                        Text(err)
                            .font(CodaTheme.mono(10, weight: .medium))
                            .foregroundStyle(CodaTheme.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
            .background(CodaTheme.bgStorm.opacity(0.85))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(CodaTheme.edgeGlowGradient.opacity(0.35), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            // Compact Up Next Queue Strip (3+ tracks)
            upNextStrip
        }
        .padding(18)
    }

    private var upNextStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("UP NEXT")
                    .font(CodaTheme.mono(10, weight: .bold))
                    .foregroundStyle(CodaTheme.purple)
                Text("(\(player.upNextTracks.count) queued)")
                    .font(CodaTheme.mono(9.5, weight: .regular))
                    .foregroundStyle(CodaTheme.textMuted)
                Spacer()
                if !library.config.isConfigured {
                    Button("Configure Navidrome") {
                        showingSettings = true
                    }
                    .buttonStyle(.plain)
                    .font(CodaTheme.mono(10, weight: .semibold))
                    .foregroundStyle(CodaTheme.cyan)
                }
            }

            if player.upNextTracks.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                        .foregroundStyle(CodaTheme.textMuted)
                    Text("Queue is empty — select any album, playlist, or liked track to start streaming.")
                        .font(CodaTheme.mono(10.5, weight: .regular))
                        .foregroundStyle(CodaTheme.textMuted)
                    Spacer()
                }
                .padding(12)
                .background(CodaTheme.panel.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(Array(player.upNextTracks.prefix(6).enumerated()), id: \.element.id) { idx, nextSong in
                            HStack(spacing: 10) {
                                Button {
                                    player.jumpToQueueTrack(nextSong)
                                } label: {
                                    Text(String(format: "%02d", idx + 1))
                                        .font(CodaTheme.mono(10, weight: .semibold))
                                        .foregroundStyle(CodaTheme.textMuted)
                                        .frame(width: 22, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 1) {
                                    Button {
                                        player.jumpToQueueTrack(nextSong)
                                    } label: {
                                        Text(nextSong.title)
                                            .font(CodaTheme.mono(11, weight: .semibold))
                                            .foregroundStyle(CodaTheme.textPrimary)
                                            .lineLimit(1)
                                    }
                                    .buttonStyle(.plain)

                                    HStack(spacing: 4) {
                                        HoverLinkButton(
                                            text: nextSong.displayArtist,
                                            font: CodaTheme.mono(9.5, weight: .regular),
                                            normalColor: CodaTheme.textSecondary,
                                            hoverColor: CodaTheme.cyan
                                        ) {
                                            Task {
                                                await library.navigateToArtist(id: nextSong.artistId, name: nextSong.artist)
                                            }
                                        }
                                        Text("•")
                                            .font(CodaTheme.mono(9.5, weight: .regular))
                                            .foregroundStyle(CodaTheme.textMuted)
                                        HoverLinkButton(
                                            text: nextSong.displayAlbum,
                                            font: CodaTheme.mono(9.5, weight: .regular),
                                            normalColor: CodaTheme.textSecondary,
                                            hoverColor: CodaTheme.textPrimary
                                        ) {
                                            Task {
                                                await library.navigateToAlbum(id: nextSong.albumId, name: nextSong.album)
                                            }
                                        }
                                    }
                                }

                                Spacer()

                                Text(nextSong.suffix?.uppercased() ?? "")
                                    .font(CodaTheme.mono(9, weight: .bold))
                                    .foregroundStyle(CodaTheme.cyan)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(CodaTheme.bgDeep.opacity(0.7))
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                                Text(nextSong.formattedDuration)
                                    .font(CodaTheme.mono(10, weight: .medium))
                                    .foregroundStyle(CodaTheme.textMuted)
                                    .frame(width: 38, alignment: .trailing)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(CodaTheme.panel.opacity(0.85))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(CodaTheme.border.opacity(0.55), lineWidth: 0.6)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CodaTheme.bgStorm.opacity(0.78))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(CodaTheme.border.opacity(0.7), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func remoteHandoffBanner(_ remote: RemoteCodaSession) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(remote.isPlaying ? CodaTheme.green : CodaTheme.amber)
                .frame(width: 7, height: 7)
                .shadow(color: (remote.isPlaying ? CodaTheme.green : CodaTheme.amber).opacity(0.75), radius: CodaTheme.glowRadius(3))

            VStack(alignment: .leading, spacing: 1) {
                Text("Playing on \(remote.activeDeviceName)")
                    .font(CodaTheme.mono(10.5, weight: .bold))
                    .foregroundStyle(CodaTheme.cyan)
                    .lineLimit(1)
                if let title = remote.title, !title.isEmpty {
                    Text("\(title)\(remote.artist.map { " — \($0)" } ?? "")")
                        .font(CodaTheme.mono(9.5, weight: .regular))
                        .foregroundStyle(CodaTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                Button {
                    Task { await player.sendRemoteCommand("prev") }
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CodaTheme.textPrimary)
                        .frame(width: 24, height: 24)
                        .background(CodaTheme.bgDeep.opacity(0.8))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                Button {
                    Task { await player.sendRemoteCommand("toggle") }
                } label: {
                    Image(systemName: remote.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CodaTheme.bgDeep)
                        .frame(width: 26, height: 24)
                        .background(CodaTheme.cyan)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    Task { await player.sendRemoteCommand("next") }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CodaTheme.textPrimary)
                        .frame(width: 24, height: 24)
                        .background(CodaTheme.bgDeep.opacity(0.8))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            Button {
                Task { await player.claimRemoteSession() }
            } label: {
                HStack(spacing: 5) {
                    if player.isClaimingSession {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "hifispeaker.and.arrow.forward.fill")
                            .font(.system(size: 10))
                    }
                    Text("Play on this device")
                        .font(CodaTheme.mono(10, weight: .bold))
                }
                .foregroundStyle(CodaTheme.bgDeep)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(CodaTheme.edgeGlowGradient)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(player.isClaimingSession)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(CodaTheme.panel.opacity(0.95))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(CodaTheme.cyan.opacity(0.55), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func transportButton(symbol: String, active: Bool, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? CodaTheme.cyan : CodaTheme.textSecondary)
                .frame(width: 28, height: 28)
                .background(active ? CodaTheme.panel : Color.clear)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Library Panes (Albums, Artists, Playlists, Search, Liked)

    private var albumsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let detail = library.selectedAlbumDetail {
                HStack {
                    Button {
                        library.selectedAlbumDetail = nil
                    } label: {
                        Label("All Albums", systemImage: "chevron.left")
                            .font(CodaTheme.mono(11, weight: .semibold))
                            .foregroundStyle(CodaTheme.cyan)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if let tracks = detail.song, !tracks.isEmpty {
                        Button {
                            player.play(tracks: tracks, startingAt: 0)
                            library.selectedSection = .nowPlaying
                        } label: {
                            Label("Play Album", systemImage: "play.fill")
                                .font(CodaTheme.mono(11, weight: .bold))
                                .foregroundStyle(CodaTheme.bgDeep)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(CodaTheme.edgeGlowGradient)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 14) {
                    CodaCoverArtImage(fileURL: library.coverURL(for: detail.coverArt), cornerRadius: 12, iconSize: 28)
                        .frame(width: 78, height: 78)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(detail.name)
                            .font(CodaTheme.mono(16, weight: .bold))
                        Text(detail.displayArtist)
                            .font(CodaTheme.mono(12, weight: .medium))
                            .foregroundStyle(CodaTheme.purple)
                        if let year = detail.year {
                            Text("\(year) • \(detail.song?.count ?? 0) tracks")
                                .font(CodaTheme.mono(10, weight: .regular))
                                .foregroundStyle(CodaTheme.textMuted)
                        }
                    }
                }

                trackListView(tracks: detail.song ?? [])
            } else {
                paneHeader(title: "ALBUMS", subtitle: "\(library.albums.count) loaded")
                if library.albums.isEmpty {
                    emptyLibraryHint("No albums loaded yet.")
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 14)], spacing: 14) {
                            ForEach(library.albums) { album in
                                Button {
                                    Task { await library.openAlbum(album) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        CodaCoverArtImage(
                                            fileURL: library.coverURL(for: album.coverArt),
                                            cornerRadius: 10,
                                            iconSize: 26
                                        )
                                        .frame(height: 124)
                                        Text(album.name)
                                            .font(CodaTheme.mono(11, weight: .bold))
                                            .foregroundStyle(CodaTheme.textPrimary)
                                            .lineLimit(1)
                                        Text(album.displayArtist)
                                            .font(CodaTheme.mono(9.5, weight: .regular))
                                            .foregroundStyle(CodaTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    .padding(8)
                                    .background(CodaTheme.panel.opacity(0.8))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(CodaTheme.border.opacity(0.6), lineWidth: 0.7)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
        .padding(18)
    }

    private var artistsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let artist = library.selectedArtistDetail {
                HStack {
                    Button {
                        library.selectedArtistDetail = nil
                    } label: {
                        Label("All Artists", systemImage: "chevron.left")
                            .font(CodaTheme.mono(11, weight: .semibold))
                            .foregroundStyle(CodaTheme.cyan)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(artist.name)
                        .font(CodaTheme.mono(14, weight: .bold))
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                        ForEach(artist.album ?? []) { album in
                            Button {
                                library.selectedSection = .albums
                                Task { await library.openAlbum(album) }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    CodaCoverArtImage(fileURL: library.coverURL(for: album.coverArt), cornerRadius: 10, iconSize: 24)
                                        .frame(height: 120)
                                    Text(album.name)
                                        .font(CodaTheme.mono(11, weight: .bold))
                                        .lineLimit(1)
                                    if let year = album.year {
                                        Text("\(year)")
                                            .font(CodaTheme.mono(9.5, weight: .regular))
                                            .foregroundStyle(CodaTheme.textMuted)
                                    }
                                }
                                .padding(8)
                                .background(CodaTheme.panel.opacity(0.8))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                paneHeader(title: "ARTISTS", subtitle: "\(library.artists.count) artists")
                if library.artists.isEmpty {
                    emptyLibraryHint("No artists loaded yet.")
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 14)], spacing: 14) {
                            ForEach(library.artists) { artist in
                                Button {
                                    Task { await library.openArtist(artist) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ArtistArtworkTile(
                                            artistName: artist.name,
                                            fileURL: library.coverURL(for: artist.coverArt),
                                            cornerRadius: 10
                                        )
                                        .frame(height: 124)

                                        Text(artist.name)
                                            .font(CodaTheme.mono(11, weight: .bold))
                                            .foregroundStyle(CodaTheme.textPrimary)
                                            .lineLimit(1)

                                        Text(artistAlbumCountLabel(artist.albumCount))
                                            .font(CodaTheme.mono(9.5, weight: .regular))
                                            .foregroundStyle(CodaTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    .padding(8)
                                    .background(CodaTheme.panel.opacity(0.8))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(CodaTheme.border.opacity(0.6), lineWidth: 0.7)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .onAppear {
                                    if let coverArt = artist.coverArt, !coverArt.isEmpty {
                                        library.prefetchCovers(ids: [coverArt])
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(18)
    }

    private var playlistsPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let playlist = library.selectedPlaylistDetail {
                HStack {
                    Button {
                        library.selectedPlaylistDetail = nil
                    } label: {
                        Label("All Playlists", systemImage: "chevron.left")
                            .font(CodaTheme.mono(11, weight: .semibold))
                            .foregroundStyle(CodaTheme.cyan)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if let entries = playlist.entry, !entries.isEmpty {
                        Button {
                            player.play(tracks: entries, startingAt: 0)
                            library.selectedSection = .nowPlaying
                        } label: {
                            Label("Play Playlist", systemImage: "play.fill")
                                .font(CodaTheme.mono(11, weight: .bold))
                                .foregroundStyle(CodaTheme.bgDeep)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(CodaTheme.edgeGlowGradient)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text(playlist.name)
                    .font(CodaTheme.mono(16, weight: .bold))
                trackListView(tracks: playlist.entry ?? [])
            } else {
                paneHeader(title: "PLAYLISTS", subtitle: "\(library.playlists.count) playlists")
                if library.playlists.isEmpty {
                    emptyLibraryHint("No playlists found on your server.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(library.playlists) { playlist in
                                Button {
                                    Task { await library.openPlaylist(playlist) }
                                } label: {
                                    HStack {
                                        Image(systemName: "music.note.list")
                                            .foregroundStyle(CodaTheme.cyan)
                                        Text(playlist.name)
                                            .font(CodaTheme.mono(12, weight: .semibold))
                                        Spacer()
                                        Text("\(playlist.songCount ?? 0) tracks")
                                            .font(CodaTheme.mono(10, weight: .regular))
                                            .foregroundStyle(CodaTheme.textMuted)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 10))
                                            .foregroundStyle(CodaTheme.textMuted)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .background(CodaTheme.panel.opacity(0.8))
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
        .padding(18)
    }

    private var searchPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            paneHeader(title: "SEARCH", subtitle: "Subsonic search3")
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(CodaTheme.cyan)
                TextField("Search tracks, albums, or artists...", text: $library.searchQuery)
                    .textFieldStyle(.plain)
                    .font(CodaTheme.mono(12, weight: .regular))
                    .onSubmit {
                        Task { await library.performSearch() }
                    }
                Button("Search") {
                    Task { await library.performSearch() }
                }
                .buttonStyle(.plain)
                .font(CodaTheme.mono(11, weight: .bold))
                .foregroundStyle(CodaTheme.bgDeep)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(CodaTheme.cyan)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(CodaTheme.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(CodaTheme.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if library.searchSongs.isEmpty {
                emptyLibraryHint("Enter a query and press Return to search your Navidrome library.")
            } else {
                trackListView(tracks: library.searchSongs)
            }
        }
        .padding(18)
    }

    private var likedPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                paneHeader(title: "LIKED TRACKS", subtitle: "\(library.likedSongs.count) starred")
                Spacer()
                if !library.likedSongs.isEmpty {
                    Button {
                        player.play(tracks: library.likedSongs, startingAt: 0)
                        library.selectedSection = .nowPlaying
                    } label: {
                        Label("Play All", systemImage: "play.fill")
                            .font(CodaTheme.mono(11, weight: .bold))
                            .foregroundStyle(CodaTheme.bgDeep)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(CodaTheme.edgeGlowGradient)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if library.likedSongs.isEmpty {
                emptyLibraryHint("Star tracks in Navidrome or CodaPulse to see them here.")
            } else {
                trackListView(tracks: library.likedSongs)
            }
        }
        .padding(18)
    }

    private func artistAlbumCountLabel(_ count: Int?) -> String {
        guard let count else { return "Artist" }
        return count == 1 ? "1 album" : "\(count) albums"
    }

    private func paneHeader(title: String, subtitle: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(CodaTheme.mono(14, weight: .bold))
                .foregroundStyle(CodaTheme.textPrimary)
            Text(subtitle)
                .font(CodaTheme.mono(10.5, weight: .regular))
                .foregroundStyle(CodaTheme.textMuted)
            Spacer()
            if library.isLoading {
                ProgressView().controlSize(.small)
            }
        }
    }

    private func emptyLibraryHint(_ message: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 26))
                .foregroundStyle(CodaTheme.textMuted)
            Text(library.config.isConfigured ? message : "Connect your Navidrome server in Settings to browse and stream.")
                .font(CodaTheme.mono(11.5, weight: .regular))
                .foregroundStyle(CodaTheme.textSecondary)
                .multilineTextAlignment(.center)
            if !library.config.isConfigured {
                Button("Open Settings") {
                    showingSettings = true
                }
                .buttonStyle(.plain)
                .font(CodaTheme.mono(11, weight: .bold))
                .foregroundStyle(CodaTheme.bgDeep)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(CodaTheme.edgeGlowGradient)
                .clipShape(Capsule())
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func trackListView(tracks: [SubsonicSong]) -> some View {
        ScrollView {
            LazyVStack(spacing: 5) {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, song in
                    let isCurrent = player.currentTrack?.id == song.id
                    HStack(spacing: 10) {
                        Button {
                            player.play(tracks: tracks, startingAt: idx)
                            library.selectedSection = .nowPlaying
                        } label: {
                            HStack(spacing: 10) {
                                Text(String(format: "%02d", song.track ?? (idx + 1)))
                                    .font(CodaTheme.mono(10, weight: .semibold))
                                    .foregroundStyle(isCurrent ? CodaTheme.cyan : CodaTheme.textMuted)
                                    .frame(width: 24, alignment: .leading)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(song.title)
                                        .font(CodaTheme.mono(11.5, weight: .semibold))
                                        .foregroundStyle(isCurrent ? CodaTheme.cyan : CodaTheme.textPrimary)
                                        .lineLimit(1)
                                    Text("\(song.displayArtist) • \(song.displayAlbum)")
                                        .font(CodaTheme.mono(9.5, weight: .regular))
                                        .foregroundStyle(CodaTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Text(song.audioSpecSummary)
                                    .font(CodaTheme.mono(9, weight: .medium))
                                    .foregroundStyle(CodaTheme.textMuted)
                                    .lineLimit(1)

                                Text(song.formattedDuration)
                                    .font(CodaTheme.mono(10, weight: .medium))
                                    .foregroundStyle(CodaTheme.textSecondary)
                                    .frame(width: 38, alignment: .trailing)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            player.enqueueNext(song)
                        } label: {
                            Image(systemName: "text.badge.plus")
                                .font(.system(size: 11))
                                .foregroundStyle(CodaTheme.textMuted)
                        }
                        .buttonStyle(.plain)
                        .help("Play Next")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(isCurrent ? CodaTheme.panel : CodaTheme.bgStorm.opacity(0.75))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isCurrent ? CodaTheme.cyan.opacity(0.5) : CodaTheme.border.opacity(0.45), lineWidth: 0.7)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }
}

private struct ArtistArtworkTile: View {
    let artistName: String
    let fileURL: URL?
    let cornerRadius: CGFloat

    private var initials: String {
        let words = artistName
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "/" })
            .map { $0.filter { $0.isLetter || $0.isNumber } }
            .filter { !$0.isEmpty }

        if words.count >= 2 {
            let first = words[0].prefix(1)
            let second = words[1].prefix(1)
            return String(first + second).uppercased()
        }
        if let firstWord = words.first {
            return String(firstWord.prefix(2)).uppercased()
        }
        return ""
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [CodaTheme.panel, CodaTheme.bgDeep],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                if let fileURL, let image = NSImage(contentsOf: fileURL) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        RadialGradient(
                            colors: [
                                CodaTheme.purple.opacity(0.22),
                                CodaTheme.blue.opacity(0.10),
                                Color.clear,
                            ],
                            center: .topLeading,
                            startRadius: 6,
                            endRadius: 110
                        )

                        Circle()
                            .fill(CodaTheme.bgStorm.opacity(0.9))
                            .frame(width: 60, height: 60)
                            .overlay(
                                Circle()
                                    .strokeBorder(CodaTheme.edgeGlowGradient.opacity(0.6), lineWidth: 1.1)
                            )
                            .shadow(color: CodaTheme.purple.opacity(0.22), radius: CodaTheme.glowRadius(8))

                        if initials.isEmpty {
                            Image(systemName: "music.mic")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(CodaTheme.edgeGlowGradient)
                        } else {
                            Text(initials)
                                .font(CodaTheme.mono(22, weight: .bold))
                                .foregroundStyle(CodaTheme.edgeGlowGradient)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(CodaTheme.edgeGlowGradient.opacity(0.45), lineWidth: 1)
            )
    }
}

private struct HoverLinkButton: View {
    let text: String
    let font: Font
    let normalColor: Color
    let hoverColor: Color
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(font)
                .foregroundStyle(isHovered ? hoverColor : normalColor)
                .underline(isHovered, color: hoverColor.opacity(0.85))
                .lineLimit(1)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }
}

private struct WindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            configure(window: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(window: nsView.window)
        }
    }

    private func configure(window: NSWindow?) {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor(CodaTheme.bgDeep)
    }
}
