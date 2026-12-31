import AppKit
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

public enum CodaThemePreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case tokyoStorm = "tokyoStorm"
    case basalt = "basalt"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tokyoStorm: return "Tokyo Storm"
        case .basalt: return "Basalt"
        }
    }

    public var subtitle: String {
        switch self {
        case .tokyoStorm: return "JetBrains Mono • Neon Storm"
        case .basalt: return "Plus Jakarta / IBM Plex • Warm Brass"
        }
    }
}

@MainActor
public final class CodaThemeStore: ObservableObject {
    public static let shared = CodaThemeStore()

    @Published public private(set) var preset: CodaThemePreset

    private init() {
        let loaded = CodaSharedStore.shared.loadThemePreset()
        self.preset = loaded
        CodaTheme.activePreset = loaded
    }

    public func setPreset(_ newPreset: CodaThemePreset) {
        guard preset != newPreset else { return }
        CodaTheme.activePreset = newPreset
        preset = newPreset
        CodaSharedStore.shared.saveThemePreset(newPreset)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: CodaConstants.nowPlayingWidgetKind)
        #endif
    }
}

public enum CodaTheme {
    private static let presetLock = NSLock()
    private static var _activePreset: CodaThemePreset = CodaSharedStore.shared.loadThemePreset()

    public static var activePreset: CodaThemePreset {
        get {
            presetLock.lock()
            defer { presetLock.unlock() }
            return _activePreset
        }
        set {
            presetLock.lock()
            _activePreset = newValue
            presetLock.unlock()
        }
    }

    public static var isBasalt: Bool {
        activePreset == .basalt
    }

    public static func glowRadius(_ radius: CGFloat) -> CGFloat {
        isBasalt ? 0 : radius
    }

    // MARK: - Surfaces & Borders

    public static var bgDeep: Color {
        isBasalt ? Color(hex: 0x11161D) : Color(hex: 0x1A1B26)
    }

    public static var bgStorm: Color {
        isBasalt ? Color(hex: 0x171E27) : Color(hex: 0x24283B)
    }

    public static var panel: Color {
        isBasalt ? Color(hex: 0x1F2833) : Color(hex: 0x292E42)
    }

    public static var border: Color {
        isBasalt ? Color(hex: 0x2D3745) : Color(hex: 0x3B4261)
    }

    // MARK: - Text

    public static var textPrimary: Color {
        isBasalt ? Color(hex: 0xE6ECF2) : Color(hex: 0xC0CAF5)
    }

    public static var textSecondary: Color {
        isBasalt ? Color(hex: 0xA7B4C4) : Color(hex: 0xA9B1D6)
    }

    public static var textMuted: Color {
        isBasalt ? Color(hex: 0x788699) : Color(hex: 0x565F89)
    }

    // MARK: - Accents & Semantics

    public static var purple: Color {
        isBasalt ? Color(hex: 0xB0936A) : Color(hex: 0xBB9AF7)
    }

    public static var cyan: Color {
        isBasalt ? Color(hex: 0x6EA0BC) : Color(hex: 0x7DCFFF)
    }

    public static var blue: Color {
        isBasalt ? Color(hex: 0x6EA0BC) : Color(hex: 0x7AA2F7)
    }

    public static var green: Color {
        isBasalt ? Color(hex: 0x6D9C7E) : Color(hex: 0x9ECE6A)
    }

    public static var amber: Color {
        isBasalt ? Color(hex: 0xC2955B) : Color(hex: 0xE0AF68)
    }

    public static var red: Color {
        isBasalt ? Color(hex: 0xBE6B6B) : Color(hex: 0xF7768E)
    }

    public static var edgeGlowGradient: LinearGradient {
        if isBasalt {
            return LinearGradient(
                colors: [Color(hex: 0xB0936A), Color(hex: 0x9C815C)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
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

    // MARK: - Typography

    private static func resolveFont(_ candidates: [String]) -> String? {
        for name in candidates {
            if NSFont(name: name, size: 12) != nil { return name }
        }
        return nil
    }

    // Tokyo Storm: JetBrains Mono
    private static let tokyoMonoRegular = resolveFont([
        "JetBrainsMonoNFM-Regular", "JetBrainsMono-Regular", "JetBrains Mono", "JetBrainsMonoNF-Regular"
    ])
    private static let tokyoMonoMedium = resolveFont([
        "JetBrainsMonoNFM-Medium", "JetBrainsMono-Medium", "JetBrainsMonoNFM-SemiBold", "JetBrainsMono-SemiBold", "JetBrains Mono"
    ])
    private static let tokyoMonoBold = resolveFont([
        "JetBrainsMonoNFM-Bold", "JetBrainsMono-Bold", "JetBrainsMonoNFM-SemiBold", "JetBrainsMono-SemiBold", "JetBrains Mono"
    ])

    // Basalt: IBM Plex Mono
    private static let basaltMonoRegular = resolveFont([
        "IBMPlexMono", "IBMPlexMono-Regular", "IBM Plex Mono"
    ])
    private static let basaltMonoMedium = resolveFont([
        "IBMPlexMono-Medm", "IBMPlexMono-Medium", "IBMPlexMono-SmBld", "IBMPlexMono-SemiBold", "IBMPlexMono"
    ])
    private static let basaltMonoBold = resolveFont([
        "IBMPlexMono-Bold", "IBMPlexMono-SmBld", "IBMPlexMono-SemiBold", "IBMPlexMono"
    ])

    // Basalt: Plus Jakarta Sans (Headings)
    private static let basaltHeadingMedium = resolveFont([
        "PlusJakartaSans-Medium", "PlusJakartaSans-SemiBold", "PlusJakartaSans-Regular"
    ])
    private static let basaltHeadingBold = resolveFont([
        "PlusJakartaSans-Bold", "PlusJakartaSans-SemiBold", "PlusJakartaSans-Medium"
    ])

    // Basalt: IBM Plex Sans (Body / UI)
    private static let basaltBodyRegular = resolveFont([
        "IBMPlexSans", "IBMPlexSans-Regular", "IBM Plex Sans"
    ])
    private static let basaltBodyMedium = resolveFont([
        "IBMPlexSans-Medm", "IBMPlexSans-Medium", "IBMPlexSans-SmBld", "IBMPlexSans-SemiBold", "IBMPlexSans"
    ])
    private static let basaltBodyBold = resolveFont([
        "IBMPlexSans-Bold", "IBMPlexSans-SmBld", "IBMPlexSans-SemiBold", "IBMPlexSans"
    ])

    public static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String?
        if isBasalt {
            switch weight {
            case .bold, .heavy, .black:
                name = basaltMonoBold ?? basaltMonoMedium ?? basaltMonoRegular
            case .medium, .semibold:
                name = basaltMonoMedium ?? basaltMonoRegular
            default:
                name = basaltMonoRegular
            }
        } else {
            switch weight {
            case .bold, .heavy, .black:
                name = tokyoMonoBold ?? tokyoMonoMedium ?? tokyoMonoRegular
            case .medium, .semibold:
                name = tokyoMonoMedium ?? tokyoMonoRegular
            default:
                name = tokyoMonoRegular
            }
        }
        if let name {
            return .custom(name, size: size)
        }
        return .system(size: size, weight: weight, design: .monospaced)
    }

    public static func heading(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        guard isBasalt else {
            return mono(size, weight: weight)
        }
        let name: String?
        switch weight {
        case .bold, .heavy, .black, .semibold:
            name = basaltHeadingBold ?? basaltHeadingMedium
        default:
            name = basaltHeadingMedium ?? basaltHeadingBold
        }
        if let name {
            return .custom(name, size: size)
        }
        return .system(size: size, weight: weight, design: .default)
    }

    public static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        guard isBasalt else {
            return mono(size, weight: weight)
        }
        let name: String?
        switch weight {
        case .bold, .heavy, .black:
            name = basaltBodyBold ?? basaltBodyMedium ?? basaltBodyRegular
        case .medium, .semibold:
            name = basaltBodyMedium ?? basaltBodyRegular
        default:
            name = basaltBodyRegular
        }
        if let name {
            return .custom(name, size: size)
        }
        return .system(size: size, weight: weight, design: .default)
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

/// Faint radial micro-dash backdrop inspired by precision audio telemetry consoles (Tokyo Storm only).
public struct RadialMicroDashBackground: View {
    public init() {}

    public var body: some View {
        ZStack {
            CodaTheme.backgroundGradient

            if !CodaTheme.isBasalt {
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
                .strokeBorder(
                    CodaTheme.isBasalt
                        ? AnyShapeStyle(CodaTheme.border)
                        : AnyShapeStyle(CodaTheme.edgeGlowGradient.opacity(0.45)),
                    lineWidth: 1
                )
        )
    }
}
