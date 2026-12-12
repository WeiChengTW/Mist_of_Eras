import Foundation

/// Historical figure whose footsteps connect multiple verified landmarks in the catalog.
public struct HistoricalFigure: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let lifespan: String
    public let title: String
    public let biography: String
    public let relatedLandmarkIDs: [String]
    public let era: HistoricalEra

    public init(
        id: String,
        name: String,
        lifespan: String,
        title: String,
        biography: String,
        relatedLandmarkIDs: [String],
        era: HistoricalEra
    ) {
        self.id = id
        self.name = name
        self.lifespan = lifespan
        self.title = title
        self.biography = biography
        self.relatedLandmarkIDs = relatedLandmarkIDs
        self.era = era
    }

    public func progress(in explorerProgress: ExplorerProgress) -> HistoricalFigureProgress {
        let unlocked = relatedLandmarkIDs.filter { explorerProgress.unlockedLandmarks[$0] != nil }
        let remaining = relatedLandmarkIDs.filter { explorerProgress.unlockedLandmarks[$0] == nil }
        let total = relatedLandmarkIDs.count
        let fraction = total > 0 ? Double(unlocked.count) / Double(total) : 0.0
        return HistoricalFigureProgress(
            figure: self,
            unlockedCount: unlocked.count,
            totalCount: total,
            completionFraction: fraction,
            isCompleted: total > 0 && remaining.isEmpty,
            unlockedLandmarkIDs: unlocked,
            remainingLandmarkIDs: remaining
        )
    }

    public func localizedName(for lang: AppLanguage) -> String { L10n.tr(name, lang: lang) }
    public func localizedLifespan(for lang: AppLanguage) -> String { L10n.tr(lifespan, lang: lang) }
    public func localizedTitle(for lang: AppLanguage) -> String { L10n.tr(title, lang: lang) }
    public func localizedBiography(for lang: AppLanguage) -> String { L10n.tr(biography, lang: lang) }
}

/// Completion tracking for a single `HistoricalFigure`'s footprint trail.
public struct HistoricalFigureProgress: Sendable, Hashable, Identifiable {
    public var id: String { figure.id }
    public let figure: HistoricalFigure
    public let unlockedCount: Int
    public let totalCount: Int
    public let completionFraction: Double
    public let isCompleted: Bool
    public let unlockedLandmarkIDs: [String]
    public let remainingLandmarkIDs: [String]

    public init(
        figure: HistoricalFigure,
        unlockedCount: Int,
        totalCount: Int,
        completionFraction: Double,
        isCompleted: Bool,
        unlockedLandmarkIDs: [String],
        remainingLandmarkIDs: [String]
    ) {
        self.figure = figure
        self.unlockedCount = unlockedCount
        self.totalCount = totalCount
        self.completionFraction = completionFraction
        self.isCompleted = isCompleted
        self.unlockedLandmarkIDs = unlockedLandmarkIDs
        self.remainingLandmarkIDs = remainingLandmarkIDs
    }
}

/// Curated catalog of historical figures shaping Taiwan's heritage landscape.
public enum HistoricalFigureCatalog {
    public static let all: [HistoricalFigure] = [
        HistoricalFigure(
            id: "figure-zheng-chenggong",
            name: "鄭成功",
            lifespan: "1624–1662",
            title: "延平郡王・東都開臺先驅",
            biography: "1661 年率船隊渡海自鹿耳門登陸臺江，圍困熱蘭遮城並接收普羅民遮城設承天府，奠定明鄭漢人墾殖與府城文化基礎。",
            relatedLandmarkIDs: [
                "anping-fort",
                "chihkan-tower",
                "boch-20100817000001", // 延平郡王祠（含鄭成功文物館）
                "boch-19851119000001"  // 臺南鄭氏家廟
            ],
            era: .mingQing
        ),
        HistoricalFigure(
            id: "figure-shen-baozhen",
            name: "沈葆楨",
            lifespan: "1820–1879",
            title: "欽差辦理臺灣等處海防大臣",
            biography: "1874 年牡丹社事件後來臺籌畫海防與開山撫番，倡建億載金城、恆春縣城，並開採八斗子官煤、促成臺北設府。",
            relatedLandmarkIDs: [
                "eternal-golden-castle", // 二鯤鯓砲臺（億載金城）
                "hengchun-old-town",     // 恆春古城
                "boch-20151102000001"    // 八斗子清代官煤(主井、風坑)
            ],
            era: .mingQing
        ),
        HistoricalFigure(
            id: "figure-liu-mingchuan",
            name: "劉銘傳",
            lifespan: "1836–1896",
            title: "首任福建臺灣巡撫・現代化推手",
            biography: "清法戰爭期間領軍抗法護衛基隆與滬尾，戰後推動臺灣建省、興築鐵路與獅球嶺（劉銘傳）隧道、設立機器局與電報郵政，啟迪臺灣近代建設。",
            relatedLandmarkIDs: [
                "taipei-north-gate",     // 臺北府城北門（承恩門）
                "erhshawan-battery",     // 二沙灣砲臺（海門天險）
                "boch-20100728000002",   // 劉銘傳隧道
                "boch-19850819000043",   // 滬尾礮臺
                "boch-20090205000001"    // 清代機器局遺構
            ],
            era: .mingQing
        ),
        HistoricalFigure(
            id: "figure-hatta-yoichi",
            name: "八田與一",
            lifespan: "1886–1942",
            title: "嘉南大圳與烏山頭水庫設計者",
            biography: "日本土木水利工程師，1920 年代起花費十年主持興建烏山頭水庫與綿延萬餘公里的嘉南大圳灌排系統與渡槽橋群，使嘉南平原化作豐饒糧倉。",
            relatedLandmarkIDs: [
                "boch-20091221000001", // 八田與一故居群
                "boch-20140521000003", // 嘉南大圳曾文溪渡槽橋
                "boch-20230209000002", // 嘉南大圳龜重溪渡槽橋
                "boch-20230210000001"  // 嘉南大圳急水溪渡槽橋
            ],
            era: .japaneseEra
        )
    ]

    public static func evaluateAll(in progress: ExplorerProgress) -> [HistoricalFigureProgress] {
        all.map { $0.progress(in: progress) }
    }
}
