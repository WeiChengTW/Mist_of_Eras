import Foundation

/// Rarity and prestige tier of an exploration medal.
public enum MedalTier: String, Sendable, Codable, Hashable, CaseIterable, Comparable {
    case bronze
    case silver
    case gold
    case legendary

    public var rank: Int {
        switch self {
        case .bronze: return 1
        case .silver: return 2
        case .gold: return 3
        case .legendary: return 4
        }
    }

    public static func < (lhs: MedalTier, rhs: MedalTier) -> Bool {
        lhs.rank < rhs.rank
    }

    public var displayName: String {
        switch self {
        case .bronze: return "青銅"
        case .silver: return "白銀"
        case .gold: return "黃金"
        case .legendary: return "傳奇"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var accentHex: String {
        switch self {
        case .bronze: return "#B87333"
        case .silver: return "#C0C7D0"
        case .gold: return "#E0B341"
        case .legendary: return "#D4523B"
        }
    }

    public var symbolName: String {
        switch self {
        case .bronze: return "medal"
        case .silver: return "medal.fill"
        case .gold: return "crown.fill"
        case .legendary: return "sparkles"
        }
    }
}

/// Thematic grouping for filtering and sorting medals.
public enum MedalCategory: String, Sendable, Codable, Hashable, CaseIterable, Identifiable {
    case exploration
    case landmarks
    case distance
    case revisit

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .exploration: return "迷霧探索"
        case .landmarks: return "遺跡巡禮"
        case .distance: return "行腳里程"
        case .revisit: return "重訪深耕"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var sortRank: Int {
        switch self {
        case .exploration: return 0
        case .landmarks: return 1
        case .distance: return 2
        case .revisit: return 3
        }
    }
}

/// Sorting strategies for displaying medals in the achievements gallery.
public enum MedalSortOption: String, Sendable, Codable, Hashable, CaseIterable, Identifiable {
    case completionDescending
    case unlockedFirst
    case tierDescending
    case category

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .completionDescending: return "完成度高→低"
        case .unlockedFirst: return "已解鎖優先"
        case .tierDescending: return "稀有度優先"
        case .category: return "依分類檢視"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }
}

/// Deterministic condition required to unlock a `Medal`.
public enum MedalCondition: Sendable, Codable, Hashable {
    case exploredAreaSquareMeters(Double)
    case totalDistanceMeters(Double)
    case unlockedLandmarkCount(Int)
    /// 解鎖符合條件的古蹟達 `target` 座；`target` 為 nil 表示要全部解鎖。條件為 nil 表示不限。
    case unlockedLandmarks(era: HistoricalEra? = nil, grade: LandmarkGrade? = nil, region: String? = nil, target: Int? = nil)
    case singleSessionDistanceMeters(Double)
    case maxCellVisitCount(Int)
    case revisitedCellCount(minVisits: Int, cellCount: Int)
    case visitedCountryCount(Int)
    case visitedCityCount(Int)
    case taiwanCitiesCompleted(Int)
    case maxSingleCityVisitDays(Int)
    case heritageDayVisit(month: Int, startDay: Int, endDay: Int)

    /// Default category derived from this condition.
    public var defaultCategory: MedalCategory {
        switch self {
        case .exploredAreaSquareMeters, .visitedCountryCount, .visitedCityCount, .taiwanCitiesCompleted: return .exploration
        case .totalDistanceMeters, .singleSessionDistanceMeters: return .distance
        case .unlockedLandmarkCount, .unlockedLandmarks, .heritageDayVisit: return .landmarks
        case .maxCellVisitCount, .revisitedCellCount, .maxSingleCityVisitDays: return .revisit
        }
    }

    /// Traditional Chinese description of the unlock requirement.
    public var requirementText: String {
        switch self {
        case .exploredAreaSquareMeters(let area):
            if area >= 1_000_000 {
                return String(format: "探索面積達 %.2f 平方公里", area / 1_000_000.0)
            } else {
                return String(format: "消除迷霧面積達 %.0f 平方公尺", area)
            }
        case .totalDistanceMeters(let distance):
            if distance >= 1_000 {
                return String(format: "累計探索里程達 %.1f 公里", distance / 1_000.0)
            } else {
                return String(format: "累計探索里程達 %.0f 公尺", distance)
            }
        case .unlockedLandmarkCount(let count):
            return "解鎖 \(count) 座歷史遺跡"
        case .unlockedLandmarks(let era, let grade, let region, let target):
            let scope = [region, era.map { "「\($0.displayName)」" }, grade?.displayName].compactMap { $0 }.joined()
            let noun = grade == .worldHeritage ? "" : "古蹟"
            return target.map { "解鎖 \($0) 座\(scope)\(noun)" } ?? "解鎖全部\(scope)\(noun)"
        case .singleSessionDistanceMeters(let distance):
            if distance >= 1_000 {
                return String(format: "單次出征里程達 %.1f 公里", distance / 1_000.0)
            } else {
                return String(format: "單次出征里程達 %.0f 公尺", distance)
            }
        case .maxCellVisitCount(let targetVisits):
            return "任一網格重訪次數達 \(targetVisits) 次"
        case .revisitedCellCount(let minVisits, let cellCount):
            return "累計 \(cellCount) 個網格重訪達 \(minVisits) 次以上"
        case .visitedCountryCount(let targetCountries):
            return "實地踏足 \(targetCountries) 個國家或地區"
        case .visitedCityCount(let targetCities):
            return "實地造訪 \(targetCities) 座城市"
        case .taiwanCitiesCompleted(let count):
            return "完成臺灣 \(count) 縣市全境足跡"
        case .maxSingleCityVisitDays(let targetDays):
            return "在同一座城市累積造訪達 \(targetDays) 天"
        case .heritageDayVisit(let month, let startDay, let endDay):
            return "於每年 \(month)/\(startDay)–\(month)/\(endDay) 全國古蹟日期間解鎖或造訪任一古蹟"
        }
    }

    public func requirementText(for lang: AppLanguage) -> String {
        let resolved = lang.resolved
        if resolved == .traditionalChinese { return requirementText }
        switch self {
        case .exploredAreaSquareMeters(let area):
            if area >= 1_000_000 {
                return L10n.fmt("探索面積達 %.2f 平方公里", lang: resolved, area / 1_000_000.0)
            } else {
                return L10n.fmt("消除迷霧面積達 %.0f 平方公尺", lang: resolved, area)
            }
        case .totalDistanceMeters(let distance):
            if distance >= 1_000 {
                return L10n.fmt("累計探索里程達 %.1f 公里", lang: resolved, distance / 1_000.0)
            } else {
                return L10n.fmt("累計探索里程達 %.0f 公尺", lang: resolved, distance)
            }
        case .unlockedLandmarkCount(let count):
            return L10n.fmt("解鎖 %d 座歷史遺跡", lang: resolved, count)
        case .unlockedLandmarks(let era, let grade, let region, let target):
            let regionLoc = region.map { L10n.countryName($0, lang: resolved) == $0 ? L10n.tr($0, lang: resolved) : L10n.countryName($0, lang: resolved) }
            let eraLoc = era?.displayName(for: resolved)
            let gradeLoc = grade?.displayName(for: resolved)
            let scope = [regionLoc, eraLoc, gradeLoc].compactMap { $0 }.joined(separator: " ")
            if let target {
                return L10n.fmt("解鎖 %1$d 處 %2$@", lang: resolved, target, scope)
            } else {
                return L10n.fmt("解鎖全部 %@", lang: resolved, scope)
            }
        case .singleSessionDistanceMeters(let distance):
            if distance >= 1_000 {
                return L10n.fmt("單次出征里程達 %.1f 公里", lang: resolved, distance / 1_000.0)
            } else {
                return L10n.fmt("單次出征里程達 %.0f 公尺", lang: resolved, distance)
            }
        case .maxCellVisitCount(let targetVisits):
            return L10n.fmt("任一網格重訪次數達 %d 次", lang: resolved, targetVisits)
        case .revisitedCellCount(let minVisits, let cellCount):
            return L10n.fmt("累計 %1$d 個網格重訪達 %2$d 次以上", lang: resolved, cellCount, minVisits)
        case .visitedCountryCount(let targetCountries):
            return L10n.fmt("實地踏足 %d 個國家或地區", lang: resolved, targetCountries)
        case .visitedCityCount(let targetCities):
            return L10n.fmt("實地造訪 %d 座城市", lang: resolved, targetCities)
        case .taiwanCitiesCompleted(let count):
            return L10n.fmt("完成臺灣 %d 縣市全境足跡", lang: resolved, count)
        case .maxSingleCityVisitDays(let targetDays):
            return L10n.fmt("在同一座城市累積造訪達 %d 天", lang: resolved, targetDays)
        case .heritageDayVisit(let month, let startDay, let endDay):
            return L10n.fmt("於每年 %1$d/%2$d–%3$d/%4$d 全國古蹟日期間解鎖或造訪任一古蹟", lang: resolved, month, startDay, month, endDay)
        }
    }
}

/// An honor medal awarded for exploration milestones and thematic heritage collections.
public struct Medal: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let description: String
    public let tier: MedalTier
    public let category: MedalCategory
    public let condition: MedalCondition
    public let iconName: String
    public let issuedCertificateTitle: String

    public init(
        id: String,
        title: String,
        subtitle: String,
        description: String,
        tier: MedalTier,
        category: MedalCategory? = nil,
        condition: MedalCondition,
        iconName: String,
        issuedCertificateTitle: String
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.description = description
        self.tier = tier
        self.category = category ?? condition.defaultCategory
        self.condition = condition
        self.iconName = iconName
        self.issuedCertificateTitle = issuedCertificateTitle
    }

    public func localizedTitle(for lang: AppLanguage) -> String {
        L10n.tr(title, lang: lang)
    }

    public func localizedSubtitle(for lang: AppLanguage) -> String {
        L10n.tr(subtitle, lang: lang)
    }

    public func localizedDescription(for lang: AppLanguage) -> String {
        L10n.tr(description, lang: lang)
    }

    public func localizedIssuedCertificateTitle(for lang: AppLanguage) -> String {
        L10n.tr(issuedCertificateTitle, lang: lang)
    }
}

/// Built-in catalog of exploration medals spanning bronze to legendary tiers.
public enum MedalCatalog {
    public static let all: [Medal] = [
        Medal(
            id: "medal-first-mist-cleared",
            title: "初試羅盤",
            subtitle: "踏出驅散時代迷霧的第一步",
            description: "首次親身走入未知地圖並消除超過 10,000 平方公尺的歷史迷霧，正式啟程成為時代行者。",
            tier: .bronze,
            condition: .exploredAreaSquareMeters(10_000),
            iconName: "safari.fill",
            issuedCertificateTitle: "時代行者初階授證"
        ),
        Medal(
            id: "medal-first-landmark",
            title: "古蹟尋蹤者",
            subtitle: "首次在迷霧深處喚醒歷史地標",
            description: "成功進入並解鎖你的第一座歷史遺跡，讓塵封歲月重新顯現於製圖卷軸之上。",
            tier: .bronze,
            condition: .unlockedLandmarkCount(1),
            iconName: "mappin.and.ellipse",
            issuedCertificateTitle: "初遇古蹟歷史見證書"
        ),
        Medal(
            id: "medal-one-kilometer-stride",
            title: "街巷行腳人",
            subtitle: "用雙腳丈量城市歷史紋理",
            description: "累計探索步行或慢跑里程突破 1 公里，記錄屬於自己的行旅足跡。",
            tier: .bronze,
            condition: .totalDistanceMeters(1_000),
            iconName: "figure.walk",
            issuedCertificateTitle: "千里行腳起步獎狀"
        ),
        Medal(
            id: "medal-single-expedition-1500",
            title: "不倦遠征隊",
            subtitle: "單次長距離巡行不停歇",
            description: "在單次探索旅程中持續移動達 1.5 公里，保持穩健的踏查節奏。",
            tier: .silver,
            condition: .singleSessionDistanceMeters(1_500),
            iconName: "figure.run",
            issuedCertificateTitle: "耐力遠征榮譽獎狀"
        ),
        Medal(
            id: "medal-three-landmarks",
            title: "史冊蒐藏家",
            subtitle: "串聯多處跨時代的空間記憶",
            description: "累計解鎖 3 座歷史遺跡，拼湊出城市過往的多重時代切面。",
            tier: .silver,
            condition: .unlockedLandmarkCount(3),
            iconName: "books.vertical.fill",
            issuedCertificateTitle: "三蹟連珠史冊收藏認證"
        ),
        Medal(
            id: "medal-cartographer-area-100k",
            title: "白銀製圖師",
            subtitle: "重繪十萬平方公尺的清晰疆域",
            description: "累計消除迷霧面積達 100,000 平方公尺，你的製圖羊皮卷已日漸清晰。",
            tier: .silver,
            condition: .exploredAreaSquareMeters(100_000),
            iconName: "map.fill",
            issuedCertificateTitle: "白銀製圖師授勳證書"
        ),
        Medal(
            id: "medal-five-kilometers",
            title: "五里長征者",
            subtitle: "跨越城區與河岸的歷史長旅",
            description: "累計探索距離突破 5 公里，從古城門到現代廣場皆留下足跡。",
            tier: .gold,
            condition: .totalDistanceMeters(5_000),
            iconName: "road.lanes",
            issuedCertificateTitle: "五里長征黃金功勳狀"
        ),
        Medal(
            id: "medal-ming-qing-master",
            title: "明清風華典藏家",
            subtitle: "走訪三十座清代城門與老街商脈",
            description: "解鎖 30 座「明清史蹟」時代的歷史遺跡，見證府城與街庄的風華。",
            tier: .gold,
            condition: .unlockedLandmarks(era: .mingQing, target: 30),
            iconName: "building.columns.fill",
            issuedCertificateTitle: "明清史蹟全覽宗師認證"
        ),
        Medal(
            id: "medal-taipei-guardian",
            title: "臺北城垣守護者",
            subtitle: "踏查臺北市全部國定古蹟",
            description: "解鎖所有位於「臺北市」的國定古蹟，從北門承恩門到總統府無一遺漏。",
            tier: .gold,
            condition: .unlockedLandmarks(grade: .national, region: "臺北市"),
            iconName: "shield.checkered",
            issuedCertificateTitle: "臺北城垣全境踏查金璽狀"
        ),
        Medal(
            id: "medal-era-legend",
            title: "時代大航海家",
            subtitle: "跨越百座歷史名勝與廣袤迷霧",
            description: "解鎖至少 100 座歷史遺跡，成為足以載入時代迷霧編年史的傳奇探索者。",
            tier: .legendary,
            condition: .unlockedLandmarkCount(100),
            iconName: "crown.fill",
            issuedCertificateTitle: "時代迷霧傳奇大航海家金榜"
        ),
        Medal(
            id: "medal-national-first",
            title: "國定古蹟初訪",
            subtitle: "第一座國家級文化資產",
            description: "解鎖第一座國定古蹟，踏進國家級文化資產的殿堂。",
            tier: .silver,
            condition: .unlockedLandmarks(grade: .national, target: 1),
            iconName: "seal.fill",
            issuedCertificateTitle: "國定古蹟初訪認證"
        ),
        Medal(
            id: "medal-national-10",
            title: "國定古蹟巡禮者",
            subtitle: "十座國家級文化資產",
            description: "解鎖 10 座國定古蹟。",
            tier: .gold,
            condition: .unlockedLandmarks(grade: .national, target: 10),
            iconName: "rosette",
            issuedCertificateTitle: "國定古蹟十景巡禮金狀"
        ),
        Medal(
            id: "medal-world-heritage-first",
            title: "世界遺產初訪",
            subtitle: "第一處人類共同的文化寶藏",
            description: "解鎖第一處 UNESCO 世界遺產。",
            tier: .silver,
            condition: .unlockedLandmarks(grade: .worldHeritage, target: 1),
            iconName: "globe.europe.africa.fill",
            issuedCertificateTitle: "世界遺產初訪認證"
        ),
        Medal(
            id: "medal-world-heritage-10",
            title: "世界遺產收藏家",
            subtitle: "走過十處世界遺產",
            description: "解鎖 10 處 UNESCO 世界遺產。",
            tier: .legendary,
            condition: .unlockedLandmarks(grade: .worldHeritage, target: 10),
            iconName: "globe",
            issuedCertificateTitle: "世界遺產十景收藏家金榜"
        ),
        Medal(
            id: "medal-familiar-paths",
            title: "街巷熟門熟路",
            subtitle: "重返記憶裡的古道與老街",
            description: "重複走訪曾經踏查的街廓，累計有 10 個網格重訪達 3 次以上，為地圖染上熟悉光澤。",
            tier: .silver,
            condition: .revisitedCellCount(minVisits: 3, cellCount: 10),
            iconName: "arrow.triangle.2.circlepath.circle.fill",
            issuedCertificateTitle: "熟門熟路重訪探索認證"
        ),
        Medal(
            id: "medal-revisit-master",
            title: "時光重訪達人",
            subtitle: "在同一歷史地帶留下傳奇常客足跡",
            description: "於任一歷史地點或日常路徑反覆踏查累積達 8 次，成為名副其實的傳奇常客。",
            tier: .gold,
            condition: .maxCellVisitCount(8),
            iconName: "flame.fill",
            issuedCertificateTitle: "時光重訪達人榮譽狀"
        ),
        Medal(
            id: "medal-countries-5",
            title: "五國行旅者",
            subtitle: "足跡跨出五個國家與邊境",
            description: "在真實地圖上累積踏足 5 個不同國家或地區，於護照頁留下跨國朱印。",
            tier: .silver,
            condition: .visitedCountryCount(5),
            iconName: "globe.asia.australia.fill",
            issuedCertificateTitle: "五國跨界探索認證狀"
        ),
        Medal(
            id: "medal-countries-10",
            title: "十國遠航使",
            subtitle: "行囊裝滿十國風土與古蹟印記",
            description: "累積造訪 10 個國家或地區，你的足跡護照已橫跨多個文明區域。",
            tier: .gold,
            condition: .visitedCountryCount(10),
            iconName: "airplane.departure",
            issuedCertificateTitle: "十國遠航探索金印狀"
        ),
        Medal(
            id: "medal-countries-20",
            title: "二十國大世界行者",
            subtitle: "橫越二十國疆域的傳奇護照",
            description: "於全球累積造訪 20 個國家或地區，堪稱現代製圖航海家。",
            tier: .legendary,
            condition: .visitedCountryCount(20),
            iconName: "globe.europe.africa.fill",
            issuedCertificateTitle: "二十國世界行者傳奇金榜"
        ),
        Medal(
            id: "medal-cities-5",
            title: "五城散步家",
            subtitle: "走訪五座城市的街巷風華",
            description: "在五座城市撥開迷霧並收錄城市印記，體驗各城截然不同的街區脈絡。",
            tier: .bronze,
            condition: .visitedCityCount(5),
            iconName: "building.2.fill",
            issuedCertificateTitle: "五城街巷行旅證書"
        ),
        Medal(
            id: "medal-cities-15",
            title: "十五城巡遊者",
            subtitle: "串聯十五座城市的多元文化記憶",
            description: "實地踏查 15 座城市，建立跨越山海與城鎮的個人地圖典藏。",
            tier: .gold,
            condition: .visitedCityCount(15),
            iconName: "map.fill",
            issuedCertificateTitle: "十五城文化巡遊金印狀"
        ),
        Medal(
            id: "medal-taiwan-22-cities",
            title: "臺灣廿二縣市全制霸",
            subtitle: "踏遍本島與離島全部二十二個縣市",
            description: "完成臺灣二十二個縣市的全境實地踏查，點亮全島與澎湖、金門、馬祖的完整拼圖。",
            tier: .legendary,
            condition: .taiwanCitiesCompleted(22),
            iconName: "seal.fill",
            issuedCertificateTitle: "臺灣二十二縣市全制霸典藏金璽"
        ),
        Medal(
            id: "medal-city-30-days",
            title: "城市守望三十日",
            subtitle: "在同一座城市耕耘三十個探索日",
            description: "於同一座城市累計在 30 個不同日期踏出探索足跡，見證日常街廓的四季變化。",
            tier: .gold,
            condition: .maxSingleCityVisitDays(30),
            iconName: "calendar.badge.clock",
            issuedCertificateTitle: "城市守望三十日榮譽證書"
        ),
        Medal(
            id: "medal-national-heritage-day",
            title: "全國古蹟日限定章",
            subtitle: "響應九月臺灣文化資產守護盛典",
            description: "於每年 9 月 15 日至 9 月 25 日全國古蹟日期間，親自實地解鎖或重訪任一座歷史古蹟即可獲頒限定徽章。",
            tier: .gold,
            condition: .heritageDayVisit(month: 9, startDay: 15, endDay: 25),
            iconName: "building.columns.fill",
            issuedCertificateTitle: "全國古蹟日踏查限定榮譽證書"
        )
    ]

    public static func medal(id: String) -> Medal? {
        all.first { $0.id == id }
    }
}
