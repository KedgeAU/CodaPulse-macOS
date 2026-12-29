import SwiftUI

struct WaveformSeekBar: View {
    let trackID: String
    let elapsed: Double
    let duration: Double
    let onSeek: (Double) -> Void

    @State private var dragFraction: Double?

    private let barCount = 54

    private var activeFraction: Double {
        if let dragFraction { return dragFraction }
        guard duration > 0 else { return 0 }
        return min(max(elapsed / duration, 0), 1)
    }

    private var displayedElapsed: Double {
        if let dragFraction, duration > 0 {
            return dragFraction * duration
        }
        return elapsed
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let heights = deterministicBars(for: trackID, count: barCount)
                let spacing: CGFloat = 2.5
                let totalSpacing = spacing * CGFloat(barCount - 1)
                let barWidth = max(2.0, (geo.size.width - totalSpacing) / CGFloat(barCount))

                HStack(alignment: .center, spacing: spacing) {
                    ForEach(0..<barCount, id: \.self) { index in
                        let barPos = Double(index) / Double(max(barCount - 1, 1))
                        let isPlayed = barPos <= activeFraction
                        let barHeight = max(4, heights[index] * geo.size.height)

                        Capsule()
                            .fill(
                                isPlayed
                                    ? AnyShapeStyle(
                                        LinearGradient(
                                            colors: [CodaTheme.purple, CodaTheme.cyan],
                                            startPoint: .bottom,
                                            endPoint: .top
                                        )
                                    )
                                    : AnyShapeStyle(CodaTheme.border.opacity(0.65))
                            )
                            .frame(width: barWidth, height: barHeight)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard duration > 0 else { return }
                            let fraction = min(max(Double(value.location.x / max(geo.size.width, 1)), 0), 1)
                            dragFraction = fraction
                        }
                        .onEnded { value in
                            guard duration > 0 else {
                                dragFraction = nil
                                return
                            }
                            let fraction = min(max(Double(value.location.x / max(geo.size.width, 1)), 0), 1)
                            dragFraction = nil
                            onSeek(fraction * duration)
                        }
                )
            }
            .frame(height: 34)

            HStack {
                Text(SubsonicSong.formatTime(displayedElapsed))
                    .font(CodaTheme.mono(10.5, weight: .medium))
                    .foregroundStyle(CodaTheme.textSecondary)
                Spacer()
                Text("-\(SubsonicSong.formatTime(max(0, duration - displayedElapsed)))")
                    .font(CodaTheme.mono(10.5, weight: .medium))
                    .foregroundStyle(CodaTheme.textMuted)
            }
        }
    }

    /// Generates a deterministic, musical waveform silhouette seeded by the current track ID.
    private func deterministicBars(for seed: String, count: Int) -> [CGFloat] {
        var hash: UInt64 = 1469598103934665603
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return (0..<count).map { i in
            let phase = Double(i) / Double(count)
            let envelope = 0.35 + 0.65 * sin(phase * .pi)
            let mixed = hash ^ (UInt64(i + 1) &* 0x9E3779B97F4A7C15)
            let normalized = Double(mixed % 1000) / 1000.0
            let wave = 0.25 + 0.55 * abs(sin(phase * 11.0 + normalized * 2.4))
            return CGFloat(min(1.0, max(0.18, wave * envelope + 0.14)))
        }
    }
}
