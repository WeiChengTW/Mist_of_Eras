import Foundation

/// Imports historical landmarks from either standard `HistoricalLandmark` JSON arrays or
/// Taiwan Ministry of Culture Open Data cultural-heritage JSON schemas.
public enum OpenDataLandmarkImporter {

    public enum ImportError: Error, Sendable, LocalizedError, Equatable {
        case invalidEncoding
        case unsupportedFormat
        case noValidLandmarks

        public var errorDescription: String? {
            switch self {
            case .invalidEncoding:
                return "古蹟開放資料檔案編碼錯誤，請確認為 UTF-8 JSON。"
            case .unsupportedFormat:
                return "無法辨識的 JSON 結構，請提供標準古蹟陣列或文化部文化資產開放資料格式。"
            case .noValidLandmarks:
                return "檔案中找不到包含有效經緯度與名稱的古蹟資料。"
            }
        }
    }

    public static func importLandmarks(
        from jsonString: String,
        taiwanBoundsOnly: Bool = false
    ) throws -> [HistoricalLandmark] {
        guard let data = jsonString.data(using: .utf8) else {
            throw ImportError.invalidEncoding
        }
        return try importLandmarks(from: data, taiwanBoundsOnly: taiwanBoundsOnly)
    }

    public static func importLandmarks(
        from data: Data,
        taiwanBoundsOnly: Bool = false
    ) throws -> [HistoricalLandmark] {
        let decoder = JSONDecoder()
        // 1. Try direct [HistoricalLandmark] array first.
        if let standard = try? decoder.decode([HistoricalLandmark].self, from: data), !standard.isEmpty {
            return taiwanBoundsOnly ? standard.filter { isWithinTaiwanBounds($0.coordinate) } : standard
        }

        // 2. Try flexible JSON object array or envelope ({ "data": [...] } / { "records": [...] } / { "result": { "records": [...] } }).
        let rawObject = try JSONSerialization.jsonObject(with: data, options: [])
        let records: [[String: Any]]

        if let array = rawObject as? [[String: Any]] {
            records = array
        } else if let dict = rawObject as? [String: Any] {
            if let nested = dict["data"] as? [[String: Any]] {
                records = nested
            } else if let nested = dict["records"] as? [[String: Any]] {
                records = nested
            } else if let nested = dict["landmarks"] as? [[String: Any]] {
                records = nested
            } else if let resultDict = dict["result"] as? [String: Any],
                      let nested = resultDict["records"] as? [[String: Any]] {
                records = nested
            } else {
                throw ImportError.unsupportedFormat
            }
        } else {
            throw ImportError.unsupportedFormat
        }

        var imported: [HistoricalLandmark] = []
        imported.reserveCapacity(records.count)
        var seenIDs = Set<String>()

        for (index, item) in records.enumerated() {
            guard let landmark = mapRecord(item, index: index, taiwanBoundsOnly: taiwanBoundsOnly) else { continue }
            guard !seenIDs.contains(landmark.id) else { continue }
            seenIDs.insert(landmark.id)
            imported.append(landmark)
        }

        guard !imported.isEmpty else {
            throw ImportError.noValidLandmarks
        }
        return imported
    }

    // MARK: - Open Data Field Mapping

    private static func isWithinTaiwanBounds(_ coord: GeoCoordinate) -> Bool {
        (21.8...26.4).contains(coord.latitude) && (118.0...122.1).contains(coord.longitude)
    }

    private static func mapRecord(_ dict: [String: Any], index: Int, taiwanBoundsOnly: Bool) -> HistoricalLandmark? {
        let rawName = firstString(in: dict, keys: ["caseName", "name", "title", "資產名稱", "caseTitle"])
        guard let rawName else { return nil }
        let name = cleanText(rawName)
        guard !name.isEmpty else { return nil }

        let lat = firstDouble(in: dict, keys: ["latitude", "lat", "Latitude", "緯度", "wgs84aY"])
        let lon = firstDouble(in: dict, keys: ["longitude", "lon", "lng", "Longitude", "經度", "wgs84aX"])
        guard let lat, let lon,
              (-90.0...90.0).contains(lat),
              (-180.0...180.0).contains(lon),
              !(lat == 0 && lon == 0) else {
            return nil
        }

        let coordinate = GeoCoordinate(latitude: lat, longitude: lon)
        if taiwanBoundsOnly && !isWithinTaiwanBounds(coordinate) {
            return nil
        }

        let rawID = firstString(in: dict, keys: ["caseId", "caseID", "id", "assetsId", "assetsCode"])
            ?? "opendata-\(index)-\(abs(name.hashValue))"

        // Support BOCH v2 `addresses: [{"cityName":..., "distName":..., "address":...}]` as well as flat fields.
        let addressEntries = dict["addresses"] as? [[String: Any]]
        let firstAddrEntry = addressEntries?.first
        let bochCity = firstAddrEntry.flatMap { firstString(in: $0, keys: ["cityName", "city"]) }
        let bochDist = firstAddrEntry.flatMap { firstString(in: $0, keys: ["distName", "dist"]) }
        let bochStreet = firstAddrEntry.flatMap { firstString(in: $0, keys: ["address"]) }
        let flatAddress = firstString(in: dict, keys: ["belongAddress", "address", "地址"])

        let rawCity = firstString(in: dict, keys: ["belongCity", "cityName", "city", "縣市"])
            ?? bochCity
            ?? firstString(in: dict, keys: ["govInstitutionName"])
            ?? flatAddress
            ?? "臺灣"
        let city = normalizeCityName(cleanText(rawCity))

        let address: String?
        if let flatAddress {
            let cleaned = cleanText(flatAddress)
            address = cleaned.isEmpty ? nil : cleaned
        } else if let bochStreet {
            let cleanedStreet = cleanText(bochStreet)
            let cleanedDist = bochDist.map(cleanText) ?? ""
            if cleanedStreet.replacingOccurrences(of: "台", with: "臺").hasPrefix(city) {
                address = cleanedStreet
            } else if !cleanedDist.isEmpty && !cleanedStreet.hasPrefix(cleanedDist) {
                address = "\(city)\(cleanedDist)\(cleanedStreet)"
            } else {
                address = "\(city)\(cleanedStreet)"
            }
        } else if let bochDist {
            address = "\(city)\(cleanText(bochDist))"
        } else {
            address = nil
        }

        let category = cleanText(
            firstString(in: dict, keys: ["assetsClassifyName", "assetsTypeName", "caseTypeName", "category", "資產類別", "等級"])
            ?? "歷史建築"
        )
        let typeNames = (dict["assetsTypes"] as? [[String: Any]])?
            .compactMap { firstString(in: $0, keys: ["name"]) }
            .first
        let rawSummary = firstString(in: dict, keys: ["pastHistory", "registerReason", "buildingBrief", "feature", "summary", "description", "簡介"])
        let summary: String
        if let rawSummary {
            let cleaned = cleanText(rawSummary)
            summary = cleaned.isEmpty
                ? "\(city)\(category)，登錄名稱為「\(name)」。"
                : truncateSummary(cleaned, maxLength: 260)
        } else {
            summary = "\(city)\(category)，登錄名稱為「\(name)」。"
        }

        let explicitYearText = firstString(in: dict, keys: ["buildingCreateYear", "createYear", "buildingYear", "yearBuilt", "創建年代"])
        let yearNumeric = extractYear(from: explicitYearText ?? "")
            ?? extractYear(from: String(summary.prefix(160)))
        let yearBuilt = explicitYearText.map(cleanText)
            ?? yearNumeric.map { "\($0)年" }
            ?? "年代待考"

        let defaultSubtitle = typeNames.map { "\(city)・\(category)（\($0)）" } ?? "\(city)・\(category)"
        let subtitle = cleanText(firstString(in: dict, keys: ["subtitle", "assetsClassifyName"]) ?? defaultSubtitle)

        let era = inferEra(yearNumeric: yearNumeric, text: "\(name) \(yearBuilt) \(category) \(typeNames ?? "") \(summary)")
        let region: String
        if let bochDist, !cleanText(bochDist).isEmpty {
            region = "\(city)\(cleanText(bochDist))"
        } else {
            region = address ?? city
        }

        return HistoricalLandmark(
            id: rawID,
            name: name,
            subtitle: subtitle,
            era: era,
            contentTier: .standard,
            coordinate: coordinate,
            unlockRadiusMeters: 80.0,
            region: region,
            city: city,
            country: "臺灣",
            continent: "亞洲",
            address: address,
            category: category,
            yearBuilt: yearBuilt,
            yearBuiltNumeric: yearNumeric,
            sourceAttribution: "文化部國家文化資產網開放資料",
            summary: summary,
            fullStory: nil,
            architecturalHighlights: [],
            funFact: nil,
            certificateTitle: "\(name)踏查認證",
            badgeIconName: "building.columns"
        )
    }

    private static func firstString(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let str = dict[key] as? String {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }
        return nil
    }

    private static func firstDouble(in dict: [String: Any], keys: [String]) -> Double? {
        for key in keys {
            if let num = dict[key] as? Double { return num }
            if let num = dict[key] as? Int { return Double(num) }
            if let str = dict[key] as? String,
               let parsed = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return nil
    }

    private static func normalizeCityName(_ raw: String) -> String {
        let normalized = raw.replacingOccurrences(of: "台", with: "臺")
        for canonical in ExplorerProgress.taiwan22Cities where normalized.hasPrefix(canonical) || normalized.contains(canonical) {
            return canonical
        }
        return normalized
    }

    private static func cleanText(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func truncateSummary(_ text: String, maxLength: Int) -> String {
        guard text.count > maxLength else { return text }
        let idx = text.index(text.startIndex, offsetBy: max(1, maxLength - 1))
        return String(text[..<idx]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    private static func extractYear(from text: String) -> Int? {
        // Parse 4-digit AD years first
        let digits = text.components(separatedBy: CharacterSet.decimalDigits.inverted)
        for token in digits where token.count == 4 {
            if let year = Int(token), (1000...2100).contains(year) {
                return year
            }
        }
        // Parse ROC years like "民國15年" -> 1926
        if let rocRange = text.range(of: #"民國\s*(\d{1,3})\s*年?"#, options: .regularExpression) {
            let sub = String(text[rocRange])
            let numStr = sub.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
            if let rocYear = Int(numStr), (1...130).contains(rocYear) {
                return 1911 + rocYear
            }
        }
        return nil
    }

    private static func inferEra(yearNumeric: Int?, text: String) -> HistoricalEra {
        if text.contains("考古遺址") || text.contains("史前") {
            return .prehistoricAndAncient
        }
        if let year = yearNumeric {
            switch year {
            case ..<1624: return .prehistoricAndAncient
            case 1624..<1662: return .dutchAndSpanish
            case 1662..<1895: return .mingQing
            case 1895..<1945: return .japaneseEra
            default: return .modernHeritage
            }
        }
        if text.contains("昭和") || text.contains("大正") || text.contains("明治") || text.contains("日治") {
            return .japaneseEra
        }
        if text.contains("清") || text.contains("乾隆") || text.contains("光緒") || text.contains("道光") {
            return .mingQing
        }
        if text.contains("荷蘭") || text.contains("西班牙") {
            return .dutchAndSpanish
        }
        return .modernHeritage
    }
}
