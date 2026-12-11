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
    public var currentSessionDistanceMeters: Double
    public var exploredAreaSquareMeters: Double
    public var referenceAreaSquareMeters: Double
    public var unlockedLandmarks: [String: UnlockedLandmarkRecord]
    public var earnedMedals: [String: EarnedMedalRecord]
    public var certificates: [Certificate]
    public var wishlistLandmarkIDs: Set<String>
    public var nextCertificateSequence: Int
    public var lastUpdatedAt: Date

    public init(
        explorerName: String = "時代行者",
        exploredCells: [FogTileKey: ExploredCell] = [:],
        routeHistory: [RoutePoint] = [],
        totalDistanceMeters: Double = 0,
        currentSessionDistanceMeters: Double = 0,
        exploredAreaSquareMeters: Double = 0,
        referenceAreaSquareMeters: Double = ExplorerProgress.defaultReferenceAreaSquareMeters,
        unlockedLandmarks: [String: UnlockedLandmarkRecord] = [:],
        earnedMedals: [String: EarnedMedalRecord] = [:],
        certificates: [Certificate] = [],
        wishlistLandmarkIDs: Set<String> = [],
        nextCertificateSequence: Int = 1,
        lastUpdatedAt: Date = Date()
    ) {
        self.explorerName = explorerName
        self.exploredCells = exploredCells
        self.routeHistory = routeHistory
        self.totalDistanceMeters = totalDistanceMeters
        self.currentSessionDistanceMeters = currentSessionDistanceMeters
        self.exploredAreaSquareMeters = exploredAreaSquareMeters
        self.referenceAreaSquareMeters = max(1.0, referenceAreaSquareMeters)
        self.unlockedLandmarks = unlockedLandmarks
        self.earnedMedals = earnedMedals
        self.certificates = certificates
        self.wishlistLandmarkIDs = wishlistLandmarkIDs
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

    // MARK: - Codable (encodes exploredCells as a compact array for deterministic JSON)

    private enum CodingKeys: String, CodingKey {
        case explorerName
        case exploredCells
        case routeHistory
        case totalDistanceMeters
        case currentSessionDistanceMeters
        case exploredAreaSquareMeters
        case referenceAreaSquareMeters
        case unlockedLandmarks
        case earnedMedals
        case certificates
        case wishlistLandmarkIDs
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
        self.currentSessionDistanceMeters = try container.decode(Double.self, forKey: .currentSessionDistanceMeters)
        self.exploredAreaSquareMeters = try container.decode(Double.self, forKey: .exploredAreaSquareMeters)
        self.referenceAreaSquareMeters = max(1.0, try container.decodeIfPresent(Double.self, forKey: .referenceAreaSquareMeters) ?? Self.defaultReferenceAreaSquareMeters)
        self.unlockedLandmarks = try container.decode([String: UnlockedLandmarkRecord].self, forKey: .unlockedLandmarks)
        self.earnedMedals = try container.decode([String: EarnedMedalRecord].self, forKey: .earnedMedals)
        self.certificates = try container.decode([Certificate].self, forKey: .certificates)
        self.wishlistLandmarkIDs = try container.decodeIfPresent(Set<String>.self, forKey: .wishlistLandmarkIDs) ?? []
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
        try container.encode(currentSessionDistanceMeters, forKey: .currentSessionDistanceMeters)
        try container.encode(exploredAreaSquareMeters, forKey: .exploredAreaSquareMeters)
        try container.encode(referenceAreaSquareMeters, forKey: .referenceAreaSquareMeters)
        try container.encode(unlockedLandmarks, forKey: .unlockedLandmarks)
        try container.encode(earnedMedals, forKey: .earnedMedals)
        try container.encode(certificates, forKey: .certificates)
        try container.encode(Array(wishlistLandmarkIDs).sorted(), forKey: .wishlistLandmarkIDs)
        try container.encode(nextCertificateSequence, forKey: .nextCertificateSequence)
        try container.encode(lastUpdatedAt, forKey: .lastUpdatedAt)
    }
}
