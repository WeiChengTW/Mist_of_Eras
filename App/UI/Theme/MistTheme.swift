import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Appearance Mode (System / Light / Dark)

/// 使用者可選外觀模式：跟隨系統、日間淺色、夜霧深色
public enum AppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "跟隨系統"
        case .light: return "淺色版"
        case .dark: return "深色版"
        }
    }

    public var symbolName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - 6 Curated Theme Presets (Each with full Dark + Light WCAG AA+ Palettes)

/// 六套精選歷史製圖與博物館美學主題配色（每套皆具完整深色版＋淺色版）
public enum AppThemePreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case archivalGold
    case imperialJade
    case maritimeCartography
    case kyotoVermilion
    case classicalMarble
    case nordicMist

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .archivalGold: return "古捲鎏金"
        case .imperialJade: return "翡翠古韻"
        case .maritimeCartography: return "大航海海圖"
        case .kyotoVermilion: return "古都朱漆"
        case .classicalMarble: return "羅馬大理石"
        case .nordicMist: return "極夜銀霧"
        }
    }

    public var englishName: String {
        switch self {
        case .archivalGold: return "Archival Gold"
        case .imperialJade: return "Imperial Jade"
        case .maritimeCartography: return "Maritime Chart"
        case .kyotoVermilion: return "Kyoto Vermilion"
        case .classicalMarble: return "Classical Marble"
        case .nordicMist: return "Nordic Mist"
        }
    }

    public var tagline: String {
        switch self {
        case .archivalGold: return "夜霧藍黑 × 羊皮紙暖金與朱砂古印"
        case .imperialJade: return "青瓷松影 × 翡翠玉石與典藏銅金"
        case .maritimeCartography: return "深海經緯 × 羅盤黃銅與海沫青藍"
        case .kyotoVermilion: return "京都漆墨 × 鳥居朱紅與金箔和紙"
        case .classicalMarble: return "古羅馬岩灰 × 陶土橘金與溫潤洞石"
        case .nordicMist: return "極光峽灣 × 冰霜銀藍與北境莓紅"
        }
    }

    public func palette(isDark: Bool) -> ThemePalette {
        switch self {
        case .archivalGold:
            return isDark ? .archivalGoldDark : .archivalGoldLight
        case .imperialJade:
            return isDark ? .imperialJadeDark : .imperialJadeLight
        case .maritimeCartography:
            return isDark ? .maritimeDark : .maritimeLight
        case .kyotoVermilion:
            return isDark ? .kyotoDark : .kyotoLight
        case .classicalMarble:
            return isDark ? .marbleDark : .marbleLight
        case .nordicMist:
            return isDark ? .nordicDark : .nordicLight
        }
    }
}

// MARK: - Complete Semantic Theme Palette

public struct ThemePalette: Sendable, Equatable {
    public let preset: AppThemePreset
    public let isDark: Bool

    // Surfaces
    public let backgroundTop: Color
    public let backgroundMid: Color
    public let backgroundBottom: Color
    public let surface: Color
    public let elevatedSurface: Color
    public let mistVeil: Color
    public let glassTint: Color
    public let glassTintOpacity: Double

    // Typography (WCAG AA+ guaranteed)
    public let primaryText: Color
    public let secondaryText: Color
    public let mutedText: Color

    // Brand Accents
    public let accent: Color
    public let accentBright: Color
    public let accentDeep: Color
    public let accentForeground: Color
    public let secondaryAccent: Color
    public let sealColor: Color
    public let sealDeepColor: Color

    // Borders & Shadows
    public let border: Color
    public let subtleBorder: Color
    public let cardShadow: Color

    // Archival Certificate Parchment Tokens
    public let parchmentLight: Color
    public let parchmentMid: Color
    public let parchmentAged: Color
    public let parchmentInk: Color
    public let parchmentSepia: Color

    // MapKit & Fog Tokens (RGBA components for Sendable safety)
    public let mapFogRGBA: (Double, Double, Double, Double)
    public let mapTrailRGBA: (Double, Double, Double, Double)
    public let mapHeatTintRGBA: (Double, Double, Double, Double)
    public let mapAccentRGBA: (Double, Double, Double, Double)

    public static func == (lhs: ThemePalette, rhs: ThemePalette) -> Bool {
        lhs.preset == rhs.preset && lhs.isDark == rhs.isDark
    }

    // MARK: - Computed Gradients

    public var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [backgroundTop, backgroundMid, backgroundBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public var accentShimmerGradient: LinearGradient {
        LinearGradient(
            colors: [accentDeep, accent, accentBright, accent, accentDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public var accentButtonGradient: LinearGradient {
        LinearGradient(
            colors: isDark ? [accentBright, accent, accentDeep] : [accent, accentDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public var sealGradient: LinearGradient {
        LinearGradient(
            colors: [sealColor, sealDeepColor],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public var parchmentGradient: LinearGradient {
        LinearGradient(
            colors: [parchmentLight, parchmentMid, parchmentAged],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public var swatchColors: [Color] {
        [backgroundMid, surface, accent, sealColor]
    }

    #if canImport(UIKit)
    public var mapFogUIColor: UIColor {
        UIColor(red: mapFogRGBA.0, green: mapFogRGBA.1, blue: mapFogRGBA.2, alpha: mapFogRGBA.3)
    }

    public var mapTrailUIColor: UIColor {
        UIColor(red: mapTrailRGBA.0, green: mapTrailRGBA.1, blue: mapTrailRGBA.2, alpha: mapTrailRGBA.3)
    }

    public var mapHeatTintUIColor: UIColor {
        UIColor(red: mapHeatTintRGBA.0, green: mapHeatTintRGBA.1, blue: mapHeatTintRGBA.2, alpha: mapHeatTintRGBA.3)
    }

    public var mapAccentUIColor: UIColor {
        UIColor(red: mapAccentRGBA.0, green: mapAccentRGBA.1, blue: mapAccentRGBA.2, alpha: mapAccentRGBA.3)
    }
    #endif
}

// MARK: - 12 Hand-Crafted Palettes (6 Dark + 6 Light)

public extension ThemePalette {

    // 1. 古捲鎏金 (Archival Gold)
    static let archivalGoldDark = ThemePalette(
        preset: .archivalGold, isDark: true,
        backgroundTop: Color(red: 0.047, green: 0.071, blue: 0.122),
        backgroundMid: Color(red: 0.055, green: 0.082, blue: 0.137),
        backgroundBottom: Color(red: 0.078, green: 0.110, blue: 0.180),
        surface: Color(red: 0.090, green: 0.129, blue: 0.204),
        elevatedSurface: Color(red: 0.125, green: 0.173, blue: 0.263),
        mistVeil: Color(red: 0.220, green: 0.282, blue: 0.380),
        glassTint: Color(red: 0.055, green: 0.082, blue: 0.137),
        glassTintOpacity: 0.72,
        primaryText: Color(red: 0.961, green: 0.929, blue: 0.859),
        secondaryText: Color(red: 0.788, green: 0.824, blue: 0.878),
        mutedText: Color(red: 0.561, green: 0.620, blue: 0.706),
        accent: Color(red: 0.847, green: 0.698, blue: 0.427),
        accentBright: Color(red: 0.965, green: 0.847, blue: 0.569),
        accentDeep: Color(red: 0.647, green: 0.475, blue: 0.243),
        accentForeground: Color(red: 0.129, green: 0.102, blue: 0.075),
        secondaryAccent: Color(red: 0.255, green: 0.725, blue: 0.588),
        sealColor: Color(red: 0.784, green: 0.235, blue: 0.200),
        sealDeepColor: Color(red: 0.565, green: 0.137, blue: 0.114),
        border: Color(red: 0.847, green: 0.698, blue: 0.427),
        subtleBorder: Color(red: 0.45, green: 0.52, blue: 0.64),
        cardShadow: Color.black.opacity(0.42),
        parchmentLight: Color(red: 0.976, green: 0.953, blue: 0.898),
        parchmentMid: Color(red: 0.957, green: 0.922, blue: 0.847),
        parchmentAged: Color(red: 0.898, green: 0.839, blue: 0.729),
        parchmentInk: Color(red: 0.145, green: 0.118, blue: 0.094),
        parchmentSepia: Color(red: 0.376, green: 0.306, blue: 0.235),
        mapFogRGBA: (0.047, 0.075, 0.129, 0.82),
        mapTrailRGBA: (0.965, 0.847, 0.569, 0.94),
        mapHeatTintRGBA: (0.920, 0.690, 0.280, 1.0),
        mapAccentRGBA: (0.847, 0.698, 0.427, 1.0)
    )

    static let archivalGoldLight = ThemePalette(
        preset: .archivalGold, isDark: false,
        backgroundTop: Color(red: 0.973, green: 0.957, blue: 0.922),
        backgroundMid: Color(red: 0.953, green: 0.929, blue: 0.878),
        backgroundBottom: Color(red: 0.925, green: 0.894, blue: 0.831),
        surface: Color(red: 0.996, green: 0.988, blue: 0.969),
        elevatedSurface: Color(red: 0.941, green: 0.914, blue: 0.859),
        mistVeil: Color(red: 0.776, green: 0.733, blue: 0.659),
        glassTint: Color(red: 0.992, green: 0.984, blue: 0.961),
        glassTintOpacity: 0.88,
        primaryText: Color(red: 0.118, green: 0.094, blue: 0.075),
        secondaryText: Color(red: 0.302, green: 0.251, blue: 0.204),
        mutedText: Color(red: 0.435, green: 0.380, blue: 0.325),
        accent: Color(red: 0.635, green: 0.443, blue: 0.145),
        accentBright: Color(red: 0.761, green: 0.549, blue: 0.196),
        accentDeep: Color(red: 0.498, green: 0.337, blue: 0.098),
        accentForeground: Color(red: 0.996, green: 0.988, blue: 0.969),
        secondaryAccent: Color(red: 0.094, green: 0.494, blue: 0.376),
        sealColor: Color(red: 0.729, green: 0.184, blue: 0.153),
        sealDeepColor: Color(red: 0.549, green: 0.122, blue: 0.098),
        border: Color(red: 0.690, green: 0.537, blue: 0.310),
        subtleBorder: Color(red: 0.745, green: 0.694, blue: 0.608),
        cardShadow: Color(red: 0.25, green: 0.19, blue: 0.12).opacity(0.14),
        parchmentLight: Color(red: 0.992, green: 0.976, blue: 0.937),
        parchmentMid: Color(red: 0.969, green: 0.941, blue: 0.878),
        parchmentAged: Color(red: 0.914, green: 0.863, blue: 0.765),
        parchmentInk: Color(red: 0.133, green: 0.106, blue: 0.082),
        parchmentSepia: Color(red: 0.365, green: 0.298, blue: 0.227),
        mapFogRGBA: (0.878, 0.847, 0.788, 0.82),
        mapTrailRGBA: (0.647, 0.431, 0.118, 0.95),
        mapHeatTintRGBA: (0.780, 0.480, 0.140, 1.0),
        mapAccentRGBA: (0.635, 0.443, 0.145, 1.0)
    )

    // 2. 翡翠古韻 (Imperial Jade)
    static let imperialJadeDark = ThemePalette(
        preset: .imperialJade, isDark: true,
        backgroundTop: Color(red: 0.039, green: 0.094, blue: 0.090),
        backgroundMid: Color(red: 0.047, green: 0.114, blue: 0.106),
        backgroundBottom: Color(red: 0.067, green: 0.145, blue: 0.133),
        surface: Color(red: 0.075, green: 0.161, blue: 0.149),
        elevatedSurface: Color(red: 0.110, green: 0.212, blue: 0.196),
        mistVeil: Color(red: 0.204, green: 0.341, blue: 0.314),
        glassTint: Color(red: 0.043, green: 0.106, blue: 0.098),
        glassTintOpacity: 0.74,
        primaryText: Color(red: 0.933, green: 0.965, blue: 0.949),
        secondaryText: Color(red: 0.749, green: 0.847, blue: 0.816),
        mutedText: Color(red: 0.525, green: 0.651, blue: 0.616),
        accent: Color(red: 0.314, green: 0.816, blue: 0.678),
        accentBright: Color(red: 0.490, green: 0.910, blue: 0.792),
        accentDeep: Color(red: 0.188, green: 0.596, blue: 0.486),
        accentForeground: Color(red: 0.039, green: 0.106, blue: 0.090),
        secondaryAccent: Color(red: 0.867, green: 0.733, blue: 0.463),
        sealColor: Color(red: 0.808, green: 0.275, blue: 0.227),
        sealDeepColor: Color(red: 0.584, green: 0.157, blue: 0.125),
        border: Color(red: 0.345, green: 0.769, blue: 0.647),
        subtleBorder: Color(red: 0.26, green: 0.45, blue: 0.41),
        cardShadow: Color.black.opacity(0.42),
        parchmentLight: Color(red: 0.961, green: 0.973, blue: 0.945),
        parchmentMid: Color(red: 0.933, green: 0.949, blue: 0.906),
        parchmentAged: Color(red: 0.867, green: 0.894, blue: 0.835),
        parchmentInk: Color(red: 0.098, green: 0.149, blue: 0.129),
        parchmentSepia: Color(red: 0.275, green: 0.369, blue: 0.333),
        mapFogRGBA: (0.039, 0.102, 0.094, 0.82),
        mapTrailRGBA: (0.431, 0.890, 0.753, 0.94),
        mapHeatTintRGBA: (0.867, 0.733, 0.431, 1.0),
        mapAccentRGBA: (0.314, 0.816, 0.678, 1.0)
    )

    static let imperialJadeLight = ThemePalette(
        preset: .imperialJade, isDark: false,
        backgroundTop: Color(red: 0.945, green: 0.969, blue: 0.957),
        backgroundMid: Color(red: 0.914, green: 0.949, blue: 0.933),
        backgroundBottom: Color(red: 0.878, green: 0.925, blue: 0.906),
        surface: Color(red: 0.992, green: 1.0, blue: 0.996),
        elevatedSurface: Color(red: 0.894, green: 0.937, blue: 0.918),
        mistVeil: Color(red: 0.686, green: 0.776, blue: 0.745),
        glassTint: Color(red: 0.980, green: 0.996, blue: 0.988),
        glassTintOpacity: 0.88,
        primaryText: Color(red: 0.071, green: 0.145, blue: 0.125),
        secondaryText: Color(red: 0.220, green: 0.333, blue: 0.302),
        mutedText: Color(red: 0.349, green: 0.459, blue: 0.427),
        accent: Color(red: 0.075, green: 0.443, blue: 0.353),
        accentBright: Color(red: 0.118, green: 0.557, blue: 0.447),
        accentDeep: Color(red: 0.047, green: 0.337, blue: 0.267),
        accentForeground: Color.white,
        secondaryAccent: Color(red: 0.635, green: 0.455, blue: 0.145),
        sealColor: Color(red: 0.725, green: 0.204, blue: 0.165),
        sealDeepColor: Color(red: 0.545, green: 0.133, blue: 0.106),
        border: Color(red: 0.235, green: 0.553, blue: 0.467),
        subtleBorder: Color(red: 0.647, green: 0.757, blue: 0.722),
        cardShadow: Color(red: 0.06, green: 0.20, blue: 0.16).opacity(0.13),
        parchmentLight: Color(red: 0.976, green: 0.984, blue: 0.961),
        parchmentMid: Color(red: 0.945, green: 0.961, blue: 0.922),
        parchmentAged: Color(red: 0.882, green: 0.910, blue: 0.855),
        parchmentInk: Color(red: 0.090, green: 0.145, blue: 0.125),
        parchmentSepia: Color(red: 0.263, green: 0.365, blue: 0.329),
        mapFogRGBA: (0.827, 0.890, 0.863, 0.82),
        mapTrailRGBA: (0.075, 0.443, 0.353, 0.95),
        mapHeatTintRGBA: (0.690, 0.490, 0.150, 1.0),
        mapAccentRGBA: (0.075, 0.443, 0.353, 1.0)
    )

    // 3. 大航海海圖 (Maritime Cartography)
    static let maritimeDark = ThemePalette(
        preset: .maritimeCartography, isDark: true,
        backgroundTop: Color(red: 0.031, green: 0.082, blue: 0.141),
        backgroundMid: Color(red: 0.043, green: 0.102, blue: 0.176),
        backgroundBottom: Color(red: 0.063, green: 0.133, blue: 0.224),
        surface: Color(red: 0.071, green: 0.149, blue: 0.243),
        elevatedSurface: Color(red: 0.106, green: 0.200, blue: 0.314),
        mistVeil: Color(red: 0.212, green: 0.329, blue: 0.459),
        glassTint: Color(red: 0.035, green: 0.094, blue: 0.165),
        glassTintOpacity: 0.74,
        primaryText: Color(red: 0.941, green: 0.961, blue: 0.980),
        secondaryText: Color(red: 0.753, green: 0.824, blue: 0.898),
        mutedText: Color(red: 0.529, green: 0.624, blue: 0.729),
        accent: Color(red: 0.271, green: 0.745, blue: 0.820),
        accentBright: Color(red: 0.467, green: 0.859, blue: 0.918),
        accentDeep: Color(red: 0.157, green: 0.545, blue: 0.635),
        accentForeground: Color(red: 0.035, green: 0.094, blue: 0.153),
        secondaryAccent: Color(red: 0.902, green: 0.722, blue: 0.361),
        sealColor: Color(red: 0.824, green: 0.290, blue: 0.247),
        sealDeepColor: Color(red: 0.608, green: 0.169, blue: 0.137),
        border: Color(red: 0.357, green: 0.718, blue: 0.812),
        subtleBorder: Color(red: 0.28, green: 0.42, blue: 0.56),
        cardShadow: Color.black.opacity(0.45),
        parchmentLight: Color(red: 0.969, green: 0.957, blue: 0.922),
        parchmentMid: Color(red: 0.945, green: 0.922, blue: 0.863),
        parchmentAged: Color(red: 0.878, green: 0.839, blue: 0.753),
        parchmentInk: Color(red: 0.082, green: 0.133, blue: 0.200),
        parchmentSepia: Color(red: 0.275, green: 0.349, blue: 0.431),
        mapFogRGBA: (0.031, 0.086, 0.153, 0.83),
        mapTrailRGBA: (0.420, 0.855, 0.925, 0.94),
        mapHeatTintRGBA: (0.910, 0.730, 0.350, 1.0),
        mapAccentRGBA: (0.271, 0.745, 0.820, 1.0)
    )

    static let maritimeLight = ThemePalette(
        preset: .maritimeCartography, isDark: false,
        backgroundTop: Color(red: 0.945, green: 0.965, blue: 0.984),
        backgroundMid: Color(red: 0.914, green: 0.945, blue: 0.973),
        backgroundBottom: Color(red: 0.878, green: 0.918, blue: 0.957),
        surface: Color(red: 0.996, green: 0.998, blue: 1.0),
        elevatedSurface: Color(red: 0.898, green: 0.933, blue: 0.965),
        mistVeil: Color(red: 0.678, green: 0.753, blue: 0.827),
        glassTint: Color(red: 0.984, green: 0.992, blue: 1.0),
        glassTintOpacity: 0.88,
        primaryText: Color(red: 0.063, green: 0.125, blue: 0.196),
        secondaryText: Color(red: 0.220, green: 0.314, blue: 0.412),
        mutedText: Color(red: 0.349, green: 0.443, blue: 0.541),
        accent: Color(red: 0.106, green: 0.369, blue: 0.580),
        accentBright: Color(red: 0.157, green: 0.471, blue: 0.698),
        accentDeep: Color(red: 0.075, green: 0.275, blue: 0.447),
        accentForeground: Color.white,
        secondaryAccent: Color(red: 0.667, green: 0.451, blue: 0.118),
        sealColor: Color(red: 0.733, green: 0.208, blue: 0.176),
        sealDeepColor: Color(red: 0.549, green: 0.133, blue: 0.110),
        border: Color(red: 0.278, green: 0.510, blue: 0.698),
        subtleBorder: Color(red: 0.663, green: 0.745, blue: 0.824),
        cardShadow: Color(red: 0.06, green: 0.15, blue: 0.28).opacity(0.13),
        parchmentLight: Color(red: 0.980, green: 0.969, blue: 0.937),
        parchmentMid: Color(red: 0.953, green: 0.933, blue: 0.882),
        parchmentAged: Color(red: 0.894, green: 0.859, blue: 0.784),
        parchmentInk: Color(red: 0.075, green: 0.125, blue: 0.188),
        parchmentSepia: Color(red: 0.267, green: 0.341, blue: 0.420),
        mapFogRGBA: (0.824, 0.875, 0.925, 0.82),
        mapTrailRGBA: (0.106, 0.369, 0.580, 0.95),
        mapHeatTintRGBA: (0.760, 0.520, 0.140, 1.0),
        mapAccentRGBA: (0.106, 0.369, 0.580, 1.0)
    )

    // 4. 古都朱漆 (Kyoto Vermilion)
    static let kyotoDark = ThemePalette(
        preset: .kyotoVermilion, isDark: true,
        backgroundTop: Color(red: 0.094, green: 0.067, blue: 0.075),
        backgroundMid: Color(red: 0.118, green: 0.082, blue: 0.090),
        backgroundBottom: Color(red: 0.153, green: 0.102, blue: 0.114),
        surface: Color(red: 0.165, green: 0.114, blue: 0.125),
        elevatedSurface: Color(red: 0.220, green: 0.153, blue: 0.165),
        mistVeil: Color(red: 0.349, green: 0.259, blue: 0.275),
        glassTint: Color(red: 0.114, green: 0.078, blue: 0.086),
        glassTintOpacity: 0.75,
        primaryText: Color(red: 0.976, green: 0.945, blue: 0.914),
        secondaryText: Color(red: 0.847, green: 0.788, blue: 0.757),
        mutedText: Color(red: 0.651, green: 0.569, blue: 0.545),
        accent: Color(red: 0.894, green: 0.353, blue: 0.278),
        accentBright: Color(red: 0.961, green: 0.494, blue: 0.412),
        accentDeep: Color(red: 0.714, green: 0.212, blue: 0.161),
        accentForeground: Color(red: 0.996, green: 0.976, blue: 0.957),
        secondaryAccent: Color(red: 0.902, green: 0.753, blue: 0.443),
        sealColor: Color(red: 0.878, green: 0.286, blue: 0.231),
        sealDeepColor: Color(red: 0.647, green: 0.161, blue: 0.129),
        border: Color(red: 0.894, green: 0.459, blue: 0.357),
        subtleBorder: Color(red: 0.47, green: 0.35, blue: 0.34),
        cardShadow: Color.black.opacity(0.46),
        parchmentLight: Color(red: 0.984, green: 0.961, blue: 0.925),
        parchmentMid: Color(red: 0.961, green: 0.925, blue: 0.871),
        parchmentAged: Color(red: 0.902, green: 0.847, blue: 0.769),
        parchmentInk: Color(red: 0.145, green: 0.094, blue: 0.090),
        parchmentSepia: Color(red: 0.388, green: 0.290, blue: 0.267),
        mapFogRGBA: (0.106, 0.071, 0.078, 0.82),
        mapTrailRGBA: (0.957, 0.486, 0.396, 0.94),
        mapHeatTintRGBA: (0.918, 0.745, 0.396, 1.0),
        mapAccentRGBA: (0.894, 0.353, 0.278, 1.0)
    )

    static let kyotoLight = ThemePalette(
        preset: .kyotoVermilion, isDark: false,
        backgroundTop: Color(red: 0.984, green: 0.965, blue: 0.945),
        backgroundMid: Color(red: 0.969, green: 0.941, blue: 0.914),
        backgroundBottom: Color(red: 0.941, green: 0.906, blue: 0.871),
        surface: Color(red: 1.0, green: 0.992, blue: 0.984),
        elevatedSurface: Color(red: 0.953, green: 0.918, blue: 0.886),
        mistVeil: Color(red: 0.796, green: 0.733, blue: 0.690),
        glassTint: Color(red: 0.996, green: 0.984, blue: 0.973),
        glassTintOpacity: 0.88,
        primaryText: Color(red: 0.145, green: 0.090, blue: 0.086),
        secondaryText: Color(red: 0.349, green: 0.259, blue: 0.243),
        mutedText: Color(red: 0.478, green: 0.384, blue: 0.369),
        accent: Color(red: 0.722, green: 0.200, blue: 0.157),
        accentBright: Color(red: 0.824, green: 0.267, blue: 0.212),
        accentDeep: Color(red: 0.569, green: 0.137, blue: 0.106),
        accentForeground: Color.white,
        secondaryAccent: Color(red: 0.165, green: 0.490, blue: 0.357),
        sealColor: Color(red: 0.722, green: 0.200, blue: 0.157),
        sealDeepColor: Color(red: 0.549, green: 0.129, blue: 0.098),
        border: Color(red: 0.761, green: 0.388, blue: 0.322),
        subtleBorder: Color(red: 0.784, green: 0.710, blue: 0.671),
        cardShadow: Color(red: 0.28, green: 0.12, blue: 0.10).opacity(0.13),
        parchmentLight: Color(red: 0.992, green: 0.973, blue: 0.941),
        parchmentMid: Color(red: 0.969, green: 0.937, blue: 0.886),
        parchmentAged: Color(red: 0.914, green: 0.863, blue: 0.788),
        parchmentInk: Color(red: 0.145, green: 0.094, blue: 0.090),
        parchmentSepia: Color(red: 0.384, green: 0.286, blue: 0.263),
        mapFogRGBA: (0.914, 0.863, 0.831, 0.82),
        mapTrailRGBA: (0.722, 0.200, 0.157, 0.95),
        mapHeatTintRGBA: (0.765, 0.506, 0.165, 1.0),
        mapAccentRGBA: (0.722, 0.200, 0.157, 1.0)
    )

    // 5. 羅馬大理石 (Classical Marble)
    static let marbleDark = ThemePalette(
        preset: .classicalMarble, isDark: true,
        backgroundTop: Color(red: 0.082, green: 0.082, blue: 0.094),
        backgroundMid: Color(red: 0.102, green: 0.102, blue: 0.118),
        backgroundBottom: Color(red: 0.133, green: 0.129, blue: 0.145),
        surface: Color(red: 0.145, green: 0.145, blue: 0.161),
        elevatedSurface: Color(red: 0.196, green: 0.192, blue: 0.212),
        mistVeil: Color(red: 0.322, green: 0.314, blue: 0.337),
        glassTint: Color(red: 0.098, green: 0.098, blue: 0.114),
        glassTintOpacity: 0.76,
        primaryText: Color(red: 0.961, green: 0.953, blue: 0.933),
        secondaryText: Color(red: 0.816, green: 0.804, blue: 0.784),
        mutedText: Color(red: 0.608, green: 0.596, blue: 0.576),
        accent: Color(red: 0.875, green: 0.549, blue: 0.353),
        accentBright: Color(red: 0.945, green: 0.678, blue: 0.490),
        accentDeep: Color(red: 0.686, green: 0.388, blue: 0.220),
        accentForeground: Color(red: 0.114, green: 0.086, blue: 0.067),
        secondaryAccent: Color(red: 0.467, green: 0.749, blue: 0.529),
        sealColor: Color(red: 0.788, green: 0.294, blue: 0.220),
        sealDeepColor: Color(red: 0.576, green: 0.180, blue: 0.125),
        border: Color(red: 0.827, green: 0.616, blue: 0.451),
        subtleBorder: Color(red: 0.42, green: 0.41, blue: 0.44),
        cardShadow: Color.black.opacity(0.45),
        parchmentLight: Color(red: 0.973, green: 0.965, blue: 0.945),
        parchmentMid: Color(red: 0.945, green: 0.933, blue: 0.902),
        parchmentAged: Color(red: 0.886, green: 0.863, blue: 0.816),
        parchmentInk: Color(red: 0.133, green: 0.125, blue: 0.118),
        parchmentSepia: Color(red: 0.369, green: 0.345, blue: 0.314),
        mapFogRGBA: (0.094, 0.094, 0.106, 0.82),
        mapTrailRGBA: (0.937, 0.655, 0.463, 0.94),
        mapHeatTintRGBA: (0.898, 0.761, 0.471, 1.0),
        mapAccentRGBA: (0.875, 0.549, 0.353, 1.0)
    )

    static let marbleLight = ThemePalette(
        preset: .classicalMarble, isDark: false,
        backgroundTop: Color(red: 0.965, green: 0.957, blue: 0.941),
        backgroundMid: Color(red: 0.941, green: 0.933, blue: 0.910),
        backgroundBottom: Color(red: 0.910, green: 0.898, blue: 0.871),
        surface: Color(red: 0.996, green: 0.996, blue: 0.992),
        elevatedSurface: Color(red: 0.925, green: 0.914, blue: 0.890),
        mistVeil: Color(red: 0.745, green: 0.725, blue: 0.690),
        glassTint: Color(red: 0.992, green: 0.988, blue: 0.980),
        glassTintOpacity: 0.88,
        primaryText: Color(red: 0.114, green: 0.110, blue: 0.106),
        secondaryText: Color(red: 0.310, green: 0.298, blue: 0.282),
        mutedText: Color(red: 0.443, green: 0.427, blue: 0.408),
        accent: Color(red: 0.659, green: 0.310, blue: 0.145),
        accentBright: Color(red: 0.769, green: 0.396, blue: 0.212),
        accentDeep: Color(red: 0.510, green: 0.224, blue: 0.094),
        accentForeground: Color.white,
        secondaryAccent: Color(red: 0.216, green: 0.475, blue: 0.290),
        sealColor: Color(red: 0.710, green: 0.227, blue: 0.165),
        sealDeepColor: Color(red: 0.533, green: 0.149, blue: 0.106),
        border: Color(red: 0.710, green: 0.514, blue: 0.380),
        subtleBorder: Color(red: 0.741, green: 0.722, blue: 0.686),
        cardShadow: Color(red: 0.18, green: 0.16, blue: 0.14).opacity(0.13),
        parchmentLight: Color(red: 0.984, green: 0.976, blue: 0.957),
        parchmentMid: Color(red: 0.957, green: 0.945, blue: 0.914),
        parchmentAged: Color(red: 0.898, green: 0.878, blue: 0.831),
        parchmentInk: Color(red: 0.125, green: 0.118, blue: 0.110),
        parchmentSepia: Color(red: 0.357, green: 0.337, blue: 0.306),
        mapFogRGBA: (0.878, 0.867, 0.839, 0.82),
        mapTrailRGBA: (0.659, 0.310, 0.145, 0.95),
        mapHeatTintRGBA: (0.741, 0.518, 0.184, 1.0),
        mapAccentRGBA: (0.659, 0.310, 0.145, 1.0)
    )

    // 6. 極夜銀霧 (Nordic Mist)
    static let nordicDark = ThemePalette(
        preset: .nordicMist, isDark: true,
        backgroundTop: Color(red: 0.047, green: 0.067, blue: 0.098),
        backgroundMid: Color(red: 0.059, green: 0.082, blue: 0.122),
        backgroundBottom: Color(red: 0.082, green: 0.114, blue: 0.165),
        surface: Color(red: 0.090, green: 0.125, blue: 0.176),
        elevatedSurface: Color(red: 0.129, green: 0.176, blue: 0.239),
        mistVeil: Color(red: 0.243, green: 0.314, blue: 0.404),
        glassTint: Color(red: 0.055, green: 0.078, blue: 0.118),
        glassTintOpacity: 0.74,
        primaryText: Color(red: 0.945, green: 0.965, blue: 0.988),
        secondaryText: Color(red: 0.769, green: 0.827, blue: 0.894),
        mutedText: Color(red: 0.553, green: 0.627, blue: 0.718),
        accent: Color(red: 0.494, green: 0.788, blue: 0.965),
        accentBright: Color(red: 0.690, green: 0.882, blue: 0.992),
        accentDeep: Color(red: 0.294, green: 0.592, blue: 0.808),
        accentForeground: Color(red: 0.047, green: 0.078, blue: 0.122),
        secondaryAccent: Color(red: 0.396, green: 0.824, blue: 0.710),
        sealColor: Color(red: 0.855, green: 0.341, blue: 0.388),
        sealDeepColor: Color(red: 0.635, green: 0.200, blue: 0.247),
        border: Color(red: 0.545, green: 0.761, blue: 0.914),
        subtleBorder: Color(red: 0.32, green: 0.42, blue: 0.53),
        cardShadow: Color.black.opacity(0.44),
        parchmentLight: Color(red: 0.969, green: 0.976, blue: 0.988),
        parchmentMid: Color(red: 0.933, green: 0.949, blue: 0.969),
        parchmentAged: Color(red: 0.867, green: 0.894, blue: 0.925),
        parchmentInk: Color(red: 0.078, green: 0.114, blue: 0.165),
        parchmentSepia: Color(red: 0.278, green: 0.349, blue: 0.431),
        mapFogRGBA: (0.055, 0.078, 0.118, 0.82),
        mapTrailRGBA: (0.580, 0.835, 0.980, 0.94),
        mapHeatTintRGBA: (0.435, 0.835, 0.725, 1.0),
        mapAccentRGBA: (0.494, 0.788, 0.965, 1.0)
    )

    static let nordicLight = ThemePalette(
        preset: .nordicMist, isDark: false,
        backgroundTop: Color(red: 0.953, green: 0.969, blue: 0.988),
        backgroundMid: Color(red: 0.925, green: 0.949, blue: 0.976),
        backgroundBottom: Color(red: 0.894, green: 0.925, blue: 0.961),
        surface: Color(red: 0.996, green: 0.998, blue: 1.0),
        elevatedSurface: Color(red: 0.906, green: 0.933, blue: 0.965),
        mistVeil: Color(red: 0.690, green: 0.753, blue: 0.824),
        glassTint: Color(red: 0.988, green: 0.994, blue: 1.0),
        glassTintOpacity: 0.88,
        primaryText: Color(red: 0.059, green: 0.090, blue: 0.165),
        secondaryText: Color(red: 0.216, green: 0.282, blue: 0.376),
        mutedText: Color(red: 0.341, green: 0.416, blue: 0.514),
        accent: Color(red: 0.125, green: 0.388, blue: 0.608),
        accentBright: Color(red: 0.188, green: 0.494, blue: 0.725),
        accentDeep: Color(red: 0.086, green: 0.286, blue: 0.467),
        accentForeground: Color.white,
        secondaryAccent: Color(red: 0.122, green: 0.506, blue: 0.431),
        sealColor: Color(red: 0.722, green: 0.200, blue: 0.251),
        sealDeepColor: Color(red: 0.545, green: 0.129, blue: 0.173),
        border: Color(red: 0.329, green: 0.541, blue: 0.729),
        subtleBorder: Color(red: 0.678, green: 0.745, blue: 0.824),
        cardShadow: Color(red: 0.06, green: 0.12, blue: 0.22).opacity(0.12),
        parchmentLight: Color(red: 0.984, green: 0.988, blue: 0.996),
        parchmentMid: Color(red: 0.953, green: 0.965, blue: 0.980),
        parchmentAged: Color(red: 0.894, green: 0.914, blue: 0.941),
        parchmentInk: Color(red: 0.071, green: 0.106, blue: 0.161),
        parchmentSepia: Color(red: 0.275, green: 0.345, blue: 0.427),
        mapFogRGBA: (0.835, 0.878, 0.929, 0.82),
        mapTrailRGBA: (0.125, 0.388, 0.608, 0.95),
        mapHeatTintRGBA: (0.145, 0.545, 0.467, 1.0),
        mapAccentRGBA: (0.125, 0.388, 0.608, 1.0)
    )
}

// MARK: - SwiftUI Environment Key

private struct MistPaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette = .archivalGoldDark
}

public extension EnvironmentValues {
    var mistPalette: ThemePalette {
        get { self[MistPaletteKey.self] }
        set { self[MistPaletteKey.self] = newValue }
    }
}

// MARK: - MistTheme Static Utilities & Compatibility Constants

public enum MistTheme {

    // Core archival defaults (for standalone previews / parchment certificates)
    public static let nightMist = Color(red: 0.055, green: 0.082, blue: 0.137)
    public static let deepSlate = Color(red: 0.086, green: 0.125, blue: 0.200)
    public static let elevatedSurface = Color(red: 0.122, green: 0.169, blue: 0.255)
    public static let mistVeil = Color(red: 0.220, green: 0.282, blue: 0.380)

    public static let parchment = Color(red: 0.961, green: 0.929, blue: 0.859)
    public static let agedParchment = Color(red: 0.906, green: 0.851, blue: 0.745)
    public static let inkBlack = Color(red: 0.157, green: 0.129, blue: 0.102)
    public static let sepiaInk = Color(red: 0.396, green: 0.325, blue: 0.251)

    public static let antiqueGold = Color(red: 0.847, green: 0.698, blue: 0.427)
    public static let radiantGold = Color(red: 0.965, green: 0.847, blue: 0.569)
    public static let burnishedBronze = Color(red: 0.624, green: 0.451, blue: 0.259)

    public static let cinnabar = Color(red: 0.749, green: 0.212, blue: 0.180)
    public static let deepCinnabar = Color(red: 0.545, green: 0.125, blue: 0.106)

    public static let jadeEmerald = Color(red: 0.255, green: 0.725, blue: 0.588)
    public static let moonlitText = Color(red: 0.769, green: 0.808, blue: 0.867)
    public static let mutedText = Color(red: 0.525, green: 0.584, blue: 0.675)

    // Gradients
    public static var backgroundGradient: LinearGradient { ThemePalette.archivalGoldDark.backgroundGradient }
    public static var goldShimmerGradient: LinearGradient { ThemePalette.archivalGoldDark.accentShimmerGradient }
    public static var goldButtonGradient: LinearGradient { ThemePalette.archivalGoldDark.accentButtonGradient }
    public static var parchmentGradient: LinearGradient { ThemePalette.archivalGoldDark.parchmentGradient }
    public static var cinnabarGradient: LinearGradient { ThemePalette.archivalGoldDark.sealGradient }

    // Typography
    public static func serifTitle(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    public static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func metric(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }

    public static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    // Era Color Resolution
    public static func color(forHex hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return antiqueGold
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    // Haptics
    @MainActor
    public enum Haptics {
        public static func lightTap() {
            #if canImport(UIKit)
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            #endif
        }

        public static func mediumImpact() {
            #if canImport(UIKit)
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            #endif
        }

        public static func sealStamp() {
            #if canImport(UIKit)
            let generator = UIImpactFeedbackGenerator(style: .heavy)
            generator.impactOccurred(intensity: 0.95)
            #endif
        }

        public static func celebration() {
            #if canImport(UIKit)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            #endif
        }
    }
}

// MARK: - Adaptive Theme-Aware Glass Surface Modifier

public struct CartographyGlassModifier: ViewModifier {
    @Environment(\.mistPalette) private var palette
    var cornerRadius: CGFloat = 20
    var borderOpacity: Double = 0.34
    var shadowRadius: CGFloat = 18

    public func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(palette.glassTint.opacity(palette.glassTintOpacity))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                palette.border.opacity(palette.isDark ? borderOpacity : max(0.38, borderOpacity)),
                                palette.border.opacity(palette.isDark ? borderOpacity * 0.45 : 0.22),
                                palette.subtleBorder.opacity(palette.isDark ? 0.14 : 0.30)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: palette.isDark ? 1 : 1.15
                    )
            )
            .shadow(color: palette.cardShadow, radius: shadowRadius, x: 0, y: palette.isDark ? 8 : 5)
    }
}

public extension View {
    func cartographyGlass(
        cornerRadius: CGFloat = 20,
        borderOpacity: Double = 0.34,
        shadowRadius: CGFloat = 18
    ) -> some View {
        modifier(
            CartographyGlassModifier(
                cornerRadius: cornerRadius,
                borderOpacity: borderOpacity,
                shadowRadius: shadowRadius
            )
        )
    }
}

/// 獎狀與典藏卡四角古典捲草花紋飾線
public struct CornerFiligreeOverlay: View {
    var color: Color = MistTheme.burnishedBronze
    var inset: CGFloat = 10
    var armLength: CGFloat = 18

    public init(color: Color = MistTheme.burnishedBronze, inset: CGFloat = 10, armLength: CGFloat = 18) {
        self.color = color
        self.inset = inset
        self.armLength = armLength
    }

    public var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            Path { path in
                path.move(to: CGPoint(x: inset, y: inset + armLength))
                path.addLine(to: CGPoint(x: inset, y: inset))
                path.addLine(to: CGPoint(x: inset + armLength, y: inset))

                path.move(to: CGPoint(x: w - inset - armLength, y: inset))
                path.addLine(to: CGPoint(x: w - inset, y: inset))
                path.addLine(to: CGPoint(x: w - inset, y: inset + armLength))

                path.move(to: CGPoint(x: inset, y: h - inset - armLength))
                path.addLine(to: CGPoint(x: inset, y: h - inset))
                path.addLine(to: CGPoint(x: inset + armLength, y: h - inset))

                path.move(to: CGPoint(x: w - inset - armLength, y: h - inset))
                path.addLine(to: CGPoint(x: w - inset, y: h - inset))
                path.addLine(to: CGPoint(x: w - inset, y: h - inset - armLength))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .square))
        }
        .allowsHitTesting(false)
    }
}
