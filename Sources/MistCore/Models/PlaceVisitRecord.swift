import Foundation

/// Administrative granularity of a visited geographic place.
public enum PlaceLevel: String, Sendable, Codable, Hashable, CaseIterable {
    case country
    case adminArea
    case city

    public var displayName: String {
        switch self {
        case .country: return "國家／地區"
        case .adminArea: return "一級行政區"
        case .city: return "城市／縣市"
        }
    }
}

/// Persistent footprint record for a visited country, administrative area, or city.
public struct PlaceVisitRecord: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let level: PlaceLevel
    public let countryCode: String
    public let name: String
    public let parentID: String?
    public var firstVisitedAt: Date
    public var lastVisitedAt: Date
    public var visitDays: Int
    public var visitDayKeys: Set<String>
    public var sampleCoordinate: GeoCoordinate

    public init(
        id: String,
        level: PlaceLevel,
        countryCode: String,
        name: String,
        parentID: String? = nil,
        firstVisitedAt: Date,
        lastVisitedAt: Date? = nil,
        visitDays: Int? = nil,
        visitDayKeys: Set<String> = [],
        sampleCoordinate: GeoCoordinate
    ) {
        self.id = id
        self.level = level
        self.countryCode = countryCode.uppercased()
        self.name = name
        self.parentID = parentID
        self.firstVisitedAt = firstVisitedAt
        self.lastVisitedAt = lastVisitedAt ?? firstVisitedAt
        self.visitDayKeys = visitDayKeys
        self.visitDays = max(1, visitDays ?? max(1, visitDayKeys.count))
        self.sampleCoordinate = sampleCoordinate
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case level
        case countryCode
        case name
        case parentID
        case firstVisitedAt
        case lastVisitedAt
        case visitDays
        case visitDayKeys
        case sampleCoordinate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.level = try container.decode(PlaceLevel.self, forKey: .level)
        self.countryCode = try container.decode(String.self, forKey: .countryCode)
        self.name = try container.decode(String.self, forKey: .name)
        self.parentID = try container.decodeIfPresent(String.self, forKey: .parentID)
        let first = try container.decode(Date.self, forKey: .firstVisitedAt)
        self.firstVisitedAt = first
        self.lastVisitedAt = try container.decodeIfPresent(Date.self, forKey: .lastVisitedAt) ?? first
        let keys = try container.decodeIfPresent(Set<String>.self, forKey: .visitDayKeys) ?? []
        self.visitDayKeys = keys
        let decodedDays = try container.decodeIfPresent(Int.self, forKey: .visitDays) ?? max(1, keys.count)
        self.visitDays = max(1, max(decodedDays, keys.count))
        self.sampleCoordinate = try container.decode(GeoCoordinate.self, forKey: .sampleCoordinate)
    }

    /// Canonical local calendar day key (`yyyy-MM-dd`) used to count distinct visit days.
    public static func dayKey(for date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    /// Merges another visit timestamp into this record, expanding date range and distinct day count.
    public mutating func recordVisit(at date: Date, coordinate: GeoCoordinate? = nil, timeZone: TimeZone = .current) {
        if date < firstVisitedAt {
            firstVisitedAt = date
        }
        if date > lastVisitedAt {
            lastVisitedAt = date
            if let coordinate {
                sampleCoordinate = coordinate
            }
        }
        let key = Self.dayKey(for: date, timeZone: timeZone)
        visitDayKeys.insert(key)
        visitDays = max(visitDays, visitDayKeys.count)
    }

    /// Canonical identifier builders.
    public static func countryID(isoCode: String) -> String {
        "country:\(isoCode.uppercased())"
    }

    public static func adminAreaID(isoCode: String, name: String) -> String {
        "admin:\(isoCode.uppercased()):\(name)"
    }

    public static func cityID(isoCode: String, name: String) -> String {
        "city:\(isoCode.uppercased()):\(name)"
    }
}

/// Coarse ~5 km geographic grid key (`0.045°` step) used to queue reverse-geocoding lookups sparingly.
public enum CoarsePlaceGrid {
    public static let stepDegrees: Double = 0.045

    /// Returns a deterministic string key for the ~5 km grid cell containing `coordinate`.
    public static func tileKey(for coordinate: GeoCoordinate) -> String {
        let latIdx = Int(floor(coordinate.latitude / stepDegrees))
        let lonIdx = Int(floor(coordinate.longitude / stepDegrees))
        return "5km_\(latIdx)_\(lonIdx)"
    }

    /// Returns the geographic center coordinate of a `5km_lat_lon` grid key.
    public static func centerCoordinate(for tileKey: String) -> GeoCoordinate? {
        let parts = tileKey.split(separator: "_")
        guard parts.count == 3,
              parts[0] == "5km",
              let latIdx = Int(parts[1]),
              let lonIdx = Int(parts[2]) else {
            return nil
        }
        return GeoCoordinate(
            latitude: (Double(latIdx) + 0.5) * stepDegrees,
            longitude: (Double(lonIdx) + 0.5) * stepDegrees
        )
    }
}
