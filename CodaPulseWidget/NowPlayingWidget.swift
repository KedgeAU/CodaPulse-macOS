import AppIntents
import SwiftUI
import WidgetKit

struct NowPlayingEntry: TimelineEntry {
    let date: Date
    let snapshot: PlaybackSnapshot?
    let coverURL: URL?
    let theme: CodaThemePreset
}

struct NowPlayingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(
            date: Date(),
            snapshot: .sample,
            coverURL: nil,
            theme: CodaSharedStore.shared.loadThemePreset()
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        if context.isPreview {
            completion(
                NowPlayingEntry(
                    date: Date(),
                    snapshot: .sample,
                    coverURL: nil,
                    theme: CodaSharedStore.shared.loadThemePreset()
                )
            )
            return
        }
        completion(loadCurrentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        let entry = loadCurrentEntry()
        let nextRefresh = Date().addingTimeInterval(entry.snapshot?.isPlaying == true ? 60 : 15 * 60)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadCurrentEntry() -> NowPlayingEntry {
        let theme = CodaSharedStore.shared.loadThemePreset()
        CodaTheme.activePreset = theme
        let snapshot = CodaSharedStore.shared.loadPlaybackSnapshot()
        let coverURL: URL?
        if let coverID = snapshot?.coverArtID, !coverID.isEmpty {
            let candidate = CodaSharedStore.shared.coverArtFileURL(for: coverID)
            coverURL = FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
        } else {
            coverURL = nil
        }
        return NowPlayingEntry(date: Date(), snapshot: snapshot, coverURL: coverURL, theme: theme)
    }
}

struct CodaPulseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NowPlayingEntry

    var body: some View {
        let _ = { CodaTheme.activePreset = entry.theme }()
        ZStack {
            if let snapshot = entry.snapshot {
                if family == .systemMedium {
                    mediumView(snapshot)
                } else {
                    smallView(snapshot)
                }
            } else {
                idleView
            }

            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    CodaTheme.isBasalt
                        ? AnyShapeStyle(CodaTheme.border)
                        : AnyShapeStyle(CodaTheme.edgeGlowGradient.opacity(0.55)),
                    lineWidth: CodaTheme.isBasalt ? 1 : 1.25
                )
                .shadow(color: CodaTheme.purple.opacity(0.3), radius: CodaTheme.glowRadius(6))
                .padding(1)
                .allowsHitTesting(false)
        }
        .foregroundStyle(CodaTheme.textPrimary)
        .unredacted()
        .containerBackground(for: .widget) {
            CodaTheme.backgroundGradient
        }
    }

    private func smallView(_ snapshot: PlaybackSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                CodaCoverArtImage(fileURL: entry.coverURL, cornerRadius: 9, iconSize: 18)
                    .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.isPlaying ? "NOW PLAYING" : "PAUSED")
                        .font(CodaTheme.mono(7.5, weight: .bold))
                        .foregroundStyle(CodaTheme.cyan)
                    Text(snapshot.title)
                        .font(CodaTheme.heading(10.5, weight: .bold))
                        .foregroundStyle(CodaTheme.textPrimary)
                        .lineLimit(2)
                }
            }

            Text(snapshot.artist)
                .font(CodaTheme.body(9.5, weight: .medium))
                .foregroundStyle(CodaTheme.purple)
                .lineLimit(1)

            widgetProgressBar(progress: snapshot.progressFraction)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Spacer()
                Button(intent: TogglePlayPauseIntent()) {
                    Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CodaTheme.bgDeep)
                        .frame(width: 30, height: 24)
                        .background(CodaTheme.edgeGlowGradient)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button(intent: NextTrackIntent()) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CodaTheme.textPrimary)
                        .frame(width: 28, height: 24)
                        .background(CodaTheme.panel)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(12)
    }

    private func mediumView(_ snapshot: PlaybackSnapshot) -> some View {
        HStack(spacing: 13) {
            CodaCoverArtImage(fileURL: entry.coverURL, cornerRadius: 12, iconSize: 32)
                .frame(width: 112, height: 112)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(snapshot.isPlaying ? CodaTheme.green : CodaTheme.amber)
                        .frame(width: 6, height: 6)
                    Text(snapshot.isPlaying ? "CODAPULSE • PLAYING" : "CODAPULSE • PAUSED")
                        .font(CodaTheme.mono(8.5, weight: .bold))
                        .foregroundStyle(CodaTheme.cyan)
                        .lineLimit(1)
                    Spacer()
                }

                Text(snapshot.title)
                    .font(CodaTheme.heading(13, weight: .bold))
                    .foregroundStyle(CodaTheme.textPrimary)
                    .lineLimit(1)

                Text("\(snapshot.artist) • \(snapshot.album)")
                    .font(CodaTheme.body(10, weight: .medium))
                    .foregroundStyle(CodaTheme.textSecondary)
                    .lineLimit(1)

                widgetProgressBar(progress: snapshot.progressFraction)

                HStack {
                    Text(SubsonicSong.formatTime(snapshot.estimatedElapsed))
                        .font(CodaTheme.mono(8.5, weight: .medium))
                        .foregroundStyle(CodaTheme.textMuted)
                    Spacer()
                    Text(SubsonicSong.formatTime(snapshot.duration))
                        .font(CodaTheme.mono(8.5, weight: .medium))
                        .foregroundStyle(CodaTheme.textMuted)
                }

                Spacer(minLength: 0)

                HStack(spacing: 8) {
                    Button(intent: PreviousTrackIntent()) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CodaTheme.textSecondary)
                            .frame(width: 28, height: 24)
                            .background(CodaTheme.panel)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(intent: TogglePlayPauseIntent()) {
                        Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(CodaTheme.bgDeep)
                            .frame(width: 36, height: 24)
                            .background(CodaTheme.edgeGlowGradient)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(intent: NextTrackIntent()) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CodaTheme.textSecondary)
                            .frame(width: 28, height: 24)
                            .background(CodaTheme.panel)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text(snapshot.codecBadge)
                        .font(CodaTheme.mono(8.5, weight: .bold))
                        .foregroundStyle(CodaTheme.purple)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(13)
    }

    private var idleView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "waveform")
                    .foregroundStyle(CodaTheme.cyan)
                Text("CODAPULSE")
                    .font(CodaTheme.mono(10, weight: .bold))
                Spacer()
            }
            Spacer()
            Text("Nothing playing yet")
                .font(CodaTheme.mono(12, weight: .bold))
                .foregroundStyle(CodaTheme.textPrimary)
            Text("Launch CodaPulse to stream from Navidrome.")
                .font(CodaTheme.mono(9.5, weight: .regular))
                .foregroundStyle(CodaTheme.textSecondary)
                .lineLimit(2)
            Spacer()
        }
        .padding(13)
    }

    private func widgetProgressBar(progress: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(CodaTheme.panel)
                Capsule()
                    .fill(CodaTheme.edgeGlowGradient)
                    .frame(width: max(4, geo.size.width * min(max(progress, 0), 1)))
            }
        }
        .frame(height: 5)
    }
}

struct CodaPulseNowPlayingWidget: Widget {
    let kind: String = CodaConstants.nowPlayingWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NowPlayingProvider()) { entry in
            CodaPulseWidgetView(entry: entry)
        }
        .configurationDisplayName("CodaPulse Now Playing")
        .description("Live Navidrome track info, artwork, progress bar, and interactive playback controls.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}
