import CoreLocation
import Foundation
import MapKit
import MistCore

/// A closed inclusive grid index range within a Web Mercator zoom level, used for frustum culling.
public struct TileGridBounds: Sendable, Hashable {
    public let zoom: Int
    public let xRange: ClosedRange<Int>
    public let yRange: ClosedRange<Int>

    public init(zoom: Int, xRange: ClosedRange<Int>, yRange: ClosedRange<Int>) {
        self.zoom = zoom
        self.xRange = xRange
        self.yRange = yRange
    }

    /// Returns `true` if `key` lies within these grid bounds at the matching zoom level.
    public func contains(_ key: FogTileKey) -> Bool {
        key.zoom == zoom && xRange.contains(key.x) && yRange.contains(key.y)
    }

    /// Total number of grid cells inside this rectangular bounds.
    public var tileCount: Int {
        xRange.count * yRange.count
    }
}

/// Bidirectional coordinate and Web Mercator grid converter aligning `MistCore` with `MapKit` and `CoreLocation`.
public enum CoordinateConverter {

    // MARK: - GeoCoordinate <-> CLLocationCoordinate2D

    /// Converts a `MistCore.GeoCoordinate` to `CLLocationCoordinate2D`.
    public static func toCLCoordinate(_ coordinate: GeoCoordinate) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    /// Converts a `CLLocationCoordinate2D` to `MistCore.GeoCoordinate`.
    public static func toGeoCoordinate(_ coordinate: CLLocationCoordinate2D) -> GeoCoordinate {
        GeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    // MARK: - GeoCoordinate / CLLocationCoordinate2D <-> MKMapPoint

    /// Converts a `GeoCoordinate` directly to `MKMapPoint` using normalized Web Mercator coordinates
    /// so map geometry stays 100% aligned with `MistCore.WebMercatorProjection`.
    public static func toMKMapPoint(_ coordinate: GeoCoordinate) -> MKMapPoint {
        let normalized = WebMercatorProjection.normalizedPoint(for: coordinate)
        return mapPoint(fromNormalizedX: normalized.x, y: normalized.y)
    }

    /// Converts an `MKMapPoint` back to `MistCore.GeoCoordinate`.
    public static func toGeoCoordinate(_ mapPoint: MKMapPoint) -> GeoCoordinate {
        let normalized = normalizedPoint(from: mapPoint)
        return WebMercatorProjection.coordinate(fromNormalizedX: normalized.x, y: normalized.y)
    }

    /// Converts a `CLLocationCoordinate2D` to `MKMapPoint`.
    public static func toMKMapPoint(_ coordinate: CLLocationCoordinate2D) -> MKMapPoint {
        toMKMapPoint(toGeoCoordinate(coordinate))
    }

    // MARK: - MKMapPoint <-> Normalized Web Mercator [0, 1]

    /// Converts an `MKMapPoint` to normalized Web Mercator coordinates `(x, y)` in `[0, 1]`.
    public static func normalizedPoint(from mapPoint: MKMapPoint) -> (x: Double, y: Double) {
        let worldWidth = MKMapSize.world.width
        let worldHeight = MKMapSize.world.height
        let wrappedX = ((mapPoint.x.truncatingRemainder(dividingBy: worldWidth)) + worldWidth)
            .truncatingRemainder(dividingBy: worldWidth)
        let clampedY = min(worldHeight, max(0.0, mapPoint.y))
        return (
            x: wrappedX / worldWidth,
            y: clampedY / worldHeight
        )
    }

    /// Converts normalized Web Mercator coordinates `(x, y)` in `[0, 1]` to `MKMapPoint`.
    public static func mapPoint(fromNormalizedX x: Double, y: Double) -> MKMapPoint {
        let clampedX = min(1.0, max(0.0, x))
        let clampedY = min(1.0, max(0.0, y))
        return MKMapPoint(
            x: clampedX * MKMapSize.world.width,
            y: clampedY * MKMapSize.world.height
        )
    }

    // MARK: - FogTileKey <-> MapKit Geometry

    /// Returns the `FogTileKey` containing `mapPoint` at the given `zoom` level.
    public static func tileKey(
        for mapPoint: MKMapPoint,
        zoom: Int = WebMercatorProjection.defaultZoom
    ) -> FogTileKey {
        let normalized = normalizedPoint(from: mapPoint)
        let gridSize = Double(1 << zoom)
        let maxIndex = (1 << zoom) - 1
        let tx = min(maxIndex, max(0, Int(floor(normalized.x * gridSize))))
        let ty = min(maxIndex, max(0, Int(floor(normalized.y * gridSize))))
        return FogTileKey(zoom: zoom, x: tx, y: ty)
    }

    /// Returns the `FogTileKey` containing `coordinate` at the given `zoom` level.
    public static func tileKey(
        for coordinate: CLLocationCoordinate2D,
        zoom: Int = WebMercatorProjection.defaultZoom
    ) -> FogTileKey {
        WebMercatorProjection.tileKey(for: toGeoCoordinate(coordinate), zoom: zoom)
    }

    /// Returns the exact `MKMapRect` covered by `tileKey` in MapKit world coordinates.
    public static func mapRect(for tileKey: FogTileKey) -> MKMapRect {
        let bounds = WebMercatorProjection.normalizedBounds(of: tileKey)
        let worldWidth = MKMapSize.world.width
        let worldHeight = MKMapSize.world.height
        let minX = bounds.minX * worldWidth
        let maxX = bounds.maxX * worldWidth
        let minY = bounds.minY * worldHeight
        let maxY = bounds.maxY * worldHeight
        return MKMapRect(
            x: minX,
            y: minY,
            width: maxX - minX,
            height: maxY - minY
        )
    }

    /// Returns the center `MKMapPoint` of `tileKey`.
    public static func centerMapPoint(of tileKey: FogTileKey) -> MKMapPoint {
        let bounds = WebMercatorProjection.normalizedBounds(of: tileKey)
        return mapPoint(
            fromNormalizedX: (bounds.minX + bounds.maxX) * 0.5,
            y: (bounds.minY + bounds.maxY) * 0.5
        )
    }

    /// Converts a `GeoBoundingBox` into an `MKMapRect`.
    public static func mapRect(for boundingBox: GeoBoundingBox) -> MKMapRect {
        let northWest = toMKMapPoint(GeoCoordinate(latitude: boundingBox.maxLatitude, longitude: boundingBox.minLongitude))
        let southEast = toMKMapPoint(GeoCoordinate(latitude: boundingBox.minLatitude, longitude: boundingBox.maxLongitude))
        let minX = min(northWest.x, southEast.x)
        let minY = min(northWest.y, southEast.y)
        let width = max(0, abs(southEast.x - northWest.x))
        let height = max(0, abs(southEast.y - northWest.y))
        return MKMapRect(x: minX, y: minY, width: width, height: height)
    }

    /// Converts an `MKMapRect` into a `GeoBoundingBox`.
    public static func boundingBox(for mapRect: MKMapRect) -> GeoBoundingBox {
        let nw = toGeoCoordinate(MKMapPoint(x: mapRect.minX, y: mapRect.minY))
        let se = toGeoCoordinate(MKMapPoint(x: mapRect.maxX, y: mapRect.maxY))
        return GeoBoundingBox(
            minLatitude: min(nw.latitude, se.latitude),
            maxLatitude: max(nw.latitude, se.latitude),
            minLongitude: nw.longitude,
            maxLongitude: se.longitude
        )
    }

    /// Returns an `MKMapRect` centered at `coordinate` expanded by `radiusMeters` in each cardinal direction.
    public static func mapRect(around coordinate: GeoCoordinate, radiusMeters: Double) -> MKMapRect {
        let center = toMKMapPoint(coordinate)
        let pointsPerMeter = MKMapPointsPerMeterAtLatitude(coordinate.latitude)
        let deltaPoints = max(1.0, radiusMeters) * pointsPerMeter
        return MKMapRect(
            x: center.x - deltaPoints,
            y: center.y - deltaPoints,
            width: deltaPoints * 2.0,
            height: deltaPoints * 2.0
        )
    }

    /// Converts a ground distance in meters at `latitude` to `MKMapPoint` units.
    public static func mapPoints(forMeters meters: Double, atLatitude latitude: Double) -> Double {
        max(0.0, meters) * MKMapPointsPerMeterAtLatitude(latitude)
    }

    // MARK: - Frustum Culling (MKMapRect -> Visible Tile Grid Bounds)

    /// Computes visible `TileGridBounds` for `mapRect` at `zoom` (returning two intervals if spanning the 180th meridian).
    public static func visibleTileBounds(
        for mapRect: MKMapRect,
        zoom: Int = WebMercatorProjection.defaultZoom,
        paddingTiles: Int = 1
    ) -> [TileGridBounds] {
        guard !mapRect.isNull, !mapRect.isEmpty else { return [] }

        let worldWidth = MKMapSize.world.width
        let worldHeight = MKMapSize.world.height
        let gridSize = Double(1 << zoom)
        let maxIndex = (1 << zoom) - 1
        let pad = max(0, paddingTiles)

        let minYNorm = min(1.0 - Double.ulpOfOne, max(0.0, mapRect.minY / worldHeight))
        let maxYNorm = min(1.0 - Double.ulpOfOne, max(0.0, mapRect.maxY / worldHeight))
        let yStart = max(0, Int(floor(minYNorm * gridSize)) - pad)
        let yEnd = min(maxIndex, Int(floor(maxYNorm * gridSize)) + pad)
        guard yStart <= yEnd else { return [] }
        let yRange = yStart...yEnd

        if mapRect.width >= worldWidth {
            return [TileGridBounds(zoom: zoom, xRange: 0...maxIndex, yRange: yRange)]
        }

        if mapRect.spans180thMeridian {
            let leftMinNorm = min(1.0 - Double.ulpOfOne, max(0.0, mapRect.minX / worldWidth))
            let leftStart = max(0, Int(floor(leftMinNorm * gridSize)) - pad)
            let rightMaxNorm = min(1.0 - Double.ulpOfOne, max(0.0, (mapRect.maxX - worldWidth) / worldWidth))
            let rightEnd = min(maxIndex, Int(floor(rightMaxNorm * gridSize)) + pad)

            var results: [TileGridBounds] = []
            if leftStart <= maxIndex {
                results.append(TileGridBounds(zoom: zoom, xRange: leftStart...maxIndex, yRange: yRange))
            }
            if 0 <= rightEnd {
                results.append(TileGridBounds(zoom: zoom, xRange: 0...rightEnd, yRange: yRange))
            }
            return results
        } else {
            let minXNorm = min(1.0 - Double.ulpOfOne, max(0.0, mapRect.minX / worldWidth))
            let maxXNorm = min(1.0 - Double.ulpOfOne, max(0.0, mapRect.maxX / worldWidth))
            let xStart = max(0, Int(floor(minXNorm * gridSize)) - pad)
            let xEnd = min(maxIndex, Int(floor(maxXNorm * gridSize)) + pad)
            guard xStart <= xEnd else { return [] }
            return [TileGridBounds(zoom: zoom, xRange: xStart...xEnd, yRange: yRange)]
        }
    }

    /// Filters `tiles` to only those intersecting `mapRect` (plus optional tile padding) for fast rendering.
    public static func filterVisibleTiles<S: Sequence>(
        _ tiles: S,
        in mapRect: MKMapRect,
        zoom: Int = WebMercatorProjection.defaultZoom,
        paddingTiles: Int = 2
    ) -> [FogTileKey] where S.Element == FogTileKey {
        let boundsList = visibleTileBounds(for: mapRect, zoom: zoom, paddingTiles: paddingTiles)
        guard !boundsList.isEmpty else { return [] }
        return tiles.filter { key in
            boundsList.contains { $0.contains(key) }
        }
    }

    // MARK: - Formatting Helpers

    /// Formats a `GeoCoordinate` as decimal degrees, e.g. `25.04765°N 121.51115°E`.
    public static func formatDecimal(_ coordinate: GeoCoordinate, precision: Int = 5) -> String {
        let clampedPrecision = min(8, max(1, precision))
        let latDir = coordinate.latitude >= 0 ? "N" : "S"
        let lonDir = coordinate.longitude >= 0 ? "E" : "W"
        let format = "%.\(clampedPrecision)f°%@ %.\(clampedPrecision)f°%@"
        return String(
            format: format,
            abs(coordinate.latitude),
            latDir,
            abs(coordinate.longitude),
            lonDir
        )
    }

    /// Formats a `GeoCoordinate` into Degrees-Minutes-Seconds (DMS), e.g. `25°02'51.5"N 121°30'40.1"E`.
    public static func formatDMS(_ coordinate: GeoCoordinate) -> String {
        let latString = formatSingleDMS(coordinate.latitude, positiveHemisphere: "N", negativeHemisphere: "S")
        let lonString = formatSingleDMS(coordinate.longitude, positiveHemisphere: "E", negativeHemisphere: "W")
        return "\(latString) \(lonString)"
    }

    private static func formatSingleDMS(
        _ value: Double,
        positiveHemisphere: String,
        negativeHemisphere: String
    ) -> String {
        let hemisphere = value >= 0 ? positiveHemisphere : negativeHemisphere
        let absValue = abs(value)
        let degrees = Int(floor(absValue))
        let minutesFull = (absValue - Double(degrees)) * 60.0
        let minutes = Int(floor(minutesFull))
        let seconds = (minutesFull - Double(minutes)) * 60.0
        return String(format: "%d°%02d'%04.1f\"%@", degrees, minutes, seconds, hemisphere)
    }

    /// Formats a distance in meters into compact metric text (`320 m` or `1.45 km`).
    public static func formatDistance(_ meters: Double) -> String {
        let safeMeters = max(0, meters)
        if safeMeters < 1_000 {
            return "\(Int(round(safeMeters))) m"
        }
        return String(format: "%.2f km", safeMeters / 1_000.0)
    }

    /// Formats running/walking pace in seconds per kilometer (`5'42" /km`), or `--'--" /km` when unavailable.
    public static func formatPace(secondsPerKilometer: Double?) -> String {
        guard let pace = secondsPerKilometer, pace.isFinite, pace > 0, pace < 3600 else {
            return "--'--\" /km"
        }
        let totalSeconds = Int(round(pace))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d'%02d\" /km", minutes, seconds)
    }

    // MARK: - WGS-84 <-> GCJ-02 Coordinate Datum Conversion

    /// Coordinate datum handling mode for cross-region exploration.
    public enum DatumConversionMode: String, CaseIterable, Identifiable, Sendable {
        /// Standard international WGS-84 (no offset applied).
        case wgs84
        /// Automatically detects Mainland China GCJ-02 region (excluding Taiwan/HK/Macau).
        case autoRegional
        /// Always applies GCJ-02 <-> WGS-84 conversion regardless of bounding region.
        case alwaysGCJ02

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .wgs84: return "WGS-84 國際標準"
            case .autoRegional: return "自動偵測（中國大陸校正）"
            case .alwaysGCJ02: return "強制 GCJ-02 校正"
            }
        }
    }

    private static let gcjSemiMajorAxis: Double = 6_378_245.0
    private static let gcjEccentricitySquared: Double = 0.00669342162296594323

    /// Returns `true` when `coordinate` falls inside the Mainland China GCJ-02 bounding region
    /// while explicitly excluding Taiwan, Hong Kong, and Macau (which use WGS-84).
    public static func isInMainlandChinaGCJ02Region(_ coordinate: GeoCoordinate) -> Bool {
        let lat = coordinate.latitude
        let lon = coordinate.longitude

        guard lon >= 72.004 && lon <= 137.8347 && lat >= 0.8293 && lat <= 55.8271 else {
            return false
        }
        // Exclude Taiwan (WGS-84)
        if lat >= 21.5 && lat <= 25.6 && lon >= 119.3 && lon <= 122.5 {
            return false
        }
        // Exclude Hong Kong & Macau (WGS-84)
        if lat >= 22.10 && lat <= 22.56 && lon >= 113.50 && lon <= 114.45 {
            return false
        }
        return true
    }

    /// Converts a WGS-84 `GeoCoordinate` to GCJ-02 (Mars coordinates).
    public static func wgs84ToGCJ02(
        _ coordinate: GeoCoordinate,
        mode: DatumConversionMode = .autoRegional
    ) -> GeoCoordinate {
        switch mode {
        case .wgs84:
            return coordinate
        case .autoRegional:
            guard isInMainlandChinaGCJ02Region(coordinate) else { return coordinate }
        case .alwaysGCJ02:
            break
        }
        let delta = gcjOffset(for: coordinate)
        return GeoCoordinate(
            latitude: coordinate.latitude + delta.dLat,
            longitude: coordinate.longitude + delta.dLon
        )
    }

    /// Converts a GCJ-02 `GeoCoordinate` back to WGS-84 using iterative refinement (< 1 mm accuracy).
    public static func gcj02ToWGS84(
        _ coordinate: GeoCoordinate,
        mode: DatumConversionMode = .autoRegional
    ) -> GeoCoordinate {
        switch mode {
        case .wgs84:
            return coordinate
        case .autoRegional:
            guard isInMainlandChinaGCJ02Region(coordinate) else { return coordinate }
        case .alwaysGCJ02:
            break
        }

        var estimate = coordinate
        for _ in 0..<3 {
            let projected = wgs84ToGCJ02(estimate, mode: .alwaysGCJ02)
            let latError = projected.latitude - coordinate.latitude
            let lonError = projected.longitude - coordinate.longitude
            estimate = GeoCoordinate(
                latitude: estimate.latitude - latError,
                longitude: estimate.longitude - lonError
            )
        }
        return estimate
    }

    private static func gcjOffset(for coordinate: GeoCoordinate) -> (dLat: Double, dLon: Double) {
        let x = coordinate.longitude - 105.0
        let y = coordinate.latitude - 35.0

        var dLat = transformGCJLat(x: x, y: y)
        var dLon = transformGCJLon(x: x, y: y)

        let radLat = coordinate.latitude / 180.0 * .pi
        var magic = sin(radLat)
        magic = 1.0 - gcjEccentricitySquared * magic * magic
        let sqrtMagic = sqrt(magic)

        dLat = (dLat * 180.0) / ((gcjSemiMajorAxis * (1.0 - gcjEccentricitySquared)) / (magic * sqrtMagic) * .pi)
        dLon = (dLon * 180.0) / (gcjSemiMajorAxis / sqrtMagic * cos(radLat) * .pi)
        return (dLat, dLon)
    }

    private static func transformGCJLat(x: Double, y: Double) -> Double {
        var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(y * .pi) + 40.0 * sin(y / 3.0 * .pi)) * 2.0 / 3.0
        ret += (160.0 * sin(y / 12.0 * .pi) + 320.0 * sin(y * .pi / 30.0)) * 2.0 / 3.0
        return ret
    }

    private static func transformGCJLon(x: Double, y: Double) -> Double {
        var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(x * .pi) + 40.0 * sin(x / 3.0 * .pi)) * 2.0 / 3.0
        ret += (150.0 * sin(x / 12.0 * .pi) + 300.0 * sin(x / 30.0 * .pi)) * 2.0 / 3.0
        return ret
    }
}

// MARK: - Convenience Extensions

public extension GeoCoordinate {
    /// Converts this `GeoCoordinate` to MapKit's `CLLocationCoordinate2D`.
    var clLocationCoordinate: CLLocationCoordinate2D {
        CoordinateConverter.toCLCoordinate(self)
    }

    /// Converts this `GeoCoordinate` to an `MKMapPoint`.
    var mkMapPoint: MKMapPoint {
        CoordinateConverter.toMKMapPoint(self)
    }

    /// Degrees-Minutes-Seconds formatted representation.
    var formattedDMS: String {
        CoordinateConverter.formatDMS(self)
    }
}

public extension CLLocationCoordinate2D {
    /// Converts this `CLLocationCoordinate2D` to `MistCore.GeoCoordinate`.
    var geoCoordinate: GeoCoordinate {
        CoordinateConverter.toGeoCoordinate(self)
    }
}
