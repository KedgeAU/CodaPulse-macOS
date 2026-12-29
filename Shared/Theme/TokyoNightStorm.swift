import AppKit
import SwiftUI

public enum CodaTheme {
    public static let bgDeep = Color(hex: 0x1A1B26)
    public static let bgStorm = Color(hex: 0x24283B)
    public static let panel = Color(hex: 0x292E42)
    public static let border = Color(hex: 0x3B4261)

    public static let textPrimary = Color(hex: 0xC0CAF5)
    public static let textSecondary = Color(hex: 0xA9B1D6)
    public static let textMuted = Color(hex: 0x565F89)

    public static let purple = Color(hex: 0xBB9AF7)
    public static let cyan = Color(hex: 0x7DCFFF)
    public static let blue = Color(hex: 0x7AA2F7)
    public static let green = Color(hex: 0x9ECE6A)
    public static let amber = Color(hex: 0xE0AF68)
    public static let red = Color(hex: 0xF7768E)

    public static var edgeGlowGradient: LinearGradient {
        LinearGradient(
            colors: [purple, blue, cyan],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [bgStorm, bgDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private static let monoRegularName: String? = {
        for name in ["JetBrainsMono-Regular", "JetBrains Mono", "JetBrainsMonoNF-Regular"] {
            if NSFont(name: name, size: 12) != nil { return name }
        }
        return nil
    }()

    private static let monoMediumName: String? = {
        for name in ["JetBrainsMono-Medium", "JetBrainsMono-SemiBold", "JetBrainsMono-Bold", "JetBrains Mono"] {
            if NSFont(name: name, size: 12) != nil { return name }
        }
        return nil
    }()

    private static let monoBoldName: String? = {
        for name in ["JetBrainsMono-Bold", "JetBrainsMono-SemiBold", "JetBrains Mono"] {
            if NSFont(name: name, size: 12) != nil { return name }
        }
        return nil
    }()

    public static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String?
        switch weight {
        case .bold, .heavy, .black:
            name = monoBoldName ?? monoMediumName ?? monoRegularName
        case .medium, .semibold:
            name = monoMediumName ?? monoRegularName
        default:
            name = monoRegularName
        }
        if let name {
            return .custom(name, size: size)
        }
        return .system(size: size, weight: weight, design: .monospaced)
    }
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

/// Faint radial micro-dash backdrop inspired by precision audio telemetry consoles.
public struct RadialMicroDashBackground: View {
    public init() {}

    public var body: some View {
        ZStack {
            CodaTheme.backgroundGradient

            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.62, y: size.height * 0.45)
                let maxRadius = hypot(size.width, size.height) * 0.68
                let ringStep: CGFloat = 28

                var radius: CGFloat = 44
                while radius < maxRadius {
                    let count = max(18, Int((2 * .pi * radius) / 16))
                    let opacity = max(0.025, 0.085 * (1.0 - Double(radius / maxRadius)))
                    var path = Path()
                    for i in 0..<count {
                        let angle = (Double(i) / Double(count)) * 2.0 * .pi
                        let inner = CGPoint(
                            x: center.x + CGFloat(cos(angle)) * radius,
                            y: center.y + CGFloat(sin(angle)) * radius
                        )
                        let outer = CGPoint(
                            x: center.x + CGFloat(cos(angle)) * (radius + 4.0),
                            y: center.y + CGFloat(sin(angle)) * (radius + 4.0)
                        )
                        path.move(to: inner)
                        path.addLine(to: outer)
                    }
                    let tint = radius.truncatingRemainder(dividingBy: 56) < 28
                        ? CodaTheme.purple.opacity(opacity)
                        : CodaTheme.cyan.opacity(opacity)
                    context.stroke(path, with: .color(tint), lineWidth: 0.8)
                    radius += ringStep
                }
            }
            .allowsHitTesting(false)
        }
    }
}

public struct CodaCoverArtImage: View {
    public let fileURL: URL?
    public let cornerRadius: CGFloat
    public let iconSize: CGFloat

    public init(fileURL: URL?, cornerRadius: CGFloat = 12, iconSize: CGFloat = 34) {
        self.fileURL = fileURL
        self.cornerRadius = cornerRadius
        self.iconSize = iconSize
    }

    public var body: some View {
        Group {
            if let fileURL, let image = NSImage(contentsOf: fileURL) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [CodaTheme.panel, CodaTheme.bgDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "waveform")
                        .font(.system(size: iconSize, weight: .semibold))
                        .foregroundStyle(CodaTheme.edgeGlowGradient)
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
