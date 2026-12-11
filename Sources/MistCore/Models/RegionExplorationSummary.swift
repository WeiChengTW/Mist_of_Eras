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

    public init(landmark: HistoricalLandmark, yearNumeric: Int, unlockedAt: Date, visitCount: Int) {
        self.landmark = landmark
        self.yearNumeric = yearNumeric
        self.unlockedAt = unlockedAt
        self.visitCount = visitCount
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
                    visitCount: max(1, visits)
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

/// Attributes explored grid cells and landmarks to global, continent, and country buckets.
public enum RegionExplorationSummary {

    private struct RegionDescriptor {
        let name: String
        let parentContinent: String
        let bounds: GeoBoundingBox
        let referenceAreaSquareMeters: Double
    }

    private static let countryDescriptors: [RegionDescriptor] = [
        RegionDescriptor(
            name: "臺灣",
            parentContinent: "亞洲",
            bounds: GeoBoundingBox(minLatitude: 21.8, maxLatitude: 25.4, minLongitude: 119.3, maxLongitude: 122.1),
            referenceAreaSquareMeters: 36_197_000_000.0
        ),
        RegionDescriptor(
            name: "日本",
            parentContinent: "亞洲",
            bounds: GeoBoundingBox(minLatitude: 24.0, maxLatitude: 45.6, minLongitude: 122.9, maxLongitude: 153.9),
            referenceAreaSquareMeters: 377_975_000_000.0
        ),
        RegionDescriptor(
            name: "義大利",
            parentContinent: "歐洲",
            bounds: GeoBoundingBox(minLatitude: 36.6, maxLatitude: 47.1, minLongitude: 6.6, maxLongitude: 18.6),
            referenceAreaSquareMeters: 301_340_000_000.0
        ),
        RegionDescriptor(
            name: "希臘",
            parentContinent: "歐洲",
            bounds: GeoBoundingBox(minLatitude: 34.8, maxLatitude: 41.8, minLongitude: 19.3, maxLongitude: 29.7),
            referenceAreaSquareMeters: 131_957_000_000.0
        ),
        RegionDescriptor(
            name: "秘魯",
            parentContinent: "南美洲",
            bounds: GeoBoundingBox(minLatitude: -18.4, maxLatitude: 0.0, minLongitude: -81.4, maxLongitude: -68.6),
            referenceAreaSquareMeters: 1_285_216_000_000.0
        ),
        RegionDescriptor(
            name: "印度",
            parentContinent: "亞洲",
            bounds: GeoBoundingBox(minLatitude: 6.5, maxLatitude: 35.6, minLongitude: 68.1, maxLongitude: 97.4),
            referenceAreaSquareMeters: 3_287_263_000_000.0
        ),
        RegionDescriptor(
            name: "柬埔寨",
            parentContinent: "亞洲",
            bounds: GeoBoundingBox(minLatitude: 10.4, maxLatitude: 14.7, minLongitude: 102.3, maxLongitude: 107.6),
            referenceAreaSquareMeters: 181_035_000_000.0
        ),
        RegionDescriptor(
            name: "埃及",
            parentContinent: "非洲",
            bounds: GeoBoundingBox(minLatitude: 22.0, maxLatitude: 31.7, minLongitude: 24.7, maxLongitude: 36.9),
            referenceAreaSquareMeters: 1_002_450_000_000.0
        ),
        RegionDescriptor(
            name: "約旦",
            parentContinent: "亞洲",
            bounds: GeoBoundingBox(minLatitude: 29.1, maxLatitude: 33.4, minLongitude: 34.9, maxLongitude: 39.3),
            referenceAreaSquareMeters: 89_342_000_000.0
        )
    ]

    private static let continentDescriptors: [(name: String, bounds: GeoBoundingBox, areaSquareMeters: Double)] = [
        ("亞洲", GeoBoundingBox(minLatitude: -11.0, maxLatitude: 77.0, minLongitude: 26.0, maxLongitude: 180.0), 44_579_000_000_000.0),
        ("歐洲", GeoBoundingBox(minLatitude: 34.5, maxLatitude: 71.5, minLongitude: -25.0, maxLongitude: 60.0), 10_180_000_000_000.0),
        ("南美洲", GeoBoundingBox(minLatitude: -56.0, maxLatitude: 13.0, minLongitude: -82.0, maxLongitude: -34.0), 17_840_000_000_000.0),
        ("北美洲", GeoBoundingBox(minLatitude: 7.0, maxLatitude: 83.0, minLongitude: -168.0, maxLongitude: -52.0), 24_709_000_000_000.0),
        ("非洲", GeoBoundingBox(minLatitude: -35.0, maxLatitude: 37.5, minLongitude: -18.0, maxLongitude: 52.0), 30_370_000_000_000.0),
        ("大洋洲", GeoBoundingBox(minLatitude: -48.0, maxLatitude: 0.0, minLongitude: 110.0, maxLongitude: 180.0), 8_525_989_000_000.0)
    ]

    /// Computes global, continental, and country exploration statistics for `progress`.
    public static func summarize(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all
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
        var continentCellCounts: [String: Int] = [:]
        var continentAreas: [String: Double] = [:]

        for cell in progress.exploredCells.values {
            let coord = cell.key.centerCoordinate
            let area = cell.key.groundAreaSquareMeters

            let country = classifyCountry(for: coord)
            let continent: String
            if let country {
                countryCellCounts[country.name, default: 0] += 1
                countryAreas[country.name, default: 0] += area
                continent = country.parentContinent
            } else {
                continent = classifyContinent(for: coord)
            }

            continentCellCounts[continent, default: 0] += 1
            continentAreas[continent, default: 0] += area
        }

        // Build continent list covering all continents represented in landmarks or explored cells.
        let landmarkContinents = Set(landmarks.map(\.continent))
        let activeContinents = Set(continentCellCounts.keys).union(landmarkContinents)

        let continents: [RegionExplorationStat] = activeContinents.map { continentName in
            let continentLandmarks = landmarks.filter { $0.continent == continentName }
            let unlocked = continentLandmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
            let refArea = continentDescriptors.first(where: { $0.name == continentName })?.areaSquareMeters
                ?? 20_000_000_000_000.0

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

        // Build country list covering all countries in catalog or explored cells.
        let landmarkCountries = Set(landmarks.map(\.country))
        let activeCountries = Set(countryCellCounts.keys).union(landmarkCountries)

        let countries: [RegionExplorationStat] = activeCountries.map { countryName in
            let countryLandmarks = landmarks.filter { $0.country == countryName }
            let unlocked = countryLandmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
            let descriptor = countryDescriptors.first { $0.name == countryName }
            let parent = descriptor?.parentContinent ?? countryLandmarks.first?.continent ?? "全球"
            let refArea = descriptor?.referenceAreaSquareMeters ?? 300_000_000_000.0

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

        // Build city-level statistics (e.g., 臺北市, 臺南市, 新北市...) using nearest city landmark cluster within 18 km.
        var cityCellCounts: [String: Int] = [:]
        var cityAreas: [String: Double] = [:]
        for cell in progress.exploredCells.values {
            let coord = cell.key.centerCoordinate
            var bestCity: String?
            var bestDist = 18_000.0
            for landmark in landmarks where !landmark.city.isEmpty {
                let d = coord.distance(to: landmark.coordinate)
                if d <= bestDist {
                    bestDist = d
                    bestCity = landmark.city
                }
            }
            if let bestCity {
                cityCellCounts[bestCity, default: 0] += 1
                cityAreas[bestCity, default: 0] += cell.key.groundAreaSquareMeters
            }
        }

        let uniqueCities = Set(landmarks.map(\.city).filter { !$0.isEmpty })
        let cities: [RegionExplorationStat] = uniqueCities.map { cityName in
            let cityLandmarks = landmarks.filter { $0.city == cityName }
            let unlocked = cityLandmarks.filter { progress.unlockedLandmarks[$0.id] != nil }.count
            let parentCountry = cityLandmarks.first?.country ?? "臺灣"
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
        let orderedEras = HistoricalEra.allCases.sorted { $0.chronologicalOrder < $1.chronologicalOrder }
        let items: [EraCoverageItem] = orderedEras.map { era in
            let eraLandmarks = landmarks.filter { $0.era == era }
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

    private static func classifyCountry(for coordinate: GeoCoordinate) -> RegionDescriptor? {
        countryDescriptors.first { $0.bounds.contains(coordinate) }
    }

    private static func classifyContinent(for coordinate: GeoCoordinate) -> String {
        for descriptor in continentDescriptors where descriptor.bounds.contains(coordinate) {
            return descriptor.name
        }
        return "其他地區"
    }
}
