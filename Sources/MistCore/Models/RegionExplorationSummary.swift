import Foundation

/// Geographic aggregation scope for regional exploration statistics.
public enum RegionScope: String, Sendable, Codable, Hashable {
    case global
    case continent
    case country
    case city
}

/// Exploration coverage and landmark discovery stats for a single geographic region.
public struct RegionExplorationStat: Sendable, Hashable, Identifiable {
    public let id: String
    public let scope: RegionScope
    public let name: String
    public let parentName: String?
    public let exploredCellCount: Int
    public let exploredAreaSquareMeters: Double
    public let referenceAreaSquareMeters: Double
    public let exploredPercentage: Double
    public let unlockedLandmarkCount: Int
    public let totalLandmarkCount: Int

    public var hasProgress: Bool { exploredCellCount > 0 || unlockedLandmarkCount > 0 }

    public var landmarkUnlockRatio: Double {
        guard totalLandmarkCount > 0 else { return 0 }
        return Double(unlockedLandmarkCount) / Double(totalLandmarkCount)
    }

    public init(
        id: String,
        scope: RegionScope,
        name: String,
        parentName: String? = nil,
        exploredCellCount: Int,
        exploredAreaSquareMeters: Double,
        referenceAreaSquareMeters: Double,
        unlockedLandmarkCount: Int,
        totalLandmarkCount: Int
    ) {
        self.id = id
        self.scope = scope
        self.name = name
        self.parentName = parentName
        self.exploredCellCount = exploredCellCount
        self.exploredAreaSquareMeters = exploredAreaSquareMeters
        self.referenceAreaSquareMeters = max(1.0, referenceAreaSquareMeters)
        self.exploredPercentage = min(100.0, (exploredAreaSquareMeters / max(1.0, referenceAreaSquareMeters)) * 100.0)
        self.unlockedLandmarkCount = unlockedLandmarkCount
        self.totalLandmarkCount = totalLandmarkCount
    }

    public func localizedName(for lang: AppLanguage) -> String {
        if lang.resolved == .traditionalChinese { return name }
        switch scope {
        case .continent:
            return L10n.continentName(name, lang: lang)
        case .country:
            return L10n.countryName(name, lang: lang)
        case .city, .global:
            return L10n.tr(name, lang: lang)
        }
    }

    public func localizedParentName(for lang: AppLanguage) -> String? {
        guard let parentName else { return nil }
        if lang.resolved == .traditionalChinese { return parentName }
        switch scope {
        case .country:
            return L10n.continentName(parentName, lang: lang)
        case .city:
            return L10n.countryName(parentName, lang: lang)
        case .continent, .global:
            return L10n.tr(parentName, lang: lang)
        }
    }
}

/// Combined global, continental, national, and city-level exploration summary.
public struct RegionExplorationReport: Sendable, Hashable {
    public let global: RegionExplorationStat
    public let continents: [RegionExplorationStat]
    public let countries: [RegionExplorationStat]
    public let cities: [RegionExplorationStat]

    public init(
        global: RegionExplorationStat,
        continents: [RegionExplorationStat],
        countries: [RegionExplorationStat],
        cities: [RegionExplorationStat] = []
    ) {
        self.global = global
        self.continents = continents
        self.countries = countries
        self.cities = cities
    }
}

/// Era-level discovery coverage item (e.g., "日治時期 3/15").
public struct EraCoverageItem: Sendable, Hashable, Identifiable {
    public var id: String { era.rawValue }
    public let era: HistoricalEra
    public let visitedCount: Int
    public let totalCount: Int

    public var coverageRatio: Double {
        guard totalCount > 0 else { return 0 }
        return Double(visitedCount) / Double(totalCount)
    }

    public var percentageText: String {
        String(format: "%.0f%%", coverageRatio * 100.0)
    }

    public init(era: HistoricalEra, visitedCount: Int, totalCount: Int) {
        self.era = era
        self.visitedCount = visitedCount
        self.totalCount = totalCount
    }
}

/// Complete coverage breakdown across all six historical eras.
public struct EraCoverageReport: Sendable, Hashable {
    public let items: [EraCoverageItem]
    public let totalVisitedCount: Int
    public let totalLandmarkCount: Int

    public var overallRatio: Double {
        guard totalLandmarkCount > 0 else { return 0 }
        return Double(totalVisitedCount) / Double(totalLandmarkCount)
    }

    public init(items: [EraCoverageItem], totalVisitedCount: Int, totalLandmarkCount: Int) {
        self.items = items
        self.totalVisitedCount = totalVisitedCount
        self.totalLandmarkCount = totalLandmarkCount
    }
}

/// A single chronological node on the explorer's personal historical timeline.
public struct HistoricalTimelineNode: Sendable, Hashable, Identifiable {
    public var id: String { landmark.id }
    public let landmark: HistoricalLandmark
    public let yearNumeric: Int
    public let unlockedAt: Date
    public let visitCount: Int
    public let worldParallel: String?

    public init(
        landmark: HistoricalLandmark,
        yearNumeric: Int,
        unlockedAt: Date,
        visitCount: Int,
        worldParallel: String? = nil
    ) {
        self.landmark = landmark
        self.yearNumeric = yearNumeric
        self.unlockedAt = unlockedAt
        self.visitCount = visitCount
        self.worldParallel = worldParallel
    }
}

/// Maps Taiwan/regional landmark years to contemporaneous world-history milestones.
public enum WorldChronicleCatalog {
    public struct WorldAnchor: Sendable, Hashable {
        public let year: Int
        public let description: String
    }

    public static let anchors: [WorldAnchor] = [
        WorldAnchor(year: -447, description: "同時期世界：雅典黃金時代巴特農神廟動工、希羅多德撰寫《歷史》"),
        WorldAnchor(year: 80, description: "同時期世界：羅馬帝國弗拉維王朝興建羅馬競技場並落成啟用"),
        WorldAnchor(year: 778, description: "同時期世界：日本平安京遷都前夕、法蘭克王國查理曼遠征庇里牛斯山"),
        WorldAnchor(year: 1450, description: "同時期世界：印加帝國於安地斯山構築馬丘比丘，歐洲古騰堡改良活字印刷"),
        WorldAnchor(year: 1624, description: "同時期世界：日本德川幕府鎖國前夕、歐洲爆發三十年戰爭與荷蘭黃金時代"),
        WorldAnchor(year: 1653, description: "同時期世界：印度蒙兀兒帝國泰姬瑪哈陵完工、英國克倫威爾出任護國公"),
        WorldAnchor(year: 1661, description: "同時期世界：法國路易十四開始親政並擴建凡爾賽宮、倫敦皇家學會成立"),
        WorldAnchor(year: 1684, description: "同時期世界：牛頓撰寫《自然哲學的數學原理》、巴哈與韓德爾誕生前夕"),
        WorldAnchor(year: 1738, description: "同時期世界：歐洲啟蒙運動盛行、龐貝古城遺址首度展開系統考古發掘"),
        WorldAnchor(year: 1786, description: "同時期世界：美國起草憲法前夕、莫札特於維也納首演《費加洛的婚禮》"),
        WorldAnchor(year: 1860, description: "同時期世界：美國南北戰爭前夕、倫敦正籌建世界第一條地下鐵路"),
        WorldAnchor(year: 1874, description: "同時期世界：法國巴黎舉辦首屆印象派畫展、萬國郵政聯盟於伯恩成立"),
        WorldAnchor(year: 1884, description: "同時期世界：美國自由女神像於巴黎完成組裝、格林威治子午線定為世界時基準"),
        WorldAnchor(year: 1895, description: "同時期世界：盧米埃兄弟於巴黎首映電影、侖琴發現 X 光開啟近代物理"),
        WorldAnchor(year: 1904, description: "同時期世界：美國聖路易世界博覽會登場、紐約首條地下鐵道通車"),
        WorldAnchor(year: 1919, description: "同時期世界：巴黎和會簽署《凡爾賽條約》、德國包浩斯設計學院創立"),
        WorldAnchor(year: 1930, description: "同時期世界：第一屆世界盃足球賽於烏拉圭登場、全球經歷經濟大蕭條"),
        WorldAnchor(year: 1945, description: "同時期世界：第二次世界大戰結束、聯合國憲章正式生效"),
        WorldAnchor(year: 1950, description: "同時期世界：戰後歐洲統合啟動、現代電子計算機與民航客機迅速普及"),
        WorldAnchor(year: 1980, description: "同時期世界：全球進入個人電腦與網際網路黎明期，文化遺產保存成為共識")
    ]

    public static func parallel(for year: Int) -> String {
        guard let nearest = anchors.min(by: { abs($0.year - year) < abs($1.year - year) }) else {
            return "同時期世界：人類文明跨越海洋與城市交流發展"
        }
        return nearest.description
    }
}

/// Chronological summary of unlocked historical landmarks from earliest to latest era.
public struct HistoricalTimelineSummary: Sendable, Hashable {
    public let nodes: [HistoricalTimelineNode]
    public let earliestYear: Int?
    public let latestYear: Int?
    public let spanYears: Int
    public let spanDescription: String

    public init(
        nodes: [HistoricalTimelineNode],
        earliestYear: Int?,
        latestYear: Int?,
        spanYears: Int,
        spanDescription: String
    ) {
        self.nodes = nodes
        self.earliestYear = earliestYear
        self.latestYear = latestYear
        self.spanYears = spanYears
        self.spanDescription = spanDescription
    }

    public func spanDescription(for lang: AppLanguage) -> String {
        if lang.resolved == .traditionalChinese { return spanDescription }
        guard let earliest = earliestYear, let latest = latestYear else {
            return L10n.tr("尚未解鎖帶年份標記的歷史遺跡", lang: lang)
        }
        let fmtYear: (Int) -> String = { y in
            L10n.formatYearBuilt(y < 0 ? "西元前 \(abs(y)) 年" : "\(y)", numeric: y, lang: lang)
        }
        if earliest == latest {
            return L10n.fmt("你走過的古蹟聚焦於 %@", lang: lang, fmtYear(earliest))
        }
        return L10n.fmt("你走過的古蹟橫跨 %@–%@（共 %d 年）", lang: lang, fmtYear(earliest), fmtYear(latest), spanYears)
    }

    public static func build(
        from progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all
    ) -> HistoricalTimelineSummary {
        var nodes: [HistoricalTimelineNode] = []
        for landmark in landmarks {
            guard let record = progress.unlockedLandmarks[landmark.id],
                  let year = landmark.yearBuiltNumeric else { continue }
            let visits = progress.landmarkVisitCount(for: landmark.id)
            nodes.append(
                HistoricalTimelineNode(
                    landmark: landmark,
                    yearNumeric: year,
                    unlockedAt: record.unlockedAt,
                    visitCount: max(1, visits),
                    worldParallel: WorldChronicleCatalog.parallel(for: year)
                )
            )
        }

        nodes.sort {
            if $0.yearNumeric != $1.yearNumeric {
                return $0.yearNumeric < $1.yearNumeric
            }
            return $0.unlockedAt < $1.unlockedAt
        }

        guard let earliest = nodes.first?.yearNumeric, let latest = nodes.last?.yearNumeric else {
            return HistoricalTimelineSummary(
                nodes: [],
                earliestYear: nil,
                latestYear: nil,
                spanYears: 0,
                spanDescription: "尚未解鎖帶年份標記的歷史遺跡"
            )
        }

        let span = max(0, latest - earliest)
        let formatYear: (Int) -> String = { year in
            year < 0 ? "西元前 \(abs(year)) 年" : "\(year)"
        }
        let desc: String
        if earliest == latest {
            desc = "你走過的古蹟聚焦於 \(formatYear(earliest))"
        } else {
            desc = "你走過的古蹟橫跨 \(formatYear(earliest))–\(formatYear(latest))（共 \(span) 年）"
        }

        return HistoricalTimelineSummary(
            nodes: nodes,
            earliestYear: earliest,
            latestYear: latest,
            spanYears: span,
            spanDescription: desc
        )
    }
}

/// Attributes explored grid cells and landmarks to global, continent, country, and city buckets
/// using offline `CountryResolver` polygons instead of overlapping bounding boxes.
public enum RegionExplorationSummary {

    private static let continentReferenceAreas: [String: Double] = [
        "亞洲": 44_579_000_000_000.0,
        "歐洲": 10_180_000_000_000.0,
        "南美洲": 17_840_000_000_000.0,
        "北美洲": 24_709_000_000_000.0,
        "非洲": 30_370_000_000_000.0,
        "大洋洲": 8_525_989_000_000.0,
        "南極洲": 14_200_000_000_000.0
    ]

    private static let countryReferenceAreas: [String: Double] = [
        "臺灣": 36_197_000_000.0,
        "台灣": 36_197_000_000.0,
        "日本": 377_975_000_000.0,
        "韓國": 100_210_000_000.0,
        "南韓": 100_210_000_000.0,
        "義大利": 301_340_000_000.0,
        "希臘": 131_957_000_000.0,
        "秘魯": 1_285_216_000_000.0,
        "印度": 3_287_263_000_000.0,
        "柬埔寨": 181_035_000_000.0,
        "埃及": 1_002_450_000_000.0,
        "約旦": 89_342_000_000.0,
        "土耳其": 783_562_000_000.0,
        "肯亞": 580_367_000_000.0,
        "法國": 551_695_000_000.0
    ]

    /// Computes global, continental, national, and city exploration statistics for `progress`.
    public static func summarize(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all,
        countryResolver: CountryResolver = .shared
    ) -> RegionExplorationReport {
        let totalUnlockedLandmarks = landmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
        let global = RegionExplorationStat(
            id: "global",
            scope: .global,
            name: "全球總覽",
            parentName: nil,
            exploredCellCount: progress.exploredCellCount,
            exploredAreaSquareMeters: progress.exploredAreaSquareMeters,
            referenceAreaSquareMeters: ExplorerProgress.worldLandAreaSquareMeters,
            unlockedLandmarkCount: totalUnlockedLandmarks,
            totalLandmarkCount: landmarks.count
        )

        var countryCellCounts: [String: Int] = [:]
        var countryAreas: [String: Double] = [:]
        var countryContinents: [String: String] = [:]
        var continentCellCounts: [String: Int] = [:]
        var continentAreas: [String: Double] = [:]

        // Cache coarse 5km cell -> resolved country to avoid repeating polygon checks across adjacent 17m cells.
        var coarseCache: [String: ResolvedCountry?] = [:]

        for cell in progress.exploredCells.values {
            let coord = cell.key.centerCoordinate
            let area = cell.key.groundAreaSquareMeters
            let coarseKey = CoarsePlaceGrid.tileKey(for: coord)

            let resolved: ResolvedCountry?
            if let cached = coarseCache[coarseKey] {
                resolved = cached
            } else {
                let fresh = countryResolver.resolve(coord)
                coarseCache[coarseKey] = fresh
                resolved = fresh
            }

            if let resolved {
                let countryName = canonicalCountryName(resolved.localizedName, isoCode: resolved.isoCode)
                countryCellCounts[countryName, default: 0] += 1
                countryAreas[countryName, default: 0] += area
                countryContinents[countryName] = resolved.continent

                continentCellCounts[resolved.continent, default: 0] += 1
                continentAreas[resolved.continent, default: 0] += area
            } else {
                continentCellCounts["海域與未分類", default: 0] += 1
                continentAreas["海域與未分類", default: 0] += area
            }
        }

        // Also include visited countries recorded via `visitedPlaces`.
        for place in progress.visitedCountries {
            let name = canonicalCountryName(place.name, isoCode: place.countryCode)
            if countryCellCounts[name] == nil {
                countryCellCounts[name] = 0
                countryAreas[name] = 0
            }
            if countryContinents[name] == nil,
               let resolved = countryResolver.resolve(place.sampleCoordinate) {
                countryContinents[name] = resolved.continent
            }
        }

        // Pre-group landmarks once in O(L) so continent/country/city aggregation never scans 2,000+ landmarks repeatedly.
        let spatialIndex = LandmarkSpatialIndex.resolved(for: landmarks)
        var landmarksByContinent: [String: [HistoricalLandmark]] = [:]
        var landmarksByCountry: [String: [HistoricalLandmark]] = [:]
        var landmarksByCity: [String: [HistoricalLandmark]] = [:]
        for landmark in landmarks {
            landmarksByContinent[landmark.continent, default: []].append(landmark)
            let countryKey = canonicalCountryName(landmark.country, isoCode: nil)
            landmarksByCountry[countryKey, default: []].append(landmark)
            if !landmark.city.isEmpty {
                landmarksByCity[landmark.city, default: []].append(landmark)
            }
        }

        // Build continent list covering all continents represented in landmarks or explored cells.
        let activeContinents = Set(continentCellCounts.keys)
            .filter { $0 != "海域與未分類" || (continentCellCounts[$0] ?? 0) > 0 }
            .union(landmarksByContinent.keys)

        let continents: [RegionExplorationStat] = activeContinents.map { continentName in
            let continentLandmarks = landmarksByContinent[continentName] ?? []
            let unlocked = continentLandmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
            let refArea = continentReferenceAreas[continentName] ?? 20_000_000_000_000.0

            return RegionExplorationStat(
                id: "continent-\(continentName)",
                scope: .continent,
                name: continentName,
                parentName: "全球",
                exploredCellCount: continentCellCounts[continentName, default: 0],
                exploredAreaSquareMeters: continentAreas[continentName, default: 0],
                referenceAreaSquareMeters: refArea,
                unlockedLandmarkCount: unlocked,
                totalLandmarkCount: continentLandmarks.count
            )
        }.sorted {
            if $0.exploredCellCount != $1.exploredCellCount {
                return $0.exploredCellCount > $1.exploredCellCount
            }
            return $0.totalLandmarkCount > $1.totalLandmarkCount
        }

        // Build country list covering all countries in catalog or visited/explored cells.
        let activeCountries = Set(countryCellCounts.keys).union(landmarksByCountry.keys)

        let countries: [RegionExplorationStat] = activeCountries.map { countryName in
            let countryLandmarks = landmarksByCountry[countryName] ?? []
            let unlocked = countryLandmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
            let parent = countryContinents[countryName] ?? countryLandmarks.first?.continent ?? "全球"
            let refArea = countryReferenceAreas[countryName] ?? 300_000_000_000.0

            return RegionExplorationStat(
                id: "country-\(countryName)",
                scope: .country,
                name: countryName,
                parentName: parent,
                exploredCellCount: countryCellCounts[countryName, default: 0],
                exploredAreaSquareMeters: countryAreas[countryName, default: 0],
                referenceAreaSquareMeters: refArea,
                unlockedLandmarkCount: unlocked,
                totalLandmarkCount: countryLandmarks.count
            )
        }.sorted {
            if $0.exploredCellCount != $1.exploredCellCount {
                return $0.exploredCellCount > $1.exploredCellCount
            }
            if $0.unlockedLandmarkCount != $1.unlockedLandmarkCount {
                return $0.unlockedLandmarkCount > $1.unlockedLandmarkCount
            }
            return $0.totalLandmarkCount > $1.totalLandmarkCount
        }

        // Build city-level statistics combining landmark cities and visited cities via coarse grid + spatial index.
        var cityCellCounts: [String: Int] = [:]
        var cityAreas: [String: Double] = [:]
        var coarseCityCache: [String: String?] = [:]
        for cell in progress.exploredCells.values {
            let coord = cell.key.centerCoordinate
            let coarseKey = CoarsePlaceGrid.tileKey(for: coord)
            let bestCity: String?
            if let cached = coarseCityCache[coarseKey] {
                bestCity = cached
            } else {
                let hit = spatialIndex.nearestLandmark(
                    to: coord,
                    maxSearchRadiusMeters: 18_000.0,
                    matching: { !$0.city.isEmpty }
                )
                let resolvedCity = hit?.landmark.city
                coarseCityCache[coarseKey] = resolvedCity
                bestCity = resolvedCity
            }
            if let bestCity {
                cityCellCounts[bestCity, default: 0] += 1
                cityAreas[bestCity, default: 0] += cell.key.groundAreaSquareMeters
            }
        }

        let visitedCityNames = Set(progress.visitedCities.map { $0.name.replacingOccurrences(of: "台", with: "臺") })
        let uniqueCities = Set(landmarksByCity.keys).union(visitedCityNames)

        let cities: [RegionExplorationStat] = uniqueCities.map { cityName in
            let cityLandmarks = landmarksByCity[cityName] ?? []
            let unlocked = cityLandmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
            let visitedPlace = progress.visitedCities.first {
                $0.name.replacingOccurrences(of: "台", with: "臺") == cityName
            }
            let parentCountry: String
            if let firstLandmark = cityLandmarks.first {
                parentCountry = canonicalCountryName(firstLandmark.country, isoCode: nil)
            } else if let visitedPlace {
                parentCountry = canonicalCountryName(CountryResolver.localizedCountryName(for: visitedPlace.countryCode), isoCode: visitedPlace.countryCode)
            } else {
                parentCountry = "臺灣"
            }

            return RegionExplorationStat(
                id: "city-\(cityName)",
                scope: .city,
                name: cityName,
                parentName: parentCountry,
                exploredCellCount: cityCellCounts[cityName, default: 0],
                exploredAreaSquareMeters: cityAreas[cityName, default: 0],
                referenceAreaSquareMeters: 271_800_000.0,
                unlockedLandmarkCount: unlocked,
                totalLandmarkCount: cityLandmarks.count
            )
        }.sorted {
            if $0.unlockedLandmarkCount != $1.unlockedLandmarkCount {
                return $0.unlockedLandmarkCount > $1.unlockedLandmarkCount
            }
            if $0.exploredCellCount != $1.exploredCellCount {
                return $0.exploredCellCount > $1.exploredCellCount
            }
            return $0.totalLandmarkCount > $1.totalLandmarkCount
        }

        return RegionExplorationReport(
            global: global,
            continents: continents,
            countries: countries,
            cities: cities
        )
    }

    /// Summarizes visited vs total landmarks for each historical era in chronological order.
    public static func summarizeEraCoverage(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all
    ) -> EraCoverageReport {
        var groupedByEra: [HistoricalEra: [HistoricalLandmark]] = [:]
        for landmark in landmarks {
            groupedByEra[landmark.era, default: []].append(landmark)
        }
        let orderedEras = HistoricalEra.allCases.sorted { $0.chronologicalOrder < $1.chronologicalOrder }
        let items: [EraCoverageItem] = orderedEras.map { era in
            let eraLandmarks = groupedByEra[era] ?? []
            let visited = eraLandmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
            return EraCoverageItem(
                era: era,
                visitedCount: visited,
                totalCount: eraLandmarks.count
            )
        }
        let totalVisited = items.reduce(0) { $0 + $1.visitedCount }
        return EraCoverageReport(
            items: items,
            totalVisitedCount: totalVisited,
            totalLandmarkCount: landmarks.count
        )
    }

    private static func canonicalCountryName(_ rawName: String, isoCode: String?) -> String {
        if isoCode?.uppercased() == "TW" || rawName == "台灣" || rawName == "臺灣" {
            return "臺灣"
        }
        return rawName
    }
}
