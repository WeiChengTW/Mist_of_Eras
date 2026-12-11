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

    public static func importLandmarks(from jsonString: String) throws -> [HistoricalLandmark] {
        guard let data = jsonString.data(using: .utf8) else {
            throw ImportError.invalidEncoding
        }
        return try importLandmarks(from: data)
    }

    public static func importLandmarks(from data: Data) throws -> [HistoricalLandmark] {
        let decoder = JSONDecoder()
        // 1. Try direct [HistoricalLandmark] array first.
        if let standard = try? decoder.decode([HistoricalLandmark].self, from: data), !standard.isEmpty {
            return standard
        }

        // 2. Try flexible JSON object array or envelope ({ "data": [...] } / { "records": [...] }).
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
            } else {
                throw ImportError.unsupportedFormat
            }
        } else {
            throw ImportError.unsupportedFormat
        }

        var imported: [HistoricalLandmark] = []
        imported.reserveCapacity(records.count)

        for (index, item) in records.enumerated() {
            guard let landmark = mapRecord(item, index: index) else { continue }
            imported.append(landmark)
        }

        guard !imported.isEmpty else {
            throw ImportError.noValidLandmarks
        }
        return imported
    }

    // MARK: - Open Data Field Mapping

    private static func mapRecord(_ dict: [String: Any], index: Int) -> HistoricalLandmark? {
        let name = firstString(in: dict, keys: ["caseName", "name", "title", "資產名稱"])
        guard let name, !name.isEmpty else { return nil }

        let lat = firstDouble(in: dict, keys: ["latitude", "lat", "Latitude", "緯度"])
        let lon = firstDouble(in: dict, keys: ["longitude", "lon", "lng", "Longitude", "經度"])
        guard let lat, let lon,
              (-90.0...90.0).contains(lat),
              (-180.0...180.0).contains(lon),
              !(lat == 0 && lon == 0) else {
            return nil
        }

        let rawID = firstString(in: dict, keys: ["caseId", "id", "assetsId"]) ?? "opendata-\(index)-\(name.hashValue)"
        let city = normalizeCityName(firstString(in: dict, keys: ["belongCity", "city", "縣市"]) ?? "臺灣")
        let address = firstString(in: dict, keys: ["belongAddress", "address", "地址"])
        let category = firstString(in: dict, keys: ["assetsClassifyName", "category", "資產類別", "等級"]) ?? "文化資產"
        let yearBuilt = firstString(in: dict, keys: ["buildingCreateYear", "yearBuilt", "創建年代"]) ?? "年代待考"
        let yearNumeric = extractYear(from: yearBuilt)
        let summary = firstString(in: dict, keys: ["pastHistory", "summary", "description", "簡介"])
            ?? "\(city)\(category)，登錄名稱為「\(name)」。"
        let subtitle = firstString(in: dict, keys: ["subtitle", "assetsClassifyName"]) ?? "\(city)・\(category)"

        let era = inferEra(yearNumeric: yearNumeric, text: "\(yearBuilt) \(category) \(summary)")
        let region = address ?? city

        return HistoricalLandmark(
            id: rawID,
            name: name,
            subtitle: subtitle,
            era: era,
            contentTier: .standard,
            coordinate: GeoCoordinate(latitude: lat, longitude: lon),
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
        raw.replacingOccurrences(of: "台", with: "臺")
    }

    private static func extractYear(from text: String) -> Int? {
        let digits = text.components(separatedBy: CharacterSet.decimalDigits.inverted)
        for token in digits where token.count == 4 {
            if let year = Int(token), (1000...2100).contains(year) {
                return year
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
