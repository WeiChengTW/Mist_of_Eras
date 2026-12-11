import Foundation

/// Historical eras used to categorize landmarks, badges, and thematic filters.
public enum HistoricalEra: String, Sendable, Codable, Hashable, CaseIterable, Identifiable {
    case prehistoricAndAncient
    case dutchAndSpanish
    case mingQing
    case japaneseEra
    case modernHeritage
    case worldWonders

    public var id: String { rawValue }

    /// Traditional Chinese display name for UI headers and tags.
    public var displayName: String {
        switch self {
        case .prehistoricAndAncient: return "史前與古文明"
        case .dutchAndSpanish: return "大航海荷西時期"
        case .mingQing: return "明清史蹟"
        case .japaneseEra: return "日治時期"
        case .modernHeritage: return "近現代遺跡"
        case .worldWonders: return "世界古蹟"
        }
    }

    /// Compact era badge title.
    public var shortTitle: String {
        switch self {
        case .prehistoricAndAncient: return "古文明"
        case .dutchAndSpanish: return "大航海"
        case .mingQing: return "明清"
        case .japaneseEra: return "日治"
        case .modernHeritage: return "近現代"
        case .worldWonders: return "世界遺產"
        }
    }

    /// Approximate chronological range label.
    public var timeSpanDescription: String {
        switch self {
        case .prehistoricAndAncient: return "西元前數千年 – 西元五世紀"
        case .dutchAndSpanish: return "1624 – 1662"
        case .mingQing: return "1662 – 1895"
        case .japaneseEra: return "1895 – 1945"
        case .modernHeritage: return "1945 – 當代"
        case .worldWonders: return "跨時代人類文明瑰寶"
        }
    }

    /// Semantic design token name for the UI theme layer.
    public var colorToken: String {
        switch self {
        case .prehistoricAndAncient: return "eraAncientGold"
        case .dutchAndSpanish: return "eraMaritimeTeal"
        case .mingQing: return "eraCinnabarRed"
        case .japaneseEra: return "eraWisteriaPlum"
        case .modernHeritage: return "eraIndigoSlate"
        case .worldWonders: return "eraImperialAmber"
        }
    }

    /// Hex color string matching the classical cartography palette.
    public var accentHex: String {
        switch self {
        case .prehistoricAndAncient: return "#C9973E"
        case .dutchAndSpanish: return "#3A7D82"
        case .mingQing: return "#B23A2E"
        case .japaneseEra: return "#735D82"
        case .modernHeritage: return "#3E5F8A"
        case .worldWonders: return "#C68B2C"
        }
    }

    /// Suggested SF Symbol icon representing the era.
    public var symbolName: String {
        switch self {
        case .prehistoricAndAncient: return "sun.max.trianglebadge.exclamationmark"
        case .dutchAndSpanish: return "sailboat.fill"
        case .mingQing: return "building.columns.fill"
        case .japaneseEra: return "clock.badge.checkmark"
        case .modernHeritage: return "star.circle.fill"
        case .worldWonders: return "globe.europe.africa.fill"
        }
    }
}
