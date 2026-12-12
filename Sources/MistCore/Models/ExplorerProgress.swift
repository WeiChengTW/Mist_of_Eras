import Foundation

/// Record of when and where a landmark was first discovered.
public struct UnlockedLandmarkRecord: Sendable, Codable, Hashable, Identifiable {
    public var id: String { landmarkID }
    public let landmarkID: String
    public let unlockedAt: Date
    public let unlockedCoordinate: GeoCoordinate

    public init(landmarkID: String, unlockedAt: Date = Date(), unlockedCoordinate: GeoCoordinate) {
        self.landmarkID = landmarkID
        self.unlockedAt = unlockedAt
        self.unlockedCoordinate = unlockedCoordinate
    }
}

/// Record of when an exploration medal was earned.
public struct EarnedMedalRecord: Sendable, Codable, Hashable, Identifiable {
    public var id: String { medalID }
    public let medalID: String
    public let earnedAt: Date

    public init(medalID: String, earnedAt: Date = Date()) {
        self.medalID = medalID
        self.earnedAt = earnedAt
    }
}

/// Progressive unlock stage driven by how many separate visits an explorer made to a landmark.
public enum LandmarkUnlockStage: Int, Sendable, Codable, Hashable, CaseIterable, Comparable {
    case locked = 0
    case summaryOnly = 1
    case storyUnlocked = 2
    case mastered = 3

    public init(visitCount: Int) {
        switch visitCount {
        case ...0: self = .locked
        case 1: self = .summaryOnly
        case 2: self = .storyUnlocked
        default: self = .mastered
        }
    }

    public static func < (lhs: LandmarkUnlockStage, rhs: LandmarkUnlockStage) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var displayName: String {
        switch self {
        case .locked: return "迷霧未解鎖"
        case .summaryOnly: return "初訪印記"
        case .storyUnlocked: return "熟客印記"
        case .mastered: return "古蹟守護者"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var sealTitle: String {
        switch self {
        case .locked: return "未解鎖"
        case .summaryOnly: return "初訪"
        case .storyUnlocked: return "熟客"
        case .mastered: return "守護者"
        }
    }

    public func sealTitle(for lang: AppLanguage) -> String {
        L10n.tr(sealTitle, lang: lang)
    }

    /// True once the explorer has visited the landmark at least once, unlocking full stories and fun facts immediately.
    public var unlocksFullContent: Bool {
        self >= .summaryOnly
    }
}

/// Personal travel journal entry attached to a historical landmark.
public struct LandmarkNote: Sendable, Codable, Hashable, Identifiable {
    public var id: String { landmarkID }
    public let landmarkID: String
    public var content: String
    public var mood: String
    public var updatedAt: Date

    public init(
        landmarkID: String,
        content: String,
        mood: String = "🏛️ 感動巡禮",
        updatedAt: Date = Date()
    ) {
        self.landmarkID = landmarkID
        self.content = content
        self.mood = mood
        self.updatedAt = updatedAt
    }
}

/// Complete persistent exploration state for an explorer.
public struct ExplorerProgress: Sendable, Codable, Hashable {
    /// Reference exploration area (1 km²) used to compute a human-visible city expedition percentage.
    public static let defaultReferenceAreaSquareMeters: Double = 1_000_000.0
    /// Approximate global land surface area (m²) for world-scale percentage comparison.
    public static let worldLandAreaSquareMeters: Double = 148_940_000_000_000.0

    public var explorerName: String
    public var exploredCells: [FogTileKey: ExploredCell]
    public var routeHistory: [RoutePoint]
    public var totalDistanceMeters: Double
    public var totalElevationGainMeters: Double
    public var currentSessionDistanceMeters: Double
    public var exploredAreaSquareMeters: Double
    public var referenceAreaSquareMeters: Double
    public var unlockedLandmarks: [String: UnlockedLandmarkRecord]
    public var earnedMedals: [String: EarnedMedalRecord]
    public var certificates: [Certificate]
    public var wishlistLandmarkIDs: Set<String>
    public var landmarkNotes: [String: LandmarkNote]
    public var landmarkVisitCounts: [String: Int]
    public var landmarkLastVisitedAt: [String: Date]
    public var visitedPlaces: [String: PlaceVisitRecord]
    public var resolvedGeocodeTiles: Set<String>
    public var pendingGeocodeTiles: [String: GeoCoordinate]
    public var discoveredPlaceOrigins: [String: Date]
    public var flights: [FlightRecord]
    public var nextCertificateSequence: Int
    public var lastUpdatedAt: Date

    public init(
        explorerName: String = "時代行者",
        exploredCells: [FogTileKey: ExploredCell] = [:],
        routeHistory: [RoutePoint] = [],
        totalDistanceMeters: Double = 0,
        totalElevationGainMeters: Double = 0,
        currentSessionDistanceMeters: Double = 0,
        exploredAreaSquareMeters: Double = 0,
        referenceAreaSquareMeters: Double = ExplorerProgress.defaultReferenceAreaSquareMeters,
        unlockedLandmarks: [String: UnlockedLandmarkRecord] = [:],
        earnedMedals: [String: EarnedMedalRecord] = [:],
        certificates: [Certificate] = [],
        wishlistLandmarkIDs: Set<String> = [],
        landmarkNotes: [String: LandmarkNote] = [:],
        landmarkVisitCounts: [String: Int] = [:],
        landmarkLastVisitedAt: [String: Date] = [:],
        visitedPlaces: [String: PlaceVisitRecord] = [:],
        resolvedGeocodeTiles: Set<String> = [],
        pendingGeocodeTiles: [String: GeoCoordinate] = [:],
        discoveredPlaceOrigins: [String: Date] = [:],
        flights: [FlightRecord] = [],
        nextCertificateSequence: Int = 1,
        lastUpdatedAt: Date = Date()
    ) {
        self.explorerName = explorerName
        self.exploredCells = exploredCells
        self.routeHistory = routeHistory
        self.totalDistanceMeters = totalDistanceMeters
        self.totalElevationGainMeters = max(0, totalElevationGainMeters)
        self.currentSessionDistanceMeters = currentSessionDistanceMeters
        self.exploredAreaSquareMeters = exploredAreaSquareMeters
        self.referenceAreaSquareMeters = max(1.0, referenceAreaSquareMeters)
        self.unlockedLandmarks = unlockedLandmarks
        self.earnedMedals = earnedMedals
        self.certificates = certificates
        self.wishlistLandmarkIDs = wishlistLandmarkIDs
        self.landmarkNotes = landmarkNotes
        self.landmarkVisitCounts = landmarkVisitCounts
        self.landmarkLastVisitedAt = landmarkLastVisitedAt
        self.visitedPlaces = visitedPlaces
        self.resolvedGeocodeTiles = resolvedGeocodeTiles
        self.pendingGeocodeTiles = pendingGeocodeTiles
        self.discoveredPlaceOrigins = discoveredPlaceOrigins
        self.flights = flights
        self.nextCertificateSequence = max(1, nextCertificateSequence)
        self.lastUpdatedAt = lastUpdatedAt
    }

    /// Exploration progress percentage (`0...100`) relative to `referenceAreaSquareMeters`.
    public var exploredPercentage: Double {
        min(100.0, (exploredAreaSquareMeters / max(1.0, referenceAreaSquareMeters)) * 100.0)
    }

    /// Global land area percentage (`0...100`).
    public var worldLandExploredPercentage: Double {
        min(100.0, (exploredAreaSquareMeters / Self.worldLandAreaSquareMeters) * 100.0)
    }

    /// Convenience set of all cleared tile keys.
    public var exploredTileKeys: Set<FogTileKey> {
        Set(exploredCells.keys)
    }

    /// Number of unique cleared grid cells.
    public var exploredCellCount: Int {
        exploredCells.count
    }

    /// Maximum visit count across all explored cells.
    public var maxVisitCount: Int {
        exploredCells.values.map(\.visitCount).max() ?? 0
    }

    /// Visit count for a given grid cell (`0` if unexplored).
    public func visitCount(for key: FogTileKey) -> Int {
        exploredCells[key]?.visitCount ?? 0
    }

    /// Number of distinct visits recorded for `landmarkID` (`0` if never unlocked).
    public func landmarkVisitCount(for landmarkID: String) -> Int {
        let recorded = landmarkVisitCounts[landmarkID] ?? 0
        if recorded > 0 {
            return recorded
        }
        return unlockedLandmarks[landmarkID] != nil ? 1 : 0
    }

    /// Progressive unlock stage for `landmarkID`.
    public func unlockStage(for landmarkID: String) -> LandmarkUnlockStage {
        LandmarkUnlockStage(visitCount: landmarkVisitCount(for: landmarkID))
    }

    public static let taiwan22Cities: [String] = [
        "臺北市", "新北市", "桃園市", "臺中市", "臺南市", "高雄市",
        "基隆市", "新竹市", "嘉義市", "新竹縣", "苗栗縣", "彰化縣",
        "南投縣", "雲林縣", "嘉義縣", "屏東縣", "宜蘭縣", "花蓮縣",
        "臺東縣", "澎湖縣", "金門縣", "連江縣"
    ]

    public var visitedCountries: [PlaceVisitRecord] {
        visitedPlaces.values
            .filter { $0.level == .country }
            .sorted { $0.firstVisitedAt < $1.firstVisitedAt }
    }

    public var visitedCities: [PlaceVisitRecord] {
        visitedPlaces.values
            .filter { $0.level == .city }
            .sorted { $0.firstVisitedAt < $1.firstVisitedAt }
    }

    public var visitedCountryCount: Int {
        visitedPlaces.values.filter { $0.level == .country }.count
    }

    public var visitedCityCount: Int {
        visitedPlaces.values.filter { $0.level == .city }.count
    }

    public var taiwanVisitedCityCount: Int {
        let canonical = Set(Self.taiwan22Cities)
        return Set(
            visitedPlaces.values
                .filter { $0.level == .city && $0.countryCode == "TW" }
                .map { $0.name.replacingOccurrences(of: "台", with: "臺") }
                .filter { canonical.contains($0) }
        ).count
    }

    public var maxSingleCityVisitDays: Int {
        visitedPlaces.values
            .filter { $0.level == .city }
            .map(\.visitDays)
            .max() ?? 0
    }

    public var totalFlightDistanceMeters: Double {
        flights.reduce(0.0) { $0 + $1.greatCircleDistanceMeters }
    }

    // MARK: - Codable (encodes exploredCells as a compact array for deterministic JSON)

    private enum CodingKeys: String, CodingKey {
        case explorerName
        case exploredCells
        case routeHistory
        case totalDistanceMeters
        case totalElevationGainMeters
        case currentSessionDistanceMeters
        case exploredAreaSquareMeters
        case referenceAreaSquareMeters
        case unlockedLandmarks
        case earnedMedals
        case certificates
        case wishlistLandmarkIDs
        case landmarkNotes
        case landmarkVisitCounts
        case landmarkLastVisitedAt
        case visitedPlaces
        case resolvedGeocodeTiles
        case pendingGeocodeTiles
        case discoveredPlaceOrigins
        case flights
        case nextCertificateSequence
        case lastUpdatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.explorerName = try container.decode(String.self, forKey: .explorerName)
        let cellArray = try container.decode([ExploredCell].self, forKey: .exploredCells)
        var cellMap: [FogTileKey: ExploredCell] = [:]
        cellMap.reserveCapacity(cellArray.count)
        for cell in cellArray {
            cellMap[cell.key] = cell
        }
        self.exploredCells = cellMap
        self.routeHistory = try container.decode([RoutePoint].self, forKey: .routeHistory)
        self.totalDistanceMeters = try container.decode(Double.self, forKey: .totalDistanceMeters)
        self.totalElevationGainMeters = max(0, try container.decodeIfPresent(Double.self, forKey: .totalElevationGainMeters) ?? 0)
        self.currentSessionDistanceMeters = try container.decode(Double.self, forKey: .currentSessionDistanceMeters)
        self.exploredAreaSquareMeters = try container.decode(Double.self, forKey: .exploredAreaSquareMeters)
        self.referenceAreaSquareMeters = max(1.0, try container.decodeIfPresent(Double.self, forKey: .referenceAreaSquareMeters) ?? Self.defaultReferenceAreaSquareMeters)
        self.unlockedLandmarks = try container.decode([String: UnlockedLandmarkRecord].self, forKey: .unlockedLandmarks)
        self.earnedMedals = try container.decode([String: EarnedMedalRecord].self, forKey: .earnedMedals)
        self.certificates = try container.decode([Certificate].self, forKey: .certificates)
        self.wishlistLandmarkIDs = try container.decodeIfPresent(Set<String>.self, forKey: .wishlistLandmarkIDs) ?? []
        self.landmarkNotes = try container.decodeIfPresent([String: LandmarkNote].self, forKey: .landmarkNotes) ?? [:]
        self.landmarkVisitCounts = try container.decodeIfPresent([String: Int].self, forKey: .landmarkVisitCounts) ?? [:]
        self.landmarkLastVisitedAt = try container.decodeIfPresent([String: Date].self, forKey: .landmarkLastVisitedAt) ?? [:]
        self.visitedPlaces = try container.decodeIfPresent([String: PlaceVisitRecord].self, forKey: .visitedPlaces) ?? [:]
        self.resolvedGeocodeTiles = try container.decodeIfPresent(Set<String>.self, forKey: .resolvedGeocodeTiles) ?? []
        self.pendingGeocodeTiles = try container.decodeIfPresent([String: GeoCoordinate].self, forKey: .pendingGeocodeTiles) ?? [:]
        self.discoveredPlaceOrigins = try container.decodeIfPresent([String: Date].self, forKey: .discoveredPlaceOrigins) ?? [:]
        self.flights = try container.decodeIfPresent([FlightRecord].self, forKey: .flights) ?? []
        self.nextCertificateSequence = max(1, try container.decode(Int.self, forKey: .nextCertificateSequence))
        self.lastUpdatedAt = try container.decode(Date.self, forKey: .lastUpdatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(explorerName, forKey: .explorerName)
        let sortedCells = exploredCells.values.sorted {
            if $0.key.zoom != $1.key.zoom { return $0.key.zoom < $1.key.zoom }
            if $0.key.x != $1.key.x { return $0.key.x < $1.key.x }
            return $0.key.y < $1.key.y
        }
        try container.encode(sortedCells, forKey: .exploredCells)
        try container.encode(routeHistory, forKey: .routeHistory)
        try container.encode(totalDistanceMeters, forKey: .totalDistanceMeters)
        try container.encode(totalElevationGainMeters, forKey: .totalElevationGainMeters)
        try container.encode(currentSessionDistanceMeters, forKey: .currentSessionDistanceMeters)
        try container.encode(exploredAreaSquareMeters, forKey: .exploredAreaSquareMeters)
        try container.encode(referenceAreaSquareMeters, forKey: .referenceAreaSquareMeters)
        try container.encode(unlockedLandmarks, forKey: .unlockedLandmarks)
        try container.encode(earnedMedals, forKey: .earnedMedals)
        try container.encode(certificates, forKey: .certificates)
        try container.encode(Array(wishlistLandmarkIDs).sorted(), forKey: .wishlistLandmarkIDs)
        try container.encode(landmarkNotes, forKey: .landmarkNotes)
        try container.encode(landmarkVisitCounts, forKey: .landmarkVisitCounts)
        try container.encode(landmarkLastVisitedAt, forKey: .landmarkLastVisitedAt)
        try container.encode(visitedPlaces, forKey: .visitedPlaces)
        try container.encode(Array(resolvedGeocodeTiles).sorted(), forKey: .resolvedGeocodeTiles)
        try container.encode(pendingGeocodeTiles, forKey: .pendingGeocodeTiles)
        try container.encode(discoveredPlaceOrigins, forKey: .discoveredPlaceOrigins)
        try container.encode(flights, forKey: .flights)
        try container.encode(nextCertificateSequence, forKey: .nextCertificateSequence)
        try container.encode(lastUpdatedAt, forKey: .lastUpdatedAt)
    }
}
