import Foundation

/// Built-in or imported airport metadata used to construct great-circle flight arcs and passport footprints.
public struct Airport: Sendable, Codable, Hashable, Identifiable {
    public var id: String { code }
    public let code: String
    public let name: String
    public let city: String
    public let countryCode: String
    public let coordinate: GeoCoordinate

    public init(
        code: String,
        name: String,
        city: String,
        countryCode: String,
        coordinate: GeoCoordinate
    ) {
        self.code = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.name = name
        self.city = city
        self.countryCode = countryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.coordinate = coordinate
    }
}

/// Curated catalog of 41 Taiwan and global airports with verified WGS-84 coordinates.
public enum AirportCatalog {
    public static let all: [Airport] = [
        // Taiwan
        Airport(code: "TPE", name: "桃園國際機場", city: "桃園市", countryCode: "TW", coordinate: GeoCoordinate(latitude: 25.0797, longitude: 121.2342)),
        Airport(code: "TSA", name: "臺北松山機場", city: "臺北市", countryCode: "TW", coordinate: GeoCoordinate(latitude: 25.0694, longitude: 121.5525)),
        Airport(code: "RMQ", name: "臺中國際機場", city: "臺中市", countryCode: "TW", coordinate: GeoCoordinate(latitude: 24.2647, longitude: 120.6206)),
        Airport(code: "TNN", name: "臺南機場", city: "臺南市", countryCode: "TW", coordinate: GeoCoordinate(latitude: 22.9504, longitude: 120.2058)),
        Airport(code: "KHH", name: "高雄國際機場", city: "高雄市", countryCode: "TW", coordinate: GeoCoordinate(latitude: 22.5771, longitude: 120.3500)),
        Airport(code: "KNH", name: "金門尚義機場", city: "金門縣", countryCode: "TW", coordinate: GeoCoordinate(latitude: 24.4279, longitude: 118.3592)),
        Airport(code: "MZG", name: "澎湖機場", city: "澎湖縣", countryCode: "TW", coordinate: GeoCoordinate(latitude: 23.5687, longitude: 119.6283)),
        // East Asia
        Airport(code: "NRT", name: "成田國際機場", city: "東京", countryCode: "JP", coordinate: GeoCoordinate(latitude: 35.7720, longitude: 140.3929)),
        Airport(code: "HND", name: "羽田機場", city: "東京", countryCode: "JP", coordinate: GeoCoordinate(latitude: 35.5494, longitude: 139.7798)),
        Airport(code: "KIX", name: "關西國際機場", city: "大阪", countryCode: "JP", coordinate: GeoCoordinate(latitude: 34.4320, longitude: 135.2304)),
        Airport(code: "CTS", name: "新千歲機場", city: "札幌", countryCode: "JP", coordinate: GeoCoordinate(latitude: 42.7752, longitude: 141.6923)),
        Airport(code: "FUK", name: "福岡機場", city: "福岡", countryCode: "JP", coordinate: GeoCoordinate(latitude: 33.5859, longitude: 130.4507)),
        Airport(code: "OKA", name: "那霸機場", city: "那霸", countryCode: "JP", coordinate: GeoCoordinate(latitude: 26.1958, longitude: 127.6459)),
        Airport(code: "ICN", name: "仁川國際機場", city: "首爾", countryCode: "KR", coordinate: GeoCoordinate(latitude: 37.4602, longitude: 126.4407)),
        Airport(code: "PUS", name: "金海國際機場", city: "釜山", countryCode: "KR", coordinate: GeoCoordinate(latitude: 35.1796, longitude: 128.9382)),
        Airport(code: "HKG", name: "香港國際機場", city: "香港", countryCode: "HK", coordinate: GeoCoordinate(latitude: 22.3080, longitude: 113.9185)),
        Airport(code: "MFM", name: "澳門國際機場", city: "澳門", countryCode: "MO", coordinate: GeoCoordinate(latitude: 22.1496, longitude: 113.5915)),
        Airport(code: "PVG", name: "上海浦東國際機場", city: "上海", countryCode: "CN", coordinate: GeoCoordinate(latitude: 31.1443, longitude: 121.8083)),
        Airport(code: "PEK", name: "北京首都國際機場", city: "北京", countryCode: "CN", coordinate: GeoCoordinate(latitude: 40.0799, longitude: 116.6031)),
        // Southeast Asia & Oceania
        Airport(code: "SIN", name: "新加坡樟宜機場", city: "新加坡", countryCode: "SG", coordinate: GeoCoordinate(latitude: 1.3644, longitude: 103.9915)),
        Airport(code: "BKK", name: "素萬那普國際機場", city: "曼谷", countryCode: "TH", coordinate: GeoCoordinate(latitude: 13.6900, longitude: 100.7501)),
        Airport(code: "KUL", name: "吉隆坡國際機場", city: "吉隆坡", countryCode: "MY", coordinate: GeoCoordinate(latitude: 2.7456, longitude: 101.7072)),
        Airport(code: "SGN", name: "新山一國際機場", city: "胡志明市", countryCode: "VN", coordinate: GeoCoordinate(latitude: 10.8188, longitude: 106.6519)),
        Airport(code: "MNL", name: "尼諾伊·阿基諾國際機場", city: "馬尼拉", countryCode: "PH", coordinate: GeoCoordinate(latitude: 14.5086, longitude: 121.0194)),
        Airport(code: "SYD", name: "雪梨金斯福德·史密斯機場", city: "雪梨", countryCode: "AU", coordinate: GeoCoordinate(latitude: -33.9399, longitude: 151.1753)),
        Airport(code: "MEL", name: "墨爾本機場", city: "墨爾本", countryCode: "AU", coordinate: GeoCoordinate(latitude: -37.6690, longitude: 144.8410)),
        Airport(code: "AKL", name: "奧克蘭機場", city: "奧克蘭", countryCode: "NZ", coordinate: GeoCoordinate(latitude: -37.0082, longitude: 174.7850)),
        // Europe & Middle East
        Airport(code: "FCO", name: "羅馬菲烏米奇諾機場", city: "羅馬", countryCode: "IT", coordinate: GeoCoordinate(latitude: 41.8003, longitude: 12.2389)),
        Airport(code: "CDG", name: "巴黎夏爾·戴高樂機場", city: "巴黎", countryCode: "FR", coordinate: GeoCoordinate(latitude: 49.0097, longitude: 2.5479)),
        Airport(code: "LHR", name: "倫敦希斯洛機場", city: "倫敦", countryCode: "GB", coordinate: GeoCoordinate(latitude: 51.4700, longitude: -0.4543)),
        Airport(code: "FRA", name: "法蘭克福機場", city: "法蘭克福", countryCode: "DE", coordinate: GeoCoordinate(latitude: 50.0379, longitude: 8.5622)),
        Airport(code: "AMS", name: "阿姆斯特丹史基浦機場", city: "阿姆斯特丹", countryCode: "NL", coordinate: GeoCoordinate(latitude: 52.3105, longitude: 4.7683)),
        Airport(code: "ATH", name: "雅典埃萊夫塞里奧斯·韋尼澤洛斯機場", city: "雅典", countryCode: "GR", coordinate: GeoCoordinate(latitude: 37.9364, longitude: 23.9445)),
        Airport(code: "IST", name: "伊斯坦堡機場", city: "伊斯坦堡", countryCode: "TR", coordinate: GeoCoordinate(latitude: 41.2753, longitude: 28.7519)),
        Airport(code: "DXB", name: "杜拜國際機場", city: "杜拜", countryCode: "AE", coordinate: GeoCoordinate(latitude: 25.2532, longitude: 55.3657)),
        // Americas
        Airport(code: "JFK", name: "約翰·甘迺迪國際機場", city: "紐約", countryCode: "US", coordinate: GeoCoordinate(latitude: 40.6413, longitude: -73.7781)),
        Airport(code: "LAX", name: "洛杉磯國際機場", city: "洛杉磯", countryCode: "US", coordinate: GeoCoordinate(latitude: 33.9416, longitude: -118.4085)),
        Airport(code: "SFO", name: "舊金山國際機場", city: "舊金山", countryCode: "US", coordinate: GeoCoordinate(latitude: 37.6213, longitude: -122.3790)),
        Airport(code: "YVR", name: "溫哥華國際機場", city: "溫哥華", countryCode: "CA", coordinate: GeoCoordinate(latitude: 49.1967, longitude: -123.1815)),
        Airport(code: "LIM", name: "豪爾赫·查韋斯國際機場", city: "利馬", countryCode: "PE", coordinate: GeoCoordinate(latitude: -12.0219, longitude: -77.1143)),
        Airport(code: "CUZ", name: "亞歷杭德羅·韋拉斯科·阿斯泰特機場", city: "庫斯科", countryCode: "PE", coordinate: GeoCoordinate(latitude: -13.5357, longitude: -71.9388))
    ]

    public static func airport(code: String) -> Airport? {
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalized.isEmpty else { return nil }
        return all.first { $0.code == normalized }
    }

    public static func search(_ query: String) -> [Airport] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return all }
        let lower = trimmed.lowercased()
        return all.filter {
            $0.code.lowercased().contains(lower) ||
            $0.name.lowercased().contains(lower) ||
            $0.city.lowercased().contains(lower) ||
            $0.countryCode.lowercased().contains(lower)
        }
    }
}

/// Recorded international or domestic flight arc rendered above fog without altering ground fog or walking stats.
public struct FlightRecord: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let departureCode: String
    public let departureName: String
    public let departureCoordinate: GeoCoordinate
    public let arrivalCode: String
    public let arrivalName: String
    public let arrivalCoordinate: GeoCoordinate
    public let flightDate: Date
    public let flightNumber: String?
    public let airline: String?
    public let greatCircleDistanceMeters: Double

    public var routeLabel: String {
        "\(departureCode) ✈ \(arrivalCode)"
    }

    public init(
        id: UUID = UUID(),
        departureCode: String,
        departureName: String,
        departureCoordinate: GeoCoordinate,
        arrivalCode: String,
        arrivalName: String,
        arrivalCoordinate: GeoCoordinate,
        flightDate: Date = Date(),
        flightNumber: String? = nil,
        airline: String? = nil,
        greatCircleDistanceMeters: Double? = nil
    ) {
        self.id = id
        self.departureCode = departureCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.departureName = departureName
        self.departureCoordinate = departureCoordinate
        self.arrivalCode = arrivalCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.arrivalName = arrivalName
        self.arrivalCoordinate = arrivalCoordinate
        self.flightDate = flightDate
        self.flightNumber = flightNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.airline = airline?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.greatCircleDistanceMeters = greatCircleDistanceMeters ?? departureCoordinate.distance(to: arrivalCoordinate)
    }

    public init(
        id: UUID = UUID(),
        from departure: Airport,
        to arrival: Airport,
        flightDate: Date = Date(),
        flightNumber: String? = nil,
        airline: String? = nil
    ) {
        self.init(
            id: id,
            departureCode: departure.code,
            departureName: departure.name,
            departureCoordinate: departure.coordinate,
            arrivalCode: arrival.code,
            arrivalName: arrival.name,
            arrivalCoordinate: arrival.coordinate,
            flightDate: flightDate,
            flightNumber: flightNumber,
            airline: airline
        )
    }

    /// Generates spherical SLERP great-circle coordinates split cleanly across the ±180° antimeridian.
    public func greatCircleSegments(steps: Int = 64) -> [[GeoCoordinate]] {
        let count = max(2, steps)
        let v1 = Self.cartesian(from: departureCoordinate)
        let v2 = Self.cartesian(from: arrivalCoordinate)

        let dot = min(1.0, max(-1.0, v1.x * v2.x + v1.y * v2.y + v1.z * v2.z))
        let omega = acos(dot)
        let sinOmega = sin(omega)

        var rawPoints: [GeoCoordinate] = []
        rawPoints.reserveCapacity(count + 1)

        for index in 0...count {
            let t = Double(index) / Double(count)
            let point: GeoCoordinate
            if omega < 1e-6 || abs(sinOmega) < 1e-9 {
                point = departureCoordinate.interpolated(to: arrivalCoordinate, fraction: t)
            } else {
                let w1 = sin((1.0 - t) * omega) / sinOmega
                let w2 = sin(t * omega) / sinOmega
                let x = w1 * v1.x + w2 * v2.x
                let y = w1 * v1.y + w2 * v2.y
                let z = w1 * v1.z + w2 * v2.z
                let norm = max(1e-12, sqrt(x * x + y * y + z * z))
                let lat = asin(min(1.0, max(-1.0, z / norm))) * 180.0 / .pi
                let lon = atan2(y / norm, x / norm) * 180.0 / .pi
                point = GeoCoordinate(latitude: lat, longitude: lon)
            }
            rawPoints.append(point)
        }

        // Split segments whenever consecutive longitudes wrap across ±180° antimeridian.
        var segments: [[GeoCoordinate]] = []
        var currentSegment: [GeoCoordinate] = []

        for point in rawPoints {
            if let prev = currentSegment.last {
                let diff = point.longitude - prev.longitude
                if abs(diff) > 180.0 {
                    let wrappedDelta = ((diff + 540.0).truncatingRemainder(dividingBy: 360.0)) - 180.0
                    let boundaryOutLon: Double = prev.longitude >= 0 ? 180.0 : -180.0
                    let boundaryInLon: Double = -boundaryOutLon
                    let fraction: Double
                    if abs(wrappedDelta) > 1e-9 {
                        fraction = min(1.0, max(0.0, (boundaryOutLon - prev.longitude) / wrappedDelta))
                    } else {
                        fraction = 0.5
                    }
                    let crossLat = prev.latitude + (point.latitude - prev.latitude) * fraction
                    currentSegment.append(GeoCoordinate(latitude: crossLat, longitude: boundaryOutLon))
                    segments.append(currentSegment)
                    currentSegment = [GeoCoordinate(latitude: crossLat, longitude: boundaryInLon), point]
                    continue
                }
            }
            currentSegment.append(point)
        }

        if !currentSegment.isEmpty {
            segments.append(currentSegment)
        }
        return segments
    }

    private static func cartesian(from coord: GeoCoordinate) -> (x: Double, y: Double, z: Double) {
        let latRad = coord.latitude * .pi / 180.0
        let lonRad = coord.longitude * .pi / 180.0
        let cosLat = cos(latRad)
        return (
            x: cosLat * cos(lonRad),
            y: cosLat * sin(lonRad),
            z: sin(latRad)
        )
    }
}

/// Parses CSV flight logs by IATA airport codes or raw latitude/longitude columns.
public enum FlightCSVImporter {
    public enum ImportError: Error, Sendable, LocalizedError, Equatable {
        case invalidEncoding
        case emptyOrMissingHeaders
        case noValidFlights

        public var errorDescription: String? {
            switch self {
            case .invalidEncoding:
                return "飛行紀錄 CSV 編碼錯誤，請確認為 UTF-8 格式。"
            case .emptyOrMissingHeaders:
                return "找不到欄位標題（支援 departure,arrival,date 或 from_lat,from_lon,to_lat,to_lon,date）。"
            case .noValidFlights:
                return "CSV 檔案中找不到有效的航線資料。"
            }
        }
    }

    public static let sampleFlightsCSV: String = """
    departure,arrival,date,flight_number,airline
    TPE,NRT,2026-02-14,JX802,STARLUX
    NRT,CDG,2026-04-02,AF275,Air France
    CDG,FCO,2026-06-18,AZ319,ITA Airways
    """

    public static func importFlights(from data: Data) throws -> [FlightRecord] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            throw ImportError.invalidEncoding
        }
        return try importFlights(from: text)
    }

    public static func importFlights(from csvString: String) throws -> [FlightRecord] {
        let lines = csvString
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard lines.count >= 2 else {
            throw ImportError.emptyOrMissingHeaders
        }

        let headers = parseCSVRow(lines[0]).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .replacingOccurrences(of: " ", with: "_")
        }

        func colIndex(_ candidates: [String]) -> Int? {
            for candidate in candidates {
                if let idx = headers.firstIndex(of: candidate) {
                    return idx
                }
            }
            return nil
        }

        let depCodeIdx = colIndex(["departure", "from", "origin", "dep", "departure_code", "出發機場"])
        let arrCodeIdx = colIndex(["arrival", "to", "dest", "destination", "arr", "arrival_code", "抵達機場"])
        let fromLatIdx = colIndex(["from_lat", "dep_lat", "departure_lat", "departure_latitude"])
        let fromLonIdx = colIndex(["from_lon", "dep_lon", "departure_lon", "departure_longitude"])
        let toLatIdx = colIndex(["to_lat", "arr_lat", "arrival_lat", "arrival_latitude"])
        let toLonIdx = colIndex(["to_lon", "arr_lon", "arrival_lon", "arrival_longitude"])
        let depNameIdx = colIndex(["departure_name", "from_name"])
        let arrNameIdx = colIndex(["arrival_name", "to_name"])
        let dateIdx = colIndex(["date", "flight_date", "flightdate", "日期"])
        let numberIdx = colIndex(["flight_number", "flightnumber", "flight", "航班號"])
        let airlineIdx = colIndex(["airline", "carrier", "航空公司"])

        let hasIATAMode = depCodeIdx != nil && arrCodeIdx != nil
        let hasCoordMode = fromLatIdx != nil && fromLonIdx != nil && toLatIdx != nil && toLonIdx != nil
        guard hasIATAMode || hasCoordMode else {
            throw ImportError.emptyOrMissingHeaders
        }

        let isoFormatter = ISO8601DateFormatter()
        let ymdDash = DateFormatter()
        ymdDash.calendar = Calendar(identifier: .gregorian)
        ymdDash.locale = Locale(identifier: "en_US_POSIX")
        ymdDash.dateFormat = "yyyy-MM-dd"
        let ymdSlash = DateFormatter()
        ymdSlash.calendar = Calendar(identifier: .gregorian)
        ymdSlash.locale = Locale(identifier: "en_US_POSIX")
        ymdSlash.dateFormat = "yyyy/MM/dd"

        func parseDate(_ raw: String?) -> Date {
            guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
                return Date()
            }
            if let d = isoFormatter.date(from: raw) { return d }
            if let d = ymdDash.date(from: raw) { return d }
            if let d = ymdSlash.date(from: raw) { return d }
            return Date()
        }

        var flights: [FlightRecord] = []
        for line in lines.dropFirst() {
            let cols = parseCSVRow(line)
            let flightDate = parseDate(dateIdx.flatMap { $0 < cols.count ? cols[$0] : nil })
            let flightNum = numberIdx.flatMap { $0 < cols.count ? cols[$0] : nil }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .flatMap { $0.isEmpty ? nil : $0 }
            let airline = airlineIdx.flatMap { $0 < cols.count ? cols[$0] : nil }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .flatMap { $0.isEmpty ? nil : $0 }

            if hasCoordMode,
               let fLatIdx = fromLatIdx, let fLonIdx = fromLonIdx,
               let tLatIdx = toLatIdx, let tLonIdx = toLonIdx,
               max(fLatIdx, fLonIdx, tLatIdx, tLonIdx) < cols.count,
               let fLat = Double(cols[fLatIdx]), let fLon = Double(cols[fLonIdx]),
               let tLat = Double(cols[tLatIdx]), let tLon = Double(cols[tLonIdx]),
               fLat.isFinite, fLon.isFinite, tLat.isFinite, tLon.isFinite,
               (-90.0...90.0).contains(fLat), (-180.0...180.0).contains(fLon),
               (-90.0...90.0).contains(tLat), (-180.0...180.0).contains(tLon) {
                let depCode = depCodeIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? "DEP"
                let arrCode = arrCodeIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? "ARR"
                let depName = depNameIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? depCode
                let arrName = arrNameIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? arrCode
                flights.append(
                    FlightRecord(
                        departureCode: depCode,
                        departureName: depName,
                        departureCoordinate: GeoCoordinate(latitude: fLat, longitude: fLon),
                        arrivalCode: arrCode,
                        arrivalName: arrName,
                        arrivalCoordinate: GeoCoordinate(latitude: tLat, longitude: tLon),
                        flightDate: flightDate,
                        flightNumber: flightNum,
                        airline: airline
                    )
                )
            } else if hasIATAMode,
                      let dIdx = depCodeIdx, let aIdx = arrCodeIdx,
                      max(dIdx, aIdx) < cols.count,
                      let depAirport = AirportCatalog.airport(code: cols[dIdx]),
                      let arrAirport = AirportCatalog.airport(code: cols[aIdx]) {
                flights.append(
                    FlightRecord(
                        from: depAirport,
                        to: arrAirport,
                        flightDate: flightDate,
                        flightNumber: flightNum,
                        airline: airline
                    )
                )
            }
        }

        guard !flights.isEmpty else {
            throw ImportError.noValidFlights
        }
        return flights
    }

    private static func parseCSVRow(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        for char in line {
            if char == "\"" {
                inQuotes.toggle()
            } else if char == "," && !inQuotes {
                result.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            } else {
                current.append(char)
            }
        }
        result.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        return result
    }
}
