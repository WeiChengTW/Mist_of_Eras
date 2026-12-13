import Foundation

/// A Web Mercator grid tile index `(zoom, x, y)` where `x` increases eastward `[0, 2^zoom)`
/// and `y` increases southward `[0, 2^zoom)` matching standard Web Mercator and `MKMapPoint`.
public struct FogTileKey: Sendable, Codable, Hashable {
    public let zoom: Int
    public let x: Int
    public let y: Int

    public init(zoom: Int, x: Int, y: Int) {
        self.zoom = zoom
        self.x = x
        self.y = y
    }

    /// Geographic center coordinate of this grid cell.
    public var centerCoordinate: GeoCoordinate {
        WebMercatorProjection.centerCoordinate(of: self)
    }

    /// Geographic bounding box of this grid cell.
    public var boundingBox: GeoBoundingBox {
        WebMercatorProjection.boundingBox(of: self)
    }

    /// Approximate ground area in square meters for this grid cell at its latitude.
    public var groundAreaSquareMeters: Double {
        WebMercatorProjection.cellAreaSquareMeters(for: self)
    }
}

/// Web Mercator (EPSG:3857) projection and grid utilities shared across core logic and map rendering.
///
/// Normalized coordinates `(x, y)` lie in `[0, 1]`, with `(0, 0)` at the northwest corner
/// `(+85.05112878°, -180°)` and `(1, 1)` at the southeast corner `(-85.05112878°, +180°)`.
/// This matches Apple's `MKMapPoint` divided by `MKMapSizeWorld`.
public enum WebMercatorProjection {
    public static let maxLatitude: Double = 85.05112877980659
    public static let earthRadiusMeters: Double = 6_378_137.0
    public static let earthEquatorialCircumferenceMeters: Double = 2.0 * .pi * earthRadiusMeters

    /// Default zoom level `21` yields ~19.1 m cells at the equator and ~17.3 m cells in Taipei.
    public static let defaultZoom: Int = 21

    /// Clamps latitude to Web Mercator's valid range.
    public static func clampLatitude(_ latitude: Double) -> Double {
        min(maxLatitude, max(-maxLatitude, latitude))
    }

    /// Wraps longitude into `[-180, 180)`.
    public static func normalizeLongitude(_ longitude: Double) -> Double {
        let wrapped = ((longitude + 180.0).truncatingRemainder(dividingBy: 360.0) + 360.0)
            .truncatingRemainder(dividingBy: 360.0) - 180.0
        return wrapped
    }

    /// Converts a `GeoCoordinate` to normalized Web Mercator coordinates in `[0, 1)`.
    public static func normalizedPoint(for coordinate: GeoCoordinate) -> (x: Double, y: Double) {
        let lon = normalizeLongitude(coordinate.longitude)
        let lat = clampLatitude(coordinate.latitude)
        let latRad = lat * .pi / 180.0

        let nx = (lon + 180.0) / 360.0
        let mercN = log(tan(latRad) + 1.0 / cos(latRad))
        let ny = (1.0 - mercN / .pi) / 2.0

        return (
            x: min(1.0 - Double.ulpOfOne, max(0.0, nx)),
            y: min(1.0 - Double.ulpOfOne, max(0.0, ny))
        )
    }

    /// Converts normalized Web Mercator coordinates `(x, y)` in `[0, 1]` back to `GeoCoordinate`.
    public static func coordinate(fromNormalizedX x: Double, y: Double) -> GeoCoordinate {
        let clampedX = min(1.0, max(0.0, x))
        let clampedY = min(1.0, max(0.0, y))

        let lon = clampedX * 360.0 - 180.0
        let n = .pi * (1.0 - 2.0 * clampedY)
        let lat = atan(sinh(n)) * 180.0 / .pi
        return GeoCoordinate(latitude: lat, longitude: lon)
    }

    /// Returns the `FogTileKey` containing `coordinate` at the given `zoom` level.
    public static func tileKey(for coordinate: GeoCoordinate, zoom: Int = defaultZoom) -> FogTileKey {
        let gridSize = Double(1 << zoom)
        let point = normalizedPoint(for: coordinate)
        let maxIndex = (1 << zoom) - 1
        let tx = min(maxIndex, max(0, Int(floor(point.x * gridSize))))
        let ty = min(maxIndex, max(0, Int(floor(point.y * gridSize))))
        return FogTileKey(zoom: zoom, x: tx, y: ty)
    }

    /// Returns the normalized `(minX, maxX, minY, maxY)` rectangle of `key` in `[0, 1]`.
    public static func normalizedBounds(of key: FogTileKey) -> (minX: Double, maxX: Double, minY: Double, maxY: Double) {
        let gridSize = Double(1 << key.zoom)
        let minX = Double(key.x) / gridSize
        let maxX = Double(key.x + 1) / gridSize
        let minY = Double(key.y) / gridSize
        let maxY = Double(key.y + 1) / gridSize
        return (minX, maxX, minY, maxY)
    }

    /// Returns the geographic center coordinate of `key`.
    public static func centerCoordinate(of key: FogTileKey) -> GeoCoordinate {
        let gridSize = Double(1 << key.zoom)
        let centerX = (Double(key.x) + 0.5) / gridSize
        let centerY = (Double(key.y) + 0.5) / gridSize
        return coordinate(fromNormalizedX: centerX, y: centerY)
    }

    /// Returns the geographic bounding box of `key`.
    public static func boundingBox(of key: FogTileKey) -> GeoBoundingBox {
        let bounds = normalizedBounds(of: key)
        let northWest = coordinate(fromNormalizedX: bounds.minX, y: bounds.minY)
        let southEast = coordinate(fromNormalizedX: bounds.maxX, y: bounds.maxY)
        return GeoBoundingBox(
            minLatitude: southEast.latitude,
            maxLatitude: northWest.latitude,
            minLongitude: northWest.longitude,
            maxLongitude: southEast.longitude
        )
    }

    /// Approximate ground side length (meters) of one grid cell at `latitude` and `zoom`.
    public static func cellSideMeters(atLatitude latitude: Double, zoom: Int = defaultZoom) -> Double {
        let clampedLat = clampLatitude(latitude)
        let cosLat = max(0.01, cos(clampedLat * .pi / 180.0))
        let equatorialTileSpan = earthEquatorialCircumferenceMeters / Double(1 << zoom)
        return equatorialTileSpan * cosLat
    }

    /// Approximate ground area (square meters) of `key`.
    public static func cellAreaSquareMeters(for key: FogTileKey) -> Double {
        let center = centerCoordinate(of: key)
        let side = cellSideMeters(atLatitude: center.latitude, zoom: key.zoom)
        return side * side
    }

    /// Returns the inclusive tile index range `(minX...maxX, minY...maxY)` covering a bounding box.
    public static func tileRange(for boundingBox: GeoBoundingBox, zoom: Int = defaultZoom) -> (xRange: ClosedRange<Int>, yRange: ClosedRange<Int>) {
        let northWest = GeoCoordinate(latitude: boundingBox.maxLatitude, longitude: boundingBox.minLongitude)
        let southEast = GeoCoordinate(latitude: boundingBox.minLatitude, longitude: boundingBox.maxLongitude)
        let nwKey = tileKey(for: northWest, zoom: zoom)
        let seKey = tileKey(for: southEast, zoom: zoom)
        let minX = min(nwKey.x, seKey.x)
        let maxX = max(nwKey.x, seKey.x)
        let minY = min(nwKey.y, seKey.y)
        let maxY = max(nwKey.y, seKey.y)
        return (minX...maxX, minY...maxY)
    }
}

/// Qualitative familiarity tier derived from how many separate times an explorer visited a fog cell.
public enum VisitDepthLevel: Int, Sendable, Codable, Hashable, CaseIterable, Comparable {
    case firstVisit = 1
    case familiar = 2
    case wellTrodden = 3
    case legendaryRegular = 4

    public init(visitCount: Int) {
        switch visitCount {
        case ...1: self = .firstVisit
        case 2...3: self = .familiar
        case 4...7: self = .wellTrodden
        default: self = .legendaryRegular
        }
    }

    public static func < (lhs: VisitDepthLevel, rhs: VisitDepthLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var displayName: String {
        switch self {
        case .firstVisit: return "初探"
        case .familiar: return "熟悉"
        case .wellTrodden: return "熟門熟路"
        case .legendaryRegular: return "傳奇常客"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var intensityNormalized: Double {
        switch self {
        case .firstVisit: return 0.25
        case .familiar: return 0.50
        case .wellTrodden: return 0.75
        case .legendaryRegular: return 1.0
        }
    }
}

/// Exploration record for a single fog grid cell.
public struct ExploredCell: Sendable, Codable, Hashable {
    public let key: FogTileKey
    public let firstExploredAt: Date
    public var visitCount: Int
    public var lastVisitedAt: Date

    public var depthLevel: VisitDepthLevel {
        VisitDepthLevel(visitCount: visitCount)
    }

    public init(
        key: FogTileKey,
        firstExploredAt: Date = Date(),
        visitCount: Int = 1,
        lastVisitedAt: Date? = nil
    ) {
        self.key = key
        self.firstExploredAt = firstExploredAt
        self.visitCount = max(1, visitCount)
        self.lastVisitedAt = lastVisitedAt ?? firstExploredAt
    }

    private enum CodingKeys: String, CodingKey {
        case key
        case firstExploredAt
        case visitCount
        case lastVisitedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.key = try container.decode(FogTileKey.self, forKey: .key)
        let first = try container.decode(Date.self, forKey: .firstExploredAt)
        self.firstExploredAt = first
        self.visitCount = max(1, try container.decode(Int.self, forKey: .visitCount))
        self.lastVisitedAt = try container.decodeIfPresent(Date.self, forKey: .lastVisitedAt) ?? first
    }
}

/// Summary of changes produced by processing one coordinate or path segment through `FogOfWarEngine`.
public struct FogRevealResult: Sendable, Hashable {
    public let newlyClearedCells: [FogTileKey]
    /// All cells created or whose `visitCount` increased during this step (for O(delta) map updates).
    public let updatedCells: [ExploredCell]
    public let addedDistanceMeters: Double
    public let addedAreaSquareMeters: Double
    public let newlyUnlockedLandmarks: [HistoricalLandmark]
    public let newlyEarnedMedals: [Medal]
    public let newlyIssuedCertificates: [Certificate]
    public let newlyDiscoveredPlaceOrigins: [PlaceNameOrigin]
    /// Non-nil when continuous exploration automatically closes and archives the prior journey segment.
    public let autoArchivedJourney: JourneyRecord?

    public var totalClearedInStep: Int {
        newlyClearedCells.count
    }

    public var hasNewDiscovery: Bool {
        !newlyUnlockedLandmarks.isEmpty ||
        !newlyEarnedMedals.isEmpty ||
        !newlyIssuedCertificates.isEmpty ||
        !newlyDiscoveredPlaceOrigins.isEmpty
    }

    public init(
        newlyClearedCells: [FogTileKey] = [],
        updatedCells: [ExploredCell] = [],
        addedDistanceMeters: Double = 0,
        addedAreaSquareMeters: Double = 0,
        newlyUnlockedLandmarks: [HistoricalLandmark] = [],
        newlyEarnedMedals: [Medal] = [],
        newlyIssuedCertificates: [Certificate] = [],
        newlyDiscoveredPlaceOrigins: [PlaceNameOrigin] = [],
        autoArchivedJourney: JourneyRecord? = nil
    ) {
        self.newlyClearedCells = newlyClearedCells
        self.updatedCells = updatedCells
        self.addedDistanceMeters = addedDistanceMeters
        self.addedAreaSquareMeters = addedAreaSquareMeters
        self.newlyUnlockedLandmarks = newlyUnlockedLandmarks
        self.newlyEarnedMedals = newlyEarnedMedals
        self.newlyIssuedCertificates = newlyIssuedCertificates
        self.newlyDiscoveredPlaceOrigins = newlyDiscoveredPlaceOrigins
        self.autoArchivedJourney = autoArchivedJourney
    }
}

/// Summary returned after erasing drifted fog cells and route points with the in-app eraser tool.
public struct FogEraseResult: Sendable, Hashable {
    public let erasedCellCount: Int
    public let erasedRoutePointCount: Int
    public let remainingExploredAreaSquareMeters: Double
    public let remainingDistanceMeters: Double
    public let canUndo: Bool

    public init(
        erasedCellCount: Int,
        erasedRoutePointCount: Int,
        remainingExploredAreaSquareMeters: Double,
        remainingDistanceMeters: Double,
        canUndo: Bool
    ) {
        self.erasedCellCount = erasedCellCount
        self.erasedRoutePointCount = erasedRoutePointCount
        self.remainingExploredAreaSquareMeters = remainingExploredAreaSquareMeters
        self.remainingDistanceMeters = remainingDistanceMeters
        self.canUndo = canUndo
    }
}

/// Ranked frequently-revisited location cluster or landmark area.
public struct RevisitHotspot: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let landmarkID: String?
    public let coordinate: GeoCoordinate
    public let totalVisitCount: Int
    public let cellCount: Int
    public let depthLevel: VisitDepthLevel

    public init(
        id: String,
        title: String,
        subtitle: String,
        landmarkID: String?,
        coordinate: GeoCoordinate,
        totalVisitCount: Int,
        cellCount: Int,
        depthLevel: VisitDepthLevel
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.landmarkID = landmarkID
        self.coordinate = coordinate
        self.totalVisitCount = totalVisitCount
        self.cellCount = cellCount
        self.depthLevel = depthLevel
    }

    public func localizedTitle(for lang: AppLanguage, landmarks: [HistoricalLandmark] = []) -> String {
        if lang.resolved == .traditionalChinese { return title }
        if let landmarkID {
            if let lm = landmarks.first(where: { $0.id == landmarkID }) {
                return lm.localizedName(for: lang)
            }
            if let copy = LandmarkLocalizationStore.shared.entry(for: landmarkID, language: lang),
               let n = copy.n, !n.isEmpty {
                return n
            }
        }
        return L10n.tr(title, lang: lang)
    }

    public func localizedSubtitle(for lang: AppLanguage, landmarks: [HistoricalLandmark] = []) -> String {
        if lang.resolved == .traditionalChinese { return subtitle }
        if let landmarkID, let lm = landmarks.first(where: { $0.id == landmarkID }) {
            let locRegion = L10n.tr(lm.region, lang: lang)
            return "\(locRegion) • \(lm.era.shortTitle(for: lang))"
        }
        return subtitle
    }
}
