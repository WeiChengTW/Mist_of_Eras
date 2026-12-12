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

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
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

    public func shortTitle(for lang: AppLanguage) -> String {
        L10n.tr(shortTitle, lang: lang)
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

    public func timeSpanDescription(for lang: AppLanguage) -> String {
        L10n.tr(timeSpanDescription, lang: lang)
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

    /// Chronological sorting index for the Era Time-Scrubber (`1...6`).
    public var chronologicalOrder: Int {
        switch self {
        case .prehistoricAndAncient: return 1
        case .dutchAndSpanish: return 2
        case .mingQing: return 3
        case .japaneseEra: return 4
        case .modernHeritage: return 5
        case .worldWonders: return 6
        }
    }

    /// Concise historical guide text shown when scrubbing eras on the map timeline.
    public var eraGuideSummary: String {
        switch self {
        case .prehistoricAndAncient:
            return "人類文明曙光與古典石造聖域，奠定城市與民主的精神基石。"
        case .dutchAndSpanish:
            return "十七世紀大航海帆影交會臺灣海峽，紅磚稜堡見證東亞海上貿易起點。"
        case .mingQing:
            return "清代築城設府、茶葉商街繁榮興盛，奠定今日古城巷弄與城垣脈絡。"
        case .japaneseEra:
            return "市區改正與和洋折衷官廳街屋並立，勾勒近代都市天際線與磚石工藝。"
        case .modernHeritage:
            return "戰後公共建築群與民主廣場崛起，承載當代公民記憶與文化展演。"
        case .worldWonders:
            return "橫跨歐亞與安地斯山巔的世界遺產瑰寶，見證不同文明的建築極致。"
        }
    }

    public func eraGuideSummary(for lang: AppLanguage) -> String {
        L10n.tr(eraGuideSummary, lang: lang)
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
