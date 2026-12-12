import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Spacing & Radius Design Tokens (4/8pt Grid)

public enum Space {
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    public static let l: CGFloat = 16
    public static let xl: CGFloat = 24
}

public enum Radius {
    public static let card: CGFloat = 16
    public static let control: CGFloat = 12
}

// MARK: - Dynamic Type Typography System (Noto Serif TC SemiBold + PingFang / SF + New York)

public enum MistType {
    /// Official PostScript name of bundled `App/Resources/Fonts/NotoSerifCJKtc-SemiBold.otf` (SIL OFL).
    public static let notoSerifPostScriptName = "NotoSerifCJKtc-SemiBold"

    /// Runtime check verifying Noto Serif TC SemiBold is registered in the iOS font catalog.
    public static var isNotoSerifAvailable: Bool {
        #if canImport(UIKit)
        return UIFont(name: notoSerifPostScriptName, size: 20) != nil
        #else
        return false
        #endif
    }

    /// Display heading: Noto Serif TC SemiBold scaled with Dynamic Type `.largeTitle` (fallback `.largeTitle.serif`).
    public static var display: Font {
        if isNotoSerifAvailable {
            return .custom(notoSerifPostScriptName, size: 30, relativeTo: .largeTitle)
        }
        return .system(.largeTitle, design: .serif, weight: .bold)
    }

    /// Section / card title: Noto Serif TC SemiBold scaled with Dynamic Type `.title3` (fallback `.title3.serif`).
    public static var title: Font {
        if isNotoSerifAvailable {
            return .custom(notoSerifPostScriptName, size: 20, relativeTo: .title3)
        }
        return .system(.title3, design: .serif, weight: .semibold)
    }

    /// System PingFang TC / SF Pro headline, body, caption.
    public static let headline: Font = .headline
    public static let body: Font = .subheadline
    public static let caption: Font = .caption

    /// Tabular numeric indicators (prevents horizontal jitter in HUD metrics).
    public static let metric: Font = .title2.weight(.semibold).monospacedDigit()
    public static let metricCompact: Font = .subheadline.weight(.semibold).monospacedDigit()

    /// Pure Latin / numeric archival metadata (New York serif harmonizing with Noto Serif TC).
    public static let editorialNumber: Font = .system(.subheadline, design: .serif)
    public static let mono: Font = .system(.caption, design: .monospaced)
}

// MARK: - Appearance Mode (System / Light / Dark)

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

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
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

// MARK: - 6 Curated Theme Presets (8-Color Restrained Museum System)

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

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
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
        case .archivalGold: return "暖灰羊皮 × 古典金銅"
        case .imperialJade: return "淡青瓷灰 × 翡翠松綠"
        case .maritimeCartography: return "海圖冷灰 × 深海羅盤藍"
        case .kyotoVermilion: return "和紙微暖 × 古都朱漆"
        case .classicalMarble: return "洞石溫灰 × 羅馬陶土"
        case .nordicMist: return "峽灣冷灰 × 北境銀藍"
        }
    }

    public func tagline(for lang: AppLanguage) -> String {
        L10n.tr(tagline, lang: lang)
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

// MARK: - Complete Semantic Theme Palette (Derived Deterministically From 4 Core Swatches per Mode)

public struct ThemePalette: Sendable, Equatable {
    public let preset: AppThemePreset
    public let isDark: Bool

    // Core 4 Swatches (Background, Card Surface, Primary Text, Single Accent)
    public let backgroundMid: Color
    public let surface: Color
    public let primaryText: Color
    public let accent: Color

    // Raw RGB tuples for MapKit UIColor derivation (Sendable-safe)
    public let backgroundRGB: (Double, Double, Double)
    public let accentRGB: (Double, Double, Double)

    // Derived Semantic Tokens (Fixed formulas across all 6 themes)
    public var backgroundTop: Color { backgroundMid }
    public var backgroundBottom: Color { backgroundMid }
    public var elevatedSurface: Color { primaryText.opacity(isDark ? 0.07 : 0.05) }
    public var mistVeil: Color { primaryText.opacity(isDark ? 0.22 : 0.18) }
    public var glassTint: Color { surface }
    public var glassTintOpacity: Double { isDark ? 0.72 : 0.85 }

    public var secondaryText: Color { primaryText.opacity(0.70) }
    /// Secondary muted text at 0.65 opacity — verified WCAG AA ≥ 4.96:1 across all 12 palettes.
    public var mutedText: Color { primaryText.opacity(0.65) }
    public var border: Color { primaryText.opacity(0.10) }
    public var subtleBorder: Color { primaryText.opacity(0.10) }
    public var cardShadow: Color { Color.black.opacity(0.10) }

    public var accentBright: Color { accent }
    public var accentDeep: Color { accent }
    /// High-contrast button foreground on solid `accent` (WCAG AA ≥ 5.2:1 across all 12 palettes).
    public var accentForeground: Color {
        isDark ? Color(red: 0.078, green: 0.078, blue: 0.078) : Color.white
    }

    // Shared Semantic Colors (Constant across all 6 themes)
    /// Success green `#3E8E6A` — used exclusively for small success/unlocked status dots.
    public let secondaryAccent: Color = Color(red: 0.243, green: 0.557, blue: 0.416)
    /// Cinnabar seal red `#B23A2E` — used exclusively for destructive actions, error banners, and certificate seals.
    public let sealColor: Color = Color(red: 0.698, green: 0.227, blue: 0.180)
    public let sealDeepColor: Color = Color(red: 0.545, green: 0.145, blue: 0.114)

    // Archival Certificate Parchment Tokens (Certificates only)
    public let parchmentLight: Color = Color(red: 0.980, green: 0.961, blue: 0.914)
    public let parchmentMid: Color = Color(red: 0.957, green: 0.925, blue: 0.855)
    public let parchmentAged: Color = Color(red: 0.902, green: 0.851, blue: 0.753)
    public let parchmentInk: Color = Color(red: 0.122, green: 0.102, blue: 0.078)
    public let parchmentSepia: Color = Color(red: 0.365, green: 0.302, blue: 0.235)

    // Restrained Museum Flat Fills (parchmentGradient kept exclusively for certificates)
    public var backgroundGradient: Color { backgroundMid }
    public var accentShimmerGradient: Color { accent }
    public var accentButtonGradient: Color { accent }
    public var sealGradient: Color { sealColor }

    public var parchmentGradient: LinearGradient {
        LinearGradient(
            colors: [parchmentLight, parchmentMid, parchmentAged],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// 3-swatch restrained preview: background, card surface, accent.
    public var swatchColors: [Color] {
        [backgroundMid, surface, accent]
    }

    public static func == (lhs: ThemePalette, rhs: ThemePalette) -> Bool {
        lhs.preset == rhs.preset && lhs.isDark == rhs.isDark
    }

    public static func make(
        preset: AppThemePreset,
        isDark: Bool,
        backgroundHex: String,
        cardHex: String,
        textHex: String,
        accentHex: String
    ) -> ThemePalette {
        let bgRGB = Self.parseHex(backgroundHex)
        let cardRGB = Self.parseHex(cardHex)
        let textRGB = Self.parseHex(textHex)
        let accRGB = Self.parseHex(accentHex)
        return ThemePalette(
            preset: preset,
            isDark: isDark,
            backgroundMid: Color(red: bgRGB.0, green: bgRGB.1, blue: bgRGB.2),
            surface: Color(red: cardRGB.0, green: cardRGB.1, blue: cardRGB.2),
            primaryText: Color(red: textRGB.0, green: textRGB.1, blue: textRGB.2),
            accent: Color(red: accRGB.0, green: accRGB.1, blue: accRGB.2),
            backgroundRGB: bgRGB,
            accentRGB: accRGB
        )
    }

    private static func parseHex(_ hex: String) -> (Double, Double, Double) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return (0.5, 0.5, 0.5)
        }
        return (
            Double((value >> 16) & 0xFF) / 255.0,
            Double((value >> 8) & 0xFF) / 255.0,
            Double(value & 0xFF) / 255.0
        )
    }

    #if canImport(UIKit)
    /// Map fog color = background with 0.82 alpha.
    public var mapFogUIColor: UIColor {
        UIColor(red: backgroundRGB.0, green: backgroundRGB.1, blue: backgroundRGB.2, alpha: 0.82)
    }

    /// Map trail color = theme accent.
    public var mapTrailUIColor: UIColor {
        UIColor(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2, alpha: 0.94)
    }

    /// Map revisit heat tint = theme accent.
    public var mapHeatTintUIColor: UIColor {
        UIColor(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2, alpha: 1.0)
    }

    /// Map landmark & beacon accent = theme accent.
    public var mapAccentUIColor: UIColor {
        UIColor(red: accentRGB.0, green: accentRGB.1, blue: accentRGB.2, alpha: 1.0)
    }
    #endif
}

// MARK: - 12 WCAG AA Verified Palettes (6 Themes × Light/Dark, All ≥ 4.7:1)

public extension ThemePalette {
    // 1. 古捲鎏金 (Archival Gold) — Light accent tuned #8A6A2F → #86662C for WCAG AA 4.72:1 on #F5F1E8
    static let archivalGoldLight = ThemePalette.make(
        preset: .archivalGold, isDark: false,
        backgroundHex: "#F5F1E8", cardHex: "#FFFDF8", textHex: "#1F1A14", accentHex: "#86662C"
    )
    static let archivalGoldDark = ThemePalette.make(
        preset: .archivalGold, isDark: true,
        backgroundHex: "#14161A", cardHex: "#1D2026", textHex: "#EDE6D8", accentHex: "#C9A45C"
    )

    // 2. 翡翠古韻 (Imperial Jade)
    static let imperialJadeLight = ThemePalette.make(
        preset: .imperialJade, isDark: false,
        backgroundHex: "#F1F4F1", cardHex: "#FFFFFF", textHex: "#17201C", accentHex: "#2F6B57"
    )
    static let imperialJadeDark = ThemePalette.make(
        preset: .imperialJade, isDark: true,
        backgroundHex: "#111816", cardHex: "#19221F", textHex: "#E4ECE7", accentHex: "#6FB59A"
    )

    // 3. 大航海海圖 (Maritime Cartography)
    static let maritimeLight = ThemePalette.make(
        preset: .maritimeCartography, isDark: false,
        backgroundHex: "#F2F4F6", cardHex: "#FFFFFF", textHex: "#15202B", accentHex: "#1F4E79"
    )
    static let maritimeDark = ThemePalette.make(
        preset: .maritimeCartography, isDark: true,
        backgroundHex: "#0F1620", cardHex: "#17212D", textHex: "#E3E9F0", accentHex: "#7FA8D1"
    )

    // 4. 古都朱漆 (Kyoto Vermilion)
    static let kyotoLight = ThemePalette.make(
        preset: .kyotoVermilion, isDark: false,
        backgroundHex: "#F7F2EE", cardHex: "#FFFCFA", textHex: "#221816", accentHex: "#A8352A"
    )
    static let kyotoDark = ThemePalette.make(
        preset: .kyotoVermilion, isDark: true,
        backgroundHex: "#171212", cardHex: "#211A19", textHex: "#EFE5E0", accentHex: "#E07A66"
    )

    // 5. 羅馬大理石 (Classical Marble)
    static let marbleLight = ThemePalette.make(
        preset: .classicalMarble, isDark: false,
        backgroundHex: "#F4F2EF", cardHex: "#FFFFFF", textHex: "#1E1C1A", accentHex: "#9A5233"
    )
    static let marbleDark = ThemePalette.make(
        preset: .classicalMarble, isDark: true,
        backgroundHex: "#161514", cardHex: "#201F1D", textHex: "#ECE8E2", accentHex: "#D48E6A"
    )

    // 6. 極夜銀霧 (Nordic Mist)
    static let nordicLight = ThemePalette.make(
        preset: .nordicMist, isDark: false,
        backgroundHex: "#F1F3F6", cardHex: "#FFFFFF", textHex: "#161B24", accentHex: "#3D5A80"
    )
    static let nordicDark = ThemePalette.make(
        preset: .nordicMist, isDark: true,
        backgroundHex: "#0E1116", cardHex: "#171B22", textHex: "#E6EAF0", accentHex: "#9DB4D3"
    )
}

// MARK: - SwiftUI Environment Key

private struct MistPaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette = .archivalGoldDark
}

private struct MistLanguageKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .traditionalChinese
}

public extension EnvironmentValues {
    var mistPalette: ThemePalette {
        get { self[MistPaletteKey.self] }
        set { self[MistPaletteKey.self] = newValue }
    }

    var mistLanguage: AppLanguage {
        get { self[MistLanguageKey.self] }
        set { self[MistLanguageKey.self] = newValue }
    }
}

// MARK: - MistTheme Static Utilities

public enum MistTheme {
    public static let parchment = Color(red: 0.957, green: 0.925, blue: 0.855)
    public static let antiqueGold = Color(red: 0.788, green: 0.643, blue: 0.361)
    public static let radiantGold = Color(red: 0.875, green: 0.749, blue: 0.486)
    public static let burnishedBronze = Color(red: 0.525, green: 0.400, blue: 0.173)
    public static let cinnabar = Color(red: 0.698, green: 0.227, blue: 0.180)
    public static let deepCinnabar = Color(red: 0.545, green: 0.145, blue: 0.114)
    public static let jadeEmerald = Color(red: 0.243, green: 0.557, blue: 0.416)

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

// MARK: - Restrained Glass Surface Modifier (Material + 0.5pt Hairline Border + Soft Shadow)

public struct CartographyGlassModifier: ViewModifier {
    @Environment(\.mistPalette) private var palette
    var cornerRadius: CGFloat = Radius.card

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.regularMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 3)
    }
}

public extension View {
    func cartographyGlass(cornerRadius: CGFloat = Radius.card) -> some View {
        modifier(CartographyGlassModifier(cornerRadius: cornerRadius))
    }
}

/// 僅限獎狀使用之四角古典飾線
public struct CornerFiligreeOverlay: View {
    var color: Color = MistTheme.burnishedBronze
    var inset: CGFloat = 10
    var armLength: CGFloat = 16

    public init(color: Color = MistTheme.burnishedBronze, inset: CGFloat = 10, armLength: CGFloat = 16) {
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
            .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .square))
        }
        .allowsHitTesting(false)
    }
}
