import Foundation

/// A geographic coordinate in WGS-84 latitude and longitude degrees.
public struct GeoCoordinate: Sendable, Codable, Hashable {
    public static let earthMeanRadiusMeters: Double = 6_371_000.0

    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Computes the great-circle distance to `other` in meters using the Haversine formula.
    public func distance(to other: GeoCoordinate) -> Double {
        let lat1 = latitude * .pi / 180.0
        let lat2 = other.latitude * .pi / 180.0
        let dLat = (other.latitude - latitude) * .pi / 180.0
        let dLon = (other.longitude - longitude) * .pi / 180.0

        let sinHalfLat = sin(dLat / 2.0)
        let sinHalfLon = sin(dLon / 2.0)

        let a = sinHalfLat * sinHalfLat + cos(lat1) * cos(lat2) * sinHalfLon * sinHalfLon
        let clampedA = min(1.0, max(0.0, a))
        let c = 2.0 * atan2(sqrt(clampedA), sqrt(1.0 - clampedA))
        return Self.earthMeanRadiusMeters * c
    }

    /// Computes initial forward bearing from `self` to `other` in degrees [0, 360).
    public func bearing(to other: GeoCoordinate) -> Double {
        let lat1 = latitude * .pi / 180.0
        let lat2 = other.latitude * .pi / 180.0
        let dLon = (other.longitude - longitude) * .pi / 180.0

        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let radians = atan2(y, x)
        let degrees = radians * 180.0 / .pi
        return (degrees.truncatingRemainder(dividingBy: 360.0) + 360.0)
            .truncatingRemainder(dividingBy: 360.0)
    }

    /// Linearly interpolates latitude and longitude between `self` and `other`.
    public func interpolated(to other: GeoCoordinate, fraction: Double) -> GeoCoordinate {
        let t = min(1.0, max(0.0, fraction))
        return GeoCoordinate(
            latitude: latitude + (other.latitude - latitude) * t,
            longitude: longitude + (other.longitude - longitude) * t
        )
    }

    /// Returns a destination coordinate moved along a spherical Earth by `meters` at `bearingDegrees`.
    public func moved(byMeters meters: Double, bearingDegrees: Double) -> GeoCoordinate {
        guard meters != 0 else { return self }
        let angularDistance = meters / Self.earthMeanRadiusMeters
        let bearingRad = bearingDegrees * .pi / 180.0
        let lat1 = latitude * .pi / 180.0
        let lon1 = longitude * .pi / 180.0

        let sinLat2 = sin(lat1) * cos(angularDistance) + cos(lat1) * sin(angularDistance) * cos(bearingRad)
        let lat2 = asin(min(1.0, max(-1.0, sinLat2)))

        let y = sin(bearingRad) * sin(angularDistance) * cos(lat1)
        let x = cos(angularDistance) - sin(lat1) * sin(lat2)
        let lon2 = lon1 + atan2(y, x)

        var lonDeg = lon2 * 180.0 / .pi
        lonDeg = ((lonDeg + 540.0).truncatingRemainder(dividingBy: 360.0)) - 180.0

        return GeoCoordinate(
            latitude: lat2 * 180.0 / .pi,
            longitude: lonDeg
        )
    }

    /// Formats the coordinate into a compact human-readable degree string.
    public var formattedDecimal: String {
        let latDir = latitude >= 0 ? "N" : "S"
        let lonDir = longitude >= 0 ? "E" : "W"
        return String(format: "%.5f°%@ %.5f°%@", abs(latitude), latDir, abs(longitude), lonDir)
    }
}

/// An axis-aligned geographic bounding box.
public struct GeoBoundingBox: Sendable, Codable, Hashable {
    public var minLatitude: Double
    public var maxLatitude: Double
    public var minLongitude: Double
    public var maxLongitude: Double

    public init(minLatitude: Double, maxLatitude: Double, minLongitude: Double, maxLongitude: Double) {
        self.minLatitude = minLatitude
        self.maxLatitude = maxLatitude
        self.minLongitude = minLongitude
        self.maxLongitude = maxLongitude
    }

    public func contains(_ coordinate: GeoCoordinate) -> Bool {
        coordinate.latitude >= minLatitude &&
        coordinate.latitude <= maxLatitude &&
        coordinate.longitude >= minLongitude &&
        coordinate.longitude <= maxLongitude
    }

    public func intersects(_ other: GeoBoundingBox) -> Bool {
        !(other.maxLatitude < minLatitude ||
          other.minLatitude > maxLatitude ||
          other.maxLongitude < minLongitude ||
          other.minLongitude > maxLongitude)
    }
}

/// A recorded breadcrumb point along an explorer's route.
public struct RoutePoint: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let coordinate: GeoCoordinate
    public let timestamp: Date
    public let horizontalAccuracy: Double?
    /// True when this point begins a disconnected track segment (first point, after `markTrackBreak()`, or after a teleport jump).
    public let startsNewSegment: Bool
    /// Optional elevation above sea level in meters.
    public let altitudeMeters: Double?
    /// Optional instantaneous movement speed in meters per second.
    public let speedMetersPerSecond: Double?

    public init(
        id: UUID = UUID(),
        coordinate: GeoCoordinate,
        timestamp: Date = Date(),
        horizontalAccuracy: Double? = nil,
        startsNewSegment: Bool = false,
        altitudeMeters: Double? = nil,
        speedMetersPerSecond: Double? = nil
    ) {
        self.id = id
        self.coordinate = coordinate
        self.timestamp = timestamp
        self.horizontalAccuracy = horizontalAccuracy
        self.startsNewSegment = startsNewSegment
        self.altitudeMeters = altitudeMeters
        self.speedMetersPerSecond = speedMetersPerSecond
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case coordinate
        case timestamp
        case horizontalAccuracy
        case startsNewSegment
        case altitudeMeters
        case speedMetersPerSecond
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.coordinate = try container.decode(GeoCoordinate.self, forKey: .coordinate)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.horizontalAccuracy = try container.decodeIfPresent(Double.self, forKey: .horizontalAccuracy)
        self.startsNewSegment = try container.decodeIfPresent(Bool.self, forKey: .startsNewSegment) ?? false
        self.altitudeMeters = try container.decodeIfPresent(Double.self, forKey: .altitudeMeters)
        self.speedMetersPerSecond = try container.decodeIfPresent(Double.self, forKey: .speedMetersPerSecond)
    }
}
