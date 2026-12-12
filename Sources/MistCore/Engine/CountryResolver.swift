import Foundation

/// Country and continent metadata resolved offline from bundled Natural Earth borders.
public struct ResolvedCountry: Sendable, Hashable, Identifiable {
    public var id: String { isoCode }
    public let isoCode: String
    public let localizedName: String
    public let continent: String
    public let englishContinent: String

    public init(
        isoCode: String,
        localizedName: String,
        continent: String,
        englishContinent: String
    ) {
        self.isoCode = isoCode
        self.localizedName = localizedName
        self.continent = continent
        self.englishContinent = englishContinent
    }
}

/// Simplified country polygon geometry exposed for world footprint passport map coloring.
public struct CountryPolygonShape: Sendable, Hashable, Identifiable {
    public var id: String { isoCode }
    public let isoCode: String
    public let localizedName: String
    public let continent: String
    public let englishContinent: String
    public let boundingBox: GeoBoundingBox
    /// Array of polygons; each polygon is `[outerRing, hole1, hole2, ...]`.
    public let polygons: [[[GeoCoordinate]]]

    public init(
        isoCode: String,
        localizedName: String,
        continent: String,
        englishContinent: String,
        boundingBox: GeoBoundingBox,
        polygons: [[[GeoCoordinate]]]
    ) {
        self.isoCode = isoCode
        self.localizedName = localizedName
        self.continent = continent
        self.englishContinent = englishContinent
        self.boundingBox = boundingBox
        self.polygons = polygons
    }
}

/// Thread-safe offline country boundary resolver backed by `Resources/countries.geojson`.
public final class CountryResolver: Sendable {
    public static let shared = CountryResolver()

    private struct IndexedPolygon: Sendable {
        let boundingBox: GeoBoundingBox
        let outerRing: [GeoCoordinate]
        let holes: [[GeoCoordinate]]
    }

    private struct IndexedCountry: Sendable {
        let resolved: ResolvedCountry
        let overallBox: GeoBoundingBox
        let polygons: [IndexedPolygon]
        let rawPolygons: [[[GeoCoordinate]]]
    }

    private let countries: [IndexedCountry]

    public init(bundle: Bundle? = nil) {
        self.countries = Self.loadCountries(from: bundle)
    }

    /// All country polygons loaded from `countries.geojson` for world passport map rendering.
    public var allShapes: [CountryPolygonShape] {
        countries.map { entry in
            CountryPolygonShape(
                isoCode: entry.resolved.isoCode,
                localizedName: entry.resolved.localizedName,
                continent: entry.resolved.continent,
                englishContinent: entry.resolved.englishContinent,
                boundingBox: entry.overallBox,
                polygons: entry.rawPolygons
            )
        }
    }

    /// Number of loaded country/territory polygons.
    public var totalCountryCount: Int {
        countries.count
    }

    /// Resolves `coordinate` offline to a `ResolvedCountry`, or `nil` over open ocean.
    public func resolve(_ coordinate: GeoCoordinate) -> ResolvedCountry? {
        for entry in countries {
            guard entry.overallBox.contains(coordinate) else { continue }
            for poly in entry.polygons {
                guard poly.boundingBox.contains(coordinate) else { continue }
                if Self.isPoint(coordinate, inRing: poly.outerRing) {
                    let inHole = poly.holes.contains { Self.isPoint(coordinate, inRing: $0) }
                    if !inHole {
                        return entry.resolved
                    }
                }
            }
        }
        return nil
    }

    /// Returns localized name for an ISO-3166 alpha-2 code in the requested language.
    public static func localizedCountryName(for isoCode: String, language: AppLanguage = .traditionalChinese) -> String {
        let resolved = language.resolved
        let normalized = isoCode.uppercased()
        if normalized == "TW" {
            switch resolved {
            case .traditionalChinese, .system: return "臺灣"
            case .english: return "Taiwan"
            case .japanese: return "台湾"
            }
        }
        if let localized = resolved.locale.localizedString(forRegionCode: normalized), !localized.isEmpty {
            return localized
        }
        return normalized
    }

    /// Maps Natural Earth English continent labels to the requested language.
    public static func localizedContinentName(for englishContinent: String, language: AppLanguage = .traditionalChinese) -> String {
        let canonical: String
        switch englishContinent {
        case "Asia": canonical = "亞洲"
        case "Europe": canonical = "歐洲"
        case "Africa": canonical = "非洲"
        case "North America": canonical = "北美洲"
        case "South America": canonical = "南美洲"
        case "Oceania": canonical = "大洋洲"
        case "Antarctica": canonical = "南極洲"
        case "Seven seas (open ocean)": canonical = "海洋島嶼"
        default: return englishContinent
        }
        return L10n.continentName(canonical, lang: language)
    }

    // MARK: - Ray-Casting Point-in-Polygon

    private static func isPoint(_ point: GeoCoordinate, inRing ring: [GeoCoordinate]) -> Bool {
        let count = ring.count
        guard count >= 3 else { return false }

        var inside = false
        var j = count - 1
        let testLon = point.longitude
        let testLat = point.latitude

        for i in 0..<count {
            let yi = ring[i].latitude
            let yj = ring[j].latitude
            let xi = ring[i].longitude
            let xj = ring[j].longitude

            let crossesLat = (yi > testLat) != (yj > testLat)
            if crossesLat {
                let denom = (yj - yi) == 0 ? 1e-12 : (yj - yi)
                let intersectLon = (xj - xi) * (testLat - yi) / denom + xi
                if testLon < intersectLon {
                    inside.toggle()
                }
            }
            j = i
        }
        return inside
    }

    // MARK: - GeoJSON Loader

    private static func loadCountries(from bundle: Bundle?) -> [IndexedCountry] {
        var candidates: [Bundle] = []
        if let bundle {
            candidates.append(bundle)
        }
        candidates.append(Bundle.main)
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif

        var geoJSONData: Data?
        for candidate in candidates {
            if let url = candidate.url(forResource: "countries", withExtension: "geojson")
                ?? candidate.url(forResource: "countries", withExtension: "geojson", subdirectory: "Resources"),
               let data = try? Data(contentsOf: url) {
                geoJSONData = data
                break
            }
        }

        guard let data = geoJSONData,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = root["features"] as? [[String: Any]] else {
            print("[MistCore] CountryResolver warning: countries.geojson not found or invalid.")
            return []
        }

        var loaded: [IndexedCountry] = []
        loaded.reserveCapacity(features.count)

        for feature in features {
            guard let props = feature["properties"] as? [String: Any],
                  let isoCode = props["ISO_A2"] as? String,
                  !isoCode.isEmpty,
                  let geometry = feature["geometry"] as? [String: Any],
                  let geomType = geometry["type"] as? String else {
                continue
            }

            let englishContinent = (props["CONTINENT"] as? String) ?? "Unknown"
            let localizedContinent = localizedContinentName(for: englishContinent)
            let localizedName = localizedCountryName(for: isoCode)

            let rawPolygonsCoordArrays: [[[[Double]]]]
            if geomType == "Polygon", let polyCoords = geometry["coordinates"] as? [[[Double]]] {
                rawPolygonsCoordArrays = [polyCoords]
            } else if geomType == "MultiPolygon", let multiCoords = geometry["coordinates"] as? [[[[Double]]]] {
                rawPolygonsCoordArrays = multiCoords
            } else {
                continue
            }

            var indexedPolys: [IndexedPolygon] = []
            var rawPolys: [[[GeoCoordinate]]] = []
            var minLat = 90.0, maxLat = -90.0, minLon = 180.0, maxLon = -180.0

            for poly in rawPolygonsCoordArrays {
                guard let outerRaw = poly.first, outerRaw.count >= 3 else { continue }
                let outerRing = outerRaw.compactMap { pair -> GeoCoordinate? in
                    guard pair.count >= 2 else { return nil }
                    return GeoCoordinate(latitude: pair[1], longitude: pair[0])
                }
                guard outerRing.count >= 3 else { continue }

                var pMinLat = 90.0, pMaxLat = -90.0, pMinLon = 180.0, pMaxLon = -180.0
                for pt in outerRing {
                    pMinLat = min(pMinLat, pt.latitude)
                    pMaxLat = max(pMaxLat, pt.latitude)
                    pMinLon = min(pMinLon, pt.longitude)
                    pMaxLon = max(pMaxLon, pt.longitude)
                }
                minLat = min(minLat, pMinLat)
                maxLat = max(maxLat, pMaxLat)
                minLon = min(minLon, pMinLon)
                maxLon = max(maxLon, pMaxLon)

                let holes: [[GeoCoordinate]] = poly.dropFirst().compactMap { holeRaw in
                    let ring = holeRaw.compactMap { pair -> GeoCoordinate? in
                        guard pair.count >= 2 else { return nil }
                        return GeoCoordinate(latitude: pair[1], longitude: pair[0])
                    }
                    return ring.count >= 3 ? ring : nil
                }

                indexedPolys.append(
                    IndexedPolygon(
                        boundingBox: GeoBoundingBox(
                            minLatitude: pMinLat,
                            maxLatitude: pMaxLat,
                            minLongitude: pMinLon,
                            maxLongitude: pMaxLon
                        ),
                        outerRing: outerRing,
                        holes: holes
                    )
                )
                rawPolys.append([outerRing] + holes)
            }

            guard !indexedPolys.isEmpty else { continue }

            loaded.append(
                IndexedCountry(
                    resolved: ResolvedCountry(
                        isoCode: isoCode.uppercased(),
                        localizedName: localizedName,
                        continent: localizedContinent,
                        englishContinent: englishContinent
                    ),
                    overallBox: GeoBoundingBox(
                        minLatitude: minLat,
                        maxLatitude: maxLat,
                        minLongitude: minLon,
                        maxLongitude: maxLon
                    ),
                    polygons: indexedPolys,
                    rawPolygons: rawPolys
                )
            )
        }
        return loaded
    }
}
