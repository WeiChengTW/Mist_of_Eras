import Foundation

/// Geographic aggregation scope for regional exploration statistics.
public enum RegionScope: String, Sendable, Codable, Hashable {
    case global
    case continent
    case country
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

/// Combined global, continental, and national exploration summary.
public struct RegionExplorationReport: Sendable, Hashable {
    public let global: RegionExplorationStat
    public let continents: [RegionExplorationStat]
    public let countries: [RegionExplorationStat]

    public init(
        global: RegionExplorationStat,
        continents: [RegionExplorationStat],
        countries: [RegionExplorationStat]
    ) {
        self.global = global
        self.continents = continents
        self.countries = countries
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

        return RegionExplorationReport(
            global: global,
            continents: continents,
            countries: countries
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
