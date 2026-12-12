import Foundation

/// Historical stratum describing one chronological phase of a multi-era landmark.
public struct LandmarkEraLayer: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let periodLabel: String
    public let title: String
    public let description: String
    public let era: HistoricalEra
    public let yearNumeric: Int?

    public init(
        id: String,
        periodLabel: String,
        title: String,
        description: String,
        era: HistoricalEra,
        yearNumeric: Int? = nil
    ) {
        self.id = id
        self.periodLabel = periodLabel
        self.title = title
        self.description = description
        self.era = era
        self.yearNumeric = yearNumeric
    }
}

/// Distinguishes full museum-grade featured stories from concise open-data standard listings.
public enum LandmarkContentTier: String, Sendable, Codable, Hashable, CaseIterable {
    case featured
    case standard

    public var displayName: String {
        switch self {
        case .featured: return "典藏精選"
        case .standard: return "史蹟登錄"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }
}

/// 統一的文資等級，由各資料來源的級別文字對應而來（例如「縣(市)定古蹟」「縣定古蹟」都算縣市定）。
public enum LandmarkGrade: String, Sendable, Codable, Hashable, CaseIterable, Comparable {
    case registered
    case municipal
    case national
    case worldHeritage

    public var displayName: String {
        switch self {
        case .worldHeritage: return "世界遺產"
        case .national: return "國定"
        case .municipal: return "直轄市・縣市定"
        case .registered: return "歷史建築・登錄"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }

    /// 由資料來源的級別文字推出等級；不認得的一律算登錄。
    public init(category: String?) {
        let text = category ?? ""
        if text.contains("世界遺產") {
            self = .worldHeritage
        } else if text.contains("國定") {
            self = .national
        } else if text.contains("古蹟") || text.contains("考古遺址") {
            self = .municipal
        } else {
            self = .registered
        }
    }
}

/// A discoverable real-world historical site with rich editorial storytelling or verified open-data metadata.
public struct HistoricalLandmark: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let era: HistoricalEra
    public let contentTier: LandmarkContentTier
    public let coordinate: GeoCoordinate
    public let unlockRadiusMeters: Double
    public let region: String
    public let city: String
    public let country: String
    public let continent: String
    public let address: String?
    public let category: String?
    /// 由 `category` 推出，讀取時算一次（勳章判斷會對全部古蹟反覆篩選）。
    public let grade: LandmarkGrade
    public let yearBuilt: String
    public let yearBuiltNumeric: Int?
    public let sourceAttribution: String?
    /// 內容後台的貢獻者署名（帳號名字），由 `sync_cms_stories.py pull` 寫入。
    public let contributors: [String]
    public let summary: String
    public let fullStoryText: String?
    public let architecturalHighlights: [String]
    public let funFactText: String?
    public let eraLayers: [LandmarkEraLayer]?
    public let certificateTitle: String
    public let badgeIconName: String


    /// Backward-compatible non-optional story string (falls back to `summary` for `.standard` entries).
    public var fullStory: String {
        if let fullStoryText, !fullStoryText.isEmpty {
            return fullStoryText
        }
        return summary
    }

    /// Backward-compatible non-optional fun fact string (empty when omitted on `.standard` entries).
    public var funFact: String {
        funFactText ?? ""
    }

    public var hasFullStory: Bool {
        !(fullStoryText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasFunFact: Bool {
        !(funFactText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Unified five-tier vermilion seal classification derived from era, grade, and category metadata.
    public var sealGrade: SealGrade {
        let cat = category ?? ""
        if era == .worldWonders || grade == .worldHeritage ||
            cat.contains("世界遺產") || cat.uppercased().contains("UNESCO") {
            return .worldHeritage
        }
        if grade == .national || cat.contains("國定") {
            return .nationalMonument
        }
        if grade == .municipal || cat.contains("古蹟") {
            return .municipalMonument
        }
        return .historicBuilding
    }

    public init(
        id: String,
        name: String,
        subtitle: String,
        era: HistoricalEra,
        contentTier: LandmarkContentTier = .featured,
        coordinate: GeoCoordinate,
        unlockRadiusMeters: Double,
        region: String,
        city: String? = nil,
        country: String = "臺灣",
        continent: String = "亞洲",
        address: String? = nil,
        category: String? = nil,
        yearBuilt: String,
        yearBuiltNumeric: Int? = nil,
        sourceAttribution: String? = nil,
        contributors: [String] = [],
        summary: String,
        fullStory: String? = nil,
        architecturalHighlights: [String] = [],
        funFact: String? = nil,
        eraLayers: [LandmarkEraLayer]? = nil,
        certificateTitle: String,
        badgeIconName: String
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.era = era
        self.contentTier = contentTier
        self.coordinate = coordinate
        self.unlockRadiusMeters = unlockRadiusMeters
        self.region = region
        self.city = city ?? Self.inferCity(from: region)
        self.country = country
        self.continent = continent
        self.address = address
        self.category = category
        self.grade = LandmarkGrade(category: category)
        self.yearBuilt = yearBuilt
        self.yearBuiltNumeric = yearBuiltNumeric
        self.sourceAttribution = sourceAttribution
        self.contributors = contributors
        self.summary = summary
        self.fullStoryText = fullStory
        self.architecturalHighlights = architecturalHighlights
        self.funFactText = funFact
        self.eraLayers = eraLayers
        self.certificateTitle = certificateTitle
        self.badgeIconName = badgeIconName
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case subtitle
        case era
        case contentTier
        case coordinate
        case unlockRadiusMeters
        case region
        case city
        case country
        case continent
        case address
        case category
        case yearBuilt
        case yearBuiltNumeric
        case sourceAttribution
        case contributors
        case summary
        case fullStory
        case architecturalHighlights
        case funFact
        case eraLayers
        case certificateTitle
        case badgeIconName
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.subtitle = try container.decode(String.self, forKey: .subtitle)
        self.era = try container.decode(HistoricalEra.self, forKey: .era)
        self.contentTier = try container.decodeIfPresent(LandmarkContentTier.self, forKey: .contentTier) ?? .featured
        self.coordinate = try container.decode(GeoCoordinate.self, forKey: .coordinate)
        self.unlockRadiusMeters = try container.decode(Double.self, forKey: .unlockRadiusMeters)
        let decodedRegion = try container.decode(String.self, forKey: .region)
        self.region = decodedRegion
        self.city = try container.decodeIfPresent(String.self, forKey: .city) ?? Self.inferCity(from: decodedRegion)
        self.country = try container.decodeIfPresent(String.self, forKey: .country) ?? "臺灣"
        self.continent = try container.decodeIfPresent(String.self, forKey: .continent) ?? "亞洲"
        self.address = try container.decodeIfPresent(String.self, forKey: .address)
        self.category = try container.decodeIfPresent(String.self, forKey: .category)
        self.grade = LandmarkGrade(category: category)
        self.yearBuilt = try container.decode(String.self, forKey: .yearBuilt)
        self.yearBuiltNumeric = try container.decodeIfPresent(Int.self, forKey: .yearBuiltNumeric)
        self.sourceAttribution = try container.decodeIfPresent(String.self, forKey: .sourceAttribution)
        self.contributors = try container.decodeIfPresent([String].self, forKey: .contributors) ?? []
        self.summary = try container.decode(String.self, forKey: .summary)
        self.fullStoryText = try container.decodeIfPresent(String.self, forKey: .fullStory)
        self.architecturalHighlights = try container.decodeIfPresent([String].self, forKey: .architecturalHighlights) ?? []
        self.funFactText = try container.decodeIfPresent(String.self, forKey: .funFact)
        self.eraLayers = try container.decodeIfPresent([LandmarkEraLayer].self, forKey: .eraLayers)
        self.certificateTitle = try container.decode(String.self, forKey: .certificateTitle)
        self.badgeIconName = try container.decode(String.self, forKey: .badgeIconName)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(subtitle, forKey: .subtitle)
        try container.encode(era, forKey: .era)
        try container.encode(contentTier, forKey: .contentTier)
        try container.encode(coordinate, forKey: .coordinate)
        try container.encode(unlockRadiusMeters, forKey: .unlockRadiusMeters)
        try container.encode(region, forKey: .region)
        try container.encode(city, forKey: .city)
        try container.encode(country, forKey: .country)
        try container.encode(continent, forKey: .continent)
        try container.encodeIfPresent(address, forKey: .address)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encode(yearBuilt, forKey: .yearBuilt)
        try container.encodeIfPresent(yearBuiltNumeric, forKey: .yearBuiltNumeric)
        try container.encodeIfPresent(sourceAttribution, forKey: .sourceAttribution)
        if !contributors.isEmpty { try container.encode(contributors, forKey: .contributors) }
        try container.encode(summary, forKey: .summary)
        try container.encodeIfPresent(fullStoryText, forKey: .fullStory)
        try container.encode(architecturalHighlights, forKey: .architecturalHighlights)
        try container.encodeIfPresent(funFactText, forKey: .funFact)
        try container.encodeIfPresent(eraLayers, forKey: .eraLayers)
        try container.encode(certificateTitle, forKey: .certificateTitle)
        try container.encode(badgeIconName, forKey: .badgeIconName)
    }

    private static func inferCity(from region: String) -> String {
        let prefixes = [
            "臺北市", "台北市", "新北市", "基隆市", "桃園市", "新竹市", "新竹縣",
            "苗栗縣", "臺中市", "台中市", "彰化縣", "南投縣", "雲林縣", "嘉義市",
            "嘉義縣", "臺南市", "台南市", "高雄市", "屏東縣", "宜蘭縣", "花蓮縣",
            "臺東縣", "台東縣", "澎湖縣", "金門縣", "連江縣"
        ]
        for prefix in prefixes where region.hasPrefix(prefix) {
            return prefix.replacingOccurrences(of: "台", with: "臺")
        }
        return region
    }
}

/// Curated catalog of built-in historical landmarks across Taiwan and the world.
public enum LandmarkCatalog {
    /// Loads the bundled `landmarks.json` database. Checks `bundle` (if provided), `Bundle.main`,
    /// and SwiftPM `Bundle.module`. Returns an empty array with a diagnostic log if the resource cannot be loaded.
    public static func loadBundled(from bundle: Bundle? = nil) -> [HistoricalLandmark] {
        var candidates: [Bundle] = []
        if let bundle {
            candidates.append(bundle)
        }
        candidates.append(Bundle.main)
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif

        var attemptedDecodeError: String?
        for candidate in candidates {
            guard let url = candidate.url(forResource: "landmarks", withExtension: "json")
                ?? candidate.url(forResource: "landmarks", withExtension: "json", subdirectory: "Resources") else {
                continue
            }
            do {
                let data = try Data(contentsOf: url)
                let decoded = try JSONDecoder().decode([HistoricalLandmark].self, from: data)
                if !decoded.isEmpty {
                    return decoded
                }
                attemptedDecodeError = "Decoded empty array from \(url.path)"
            } catch {
                attemptedDecodeError = "Failed to decode \(url.path): \(error.localizedDescription)"
            }
        }

        if let attemptedDecodeError {
            print("[MistCore] LandmarkCatalog.loadBundled error: \(attemptedDecodeError)")
        } else {
            print("[MistCore] LandmarkCatalog.loadBundled warning: landmarks.json not found in bundle resources.")
        }
        return []
    }

    /// Complete built-in landmark list loaded from `Resources/landmarks.json`.
    public static let all: [HistoricalLandmark] = loadBundled()

    public static func landmark(id: String) -> HistoricalLandmark? {
        all.first { $0.id == id }
    }

    public static func landmarks(in era: HistoricalEra) -> [HistoricalLandmark] {
        all.filter { $0.era == era }
    }
}
