import Foundation

/// Compact explorer snapshot shared with home-screen / lock-screen widgets and quick preview cards.
public struct WidgetSnapshot: Sendable, Codable, Hashable {
    public let explorerName: String
    public let exploredPercentage: Double
    public let exploredAreaSquareMeters: Double
    public let unlockedLandmarkCount: Int
    public let totalLandmarkCount: Int
    public let visitedCountryCount: Int
    public let visitedCityCount: Int
    public let taiwanCityCount: Int
    public let nearestLockedName: String?
    public let nearestLockedDistanceMeters: Double?
    public let updatedAt: Date

    public init(
        explorerName: String,
        exploredPercentage: Double,
        exploredAreaSquareMeters: Double,
        unlockedLandmarkCount: Int,
        totalLandmarkCount: Int,
        visitedCountryCount: Int,
        visitedCityCount: Int,
        taiwanCityCount: Int,
        nearestLockedName: String? = nil,
        nearestLockedDistanceMeters: Double? = nil,
        updatedAt: Date = Date()
    ) {
        self.explorerName = explorerName
        self.exploredPercentage = exploredPercentage
        self.exploredAreaSquareMeters = exploredAreaSquareMeters
        self.unlockedLandmarkCount = unlockedLandmarkCount
        self.totalLandmarkCount = totalLandmarkCount
        self.visitedCountryCount = visitedCountryCount
        self.visitedCityCount = visitedCityCount
        self.taiwanCityCount = taiwanCityCount
        self.nearestLockedName = nearestLockedName
        self.nearestLockedDistanceMeters = nearestLockedDistanceMeters
        self.updatedAt = updatedAt
    }
}

/// Builds and persists `WidgetSnapshot` JSON into an App Group container (or local fallback directory).
public enum WidgetSnapshotStore {
    public static let defaultAppGroupID = "group.com.mistoferas.app"
    public static let defaultFileName = "widget_snapshot.json"

    public static func makeSnapshot(
        from progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all,
        currentCoordinate: GeoCoordinate? = nil,
        updatedAt: Date = Date()
    ) -> WidgetSnapshot {
        var nearestName: String?
        var nearestDistance: Double?

        if let currentCoordinate {
            let spatialIndex = LandmarkSpatialIndex.resolved(for: landmarks)
            let excluded = Set(progress.unlockedLandmarks.keys)
            if let hit = spatialIndex.nearestLandmark(
                to: currentCoordinate,
                maxSearchRadiusMeters: 25_000,
                excluding: excluded
            ) {
                nearestName = hit.landmark.name
                nearestDistance = hit.distanceMeters
            }
        }

        return WidgetSnapshot(
            explorerName: progress.explorerName,
            exploredPercentage: progress.exploredPercentage,
            exploredAreaSquareMeters: progress.exploredAreaSquareMeters,
            unlockedLandmarkCount: progress.unlockedLandmarks.count,
            totalLandmarkCount: landmarks.count,
            visitedCountryCount: progress.visitedCountryCount,
            visitedCityCount: progress.visitedCityCount,
            taiwanCityCount: progress.taiwanVisitedCityCount,
            nearestLockedName: nearestName,
            nearestLockedDistanceMeters: nearestDistance,
            updatedAt: updatedAt
        )
    }

    public static func sharedFileURL(
        appGroupID: String = defaultAppGroupID,
        fileName: String = defaultFileName
    ) -> URL {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return groupURL.appendingPathComponent(fileName)
        }
        let fallbackBase = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return fallbackBase
            .appendingPathComponent("MistOfEras", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    public static func save(_ snapshot: WidgetSnapshot, to url: URL? = nil) throws {
        let targetURL = url ?? sharedFileURL()
        let directory = targetURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)
        try data.write(to: targetURL, options: [.atomic])
    }

    public static func load(from url: URL? = nil) -> WidgetSnapshot? {
        let targetURL = url ?? sharedFileURL()
        guard let data = try? Data(contentsOf: targetURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }
}
