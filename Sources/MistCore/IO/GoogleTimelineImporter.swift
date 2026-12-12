import Foundation

/// Supported Google Maps Timeline export formats automatically detected by `GoogleTimelineImporter`.
public enum GoogleTimelineFormat: String, Sendable, Codable, Hashable, CaseIterable {
    case semanticSegmentsJSON
    case takeoutRecordsJSON
    case semanticHistoryJSON
    case kml

    public var displayName: String {
        switch self {
        case .semanticSegmentsJSON: return "Google 時間軸 (2024+ 本機 JSON)"
        case .takeoutRecordsJSON: return "Google Takeout (Records.json)"
        case .semanticHistoryJSON: return "Google Takeout (Semantic Location History)"
        case .kml: return "Google 時間軸 KML"
        }
    }
}

/// Summary returned after importing Google Maps Timeline JSON or KML into `FogOfWarEngine`.
public struct GoogleTimelineImportReport: Sendable, Hashable {
    public let detectedFormat: GoogleTimelineFormat
    public let importedGroundPoints: Int
    public let groundSegmentCount: Int
    public let importedFlights: [FlightRecord]
    public let newlyClearedCellCount: Int
    public let addedDistanceMeters: Double
    public let newlyUnlockedLandmarks: [HistoricalLandmark]
    public let newlyEarnedMedals: [Medal]
    public let newlyIssuedCertificates: [Certificate]
    public let journeys: [JourneyRecord]
    public let warnings: [String]

    public init(
        detectedFormat: GoogleTimelineFormat,
        importedGroundPoints: Int,
        groundSegmentCount: Int,
        importedFlights: [FlightRecord],
        newlyClearedCellCount: Int,
        addedDistanceMeters: Double,
        newlyUnlockedLandmarks: [HistoricalLandmark],
        newlyEarnedMedals: [Medal],
        newlyIssuedCertificates: [Certificate],
        journeys: [JourneyRecord],
        warnings: [String] = []
    ) {
        self.detectedFormat = detectedFormat
        self.importedGroundPoints = importedGroundPoints
        self.groundSegmentCount = groundSegmentCount
        self.importedFlights = importedFlights
        self.newlyClearedCellCount = newlyClearedCellCount
        self.addedDistanceMeters = addedDistanceMeters
        self.newlyUnlockedLandmarks = newlyUnlockedLandmarks
        self.newlyEarnedMedals = newlyEarnedMedals
        self.newlyIssuedCertificates = newlyIssuedCertificates
        self.journeys = journeys
        self.warnings = warnings
    }
}

/// Imports Google Maps Timeline exports (`semanticSegments`, Takeout `Records.json`,
/// Takeout `Semantic Location History`, and `.kml`), separating air travel into great-circle
/// `FlightRecord` arcs while feeding ground segments into `FogOfWarEngine`.
public enum GoogleTimelineImporter {

    public enum ImportError: Error, Sendable, LocalizedError, Equatable {
        case invalidEncoding
        case unsupportedFormat
        case noValidData

        public var errorDescription: String? {
            switch self {
            case .invalidEncoding:
                return "無法讀取 Google 時間軸檔案編碼，請確認為 UTF-8 JSON 或 KML。"
            case .unsupportedFormat:
                return "無法辨識的時間軸格式，請匯入 Google Maps 本機 JSON、Takeout Records / Semantic History JSON 或 KML。"
            case .noValidData:
                return "檔案中找不到可用的地面探索軌跡或飛行航段。"
            }
        }
    }

    private static let flightSplitDistanceMeters: Double = 150_000.0
    private static let flightSplitSpeedKmh: Double = 300.0
    private static let airportSnapRadiusMeters: Double = 60_000.0
    private static let maxAcceptableAccuracyMeters: Double = 500.0

    /// Built-in 2024+ `semanticSegments` sample featuring a Taipei walk, `FLYING` TPE→NRT leg, and Tokyo stroll.
    public static let sampleTimelineJSON: String = """
    {
      "semanticSegments": [
        {
          "startTime": "2026-03-10T09:00:00+08:00",
          "endTime": "2026-03-10T09:12:00+08:00",
          "timelinePath": [
            { "point": "25.04810°, 121.51140°", "time": "2026-03-10T09:00:00+08:00" },
            { "point": "25.04765°, 121.51115°", "time": "2026-03-10T09:04:00+08:00" },
            { "point": "25.04715°, 121.51065°", "time": "2026-03-10T09:08:00+08:00" },
            { "point": "25.04680°, 121.51035°", "time": "2026-03-10T09:12:00+08:00" }
          ]
        },
        {
          "startTime": "2026-03-10T12:30:00+08:00",
          "endTime": "2026-03-10T16:30:00+09:00",
          "activity": {
            "start": { "latLng": "25.0797°, 121.2342°" },
            "end": { "latLng": "35.7720°, 140.3929°" },
            "topCandidate": { "type": "FLYING", "probability": 0.98 }
          }
        },
        {
          "startTime": "2026-03-10T18:00:00+09:00",
          "endTime": "2026-03-10T18:10:00+09:00",
          "timelinePath": [
            { "point": "35.71476°, 139.79665°", "time": "2026-03-10T18:00:00+09:00" },
            { "point": "35.71380°, 139.79650°", "time": "2026-03-10T18:05:00+09:00" },
            { "point": "35.71260°, 139.79620°", "time": "2026-03-10T18:10:00+09:00" }
          ]
        }
      ]
    }
    """

    public static func importData(
        _ data: Data,
        fileName: String? = nil,
        into engine: FogOfWarEngine
    ) throws -> GoogleTimelineImportReport {
        let parsed = try parse(data, fileName: fileName)
        defer { engine.markTrackBreak() }

        var newlyAddedFlights: [FlightRecord] = []
        if !parsed.flights.isEmpty {
            let beforeIDs = Set(engine.progress.flights.map(\.id))
            _ = engine.addFlights(parsed.flights)
            newlyAddedFlights = parsed.flights.filter { !beforeIDs.contains($0.id) }
        }

        var totalGroundPoints = 0
        var totalCleared = 0
        var totalDistance = 0.0
        var unlockedLandmarks: [HistoricalLandmark] = []
        var earnedMedals: [Medal] = []
        var issuedCerts: [Certificate] = []
        var journeys: [JourneyRecord] = []

        for segment in parsed.groundSegments where !segment.isEmpty {
            engine.markTrackBreak()
            var segCleared = 0
            var segRoutePoints: [RoutePoint] = []
            segRoutePoints.reserveCapacity(segment.count)

            for (idx, pt) in segment.enumerated() {
                let result = engine.processLocation(
                    pt.coordinate,
                    timestamp: pt.timestamp,
                    accuracy: pt.horizontalAccuracy,
                    altitudeMeters: pt.altitudeMeters,
                    speedMetersPerSecond: pt.speedMetersPerSecond
                )
                segCleared += result.newlyClearedCells.count
                totalCleared += result.newlyClearedCells.count
                totalDistance += result.addedDistanceMeters
                unlockedLandmarks.append(contentsOf: result.newlyUnlockedLandmarks)
                earnedMedals.append(contentsOf: result.newlyEarnedMedals)
                issuedCerts.append(contentsOf: result.newlyIssuedCertificates)
                segRoutePoints.append(
                    RoutePoint(
                        coordinate: pt.coordinate,
                        timestamp: pt.timestamp,
                        horizontalAccuracy: pt.horizontalAccuracy,
                        startsNewSegment: idx == 0,
                        altitudeMeters: pt.altitudeMeters,
                        speedMetersPerSecond: pt.speedMetersPerSecond
                    )
                )
            }

            totalGroundPoints += segment.count
            if segRoutePoints.count >= 2 {
                let journey = JourneyAnalyzer.buildJourneyRecord(
                    source: .googleTimeline,
                    routePoints: segRoutePoints,
                    newlyClearedCellCount: segCleared,
                    landmarks: engine.landmarks,
                    interpolationStepMeters: engine.configuration.interpolationStepMeters,
                    maxSegmentJumpMeters: engine.configuration.maxTrackJumpMeters,
                    maxLandmarkUnlockRadiusMeters: engine.configuration.maxLandmarkUnlockRadiusMeters
                )
                journeys.append(journey)
            }
        }

        return GoogleTimelineImportReport(
            detectedFormat: parsed.format,
            importedGroundPoints: totalGroundPoints,
            groundSegmentCount: parsed.groundSegments.count,
            importedFlights: newlyAddedFlights.isEmpty ? parsed.flights : newlyAddedFlights,
            newlyClearedCellCount: totalCleared,
            addedDistanceMeters: totalDistance,
            newlyUnlockedLandmarks: unlockedLandmarks,
            newlyEarnedMedals: earnedMedals,
            newlyIssuedCertificates: issuedCerts,
            journeys: journeys,
            warnings: parsed.warnings
        )
    }

    /// Pure parser returning separated ground route segments and flight records without mutating an engine.
    public static func parse(
        _ data: Data,
        fileName: String? = nil
    ) throws -> (format: GoogleTimelineFormat, groundSegments: [[RoutePoint]], flights: [FlightRecord], warnings: [String]) {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            throw ImportError.invalidEncoding
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isKMLFile = fileName?.lowercased().hasSuffix(".kml") == true || trimmed.hasPrefix("<")

        if isKMLFile {
            return try parseKML(data)
        }

        let jsonObj: Any
        do {
            jsonObj = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw ImportError.unsupportedFormat
        }

        guard let root = jsonObj as? [String: Any] else {
            throw ImportError.unsupportedFormat
        }

        if let segments = root["semanticSegments"] as? [[String: Any]] {
            return try parseSemanticSegments(segments)
        } else if let locations = root["locations"] as? [[String: Any]] {
            return try parseTakeoutRecords(locations)
        } else if let objects = root["timelineObjects"] as? [[String: Any]] {
            return try parseSemanticHistory(objects)
        } else {
            throw ImportError.unsupportedFormat
        }
    }

    // MARK: - Format 1: 2024+ `semanticSegments` JSON

    private static func parseSemanticSegments(
        _ segments: [[String: Any]]
    ) throws -> (GoogleTimelineFormat, [[RoutePoint]], [FlightRecord], [String]) {
        var groundSegments: [[RoutePoint]] = []
        var flights: [FlightRecord] = []
        var warnings: [String] = []

        for seg in segments {
            let segStart = parseISODate(seg["startTime"] as? String)
            let segEnd = parseISODate(seg["endTime"] as? String)

            if let path = seg["timelinePath"] as? [[String: Any]] {
                var points: [RoutePoint] = []
                for entry in path {
                    guard let pointStr = entry["point"] as? String,
                          let coord = parseLatLngString(pointStr) else { continue }
                    let timestamp: Date
                    if let explicit = parseISODate(entry["time"] as? String) {
                        timestamp = explicit
                    } else if let offsetMinutes = parseDouble(entry["durationMinutesOffsetFromStartTime"]),
                              let base = segStart {
                        timestamp = base.addingTimeInterval(offsetMinutes * 60.0)
                    } else {
                        timestamp = segStart ?? Date()
                    }
                    points.append(
                        RoutePoint(
                            coordinate: coord,
                            timestamp: timestamp,
                            startsNewSegment: points.isEmpty
                        )
                    )
                }
                appendSplittingFlights(points, into: &groundSegments, flights: &flights)
            } else if let activity = seg["activity"] as? [String: Any] {
                let startDict = activity["start"] as? [String: Any]
                let endDict = activity["end"] as? [String: Any]
                let startCoord = (startDict?["latLng"] as? String).flatMap(parseLatLngString)
                let endCoord = (endDict?["latLng"] as? String).flatMap(parseLatLngString)
                let topCandidate = activity["topCandidate"] as? [String: Any]
                let activityType = (topCandidate?["type"] as? String)?.uppercased() ?? ""

                if let s = startCoord, let e = endCoord {
                    let t1 = segStart ?? Date()
                    let t2 = segEnd ?? t1.addingTimeInterval(600)
                    if activityType == "FLYING" || isImplicitFlight(from: s, to: e, start: t1, end: t2) {
                        flights.append(makeFlightRecord(from: s, to: e, date: t1))
                    } else {
                        groundSegments.append([
                            RoutePoint(coordinate: s, timestamp: t1, startsNewSegment: true),
                            RoutePoint(coordinate: e, timestamp: max(t1, t2), startsNewSegment: false)
                        ])
                    }
                } else if let s = startCoord {
                    groundSegments.append([
                        RoutePoint(coordinate: s, timestamp: segStart ?? Date(), startsNewSegment: true)
                    ])
                } else {
                    warnings.append("略過一筆缺少起終點座標之活動區段。")
                }
            } else if let visit = seg["visit"] as? [String: Any],
                      let topCandidate = visit["topCandidate"] as? [String: Any],
                      let placeLoc = topCandidate["placeLocation"] as? [String: Any],
                      let latLngStr = placeLoc["latLng"] as? String,
                      let coord = parseLatLngString(latLngStr) {
                groundSegments.append([
                    RoutePoint(coordinate: coord, timestamp: segStart ?? segEnd ?? Date(), startsNewSegment: true)
                ])
            }
        }

        guard !groundSegments.isEmpty || !flights.isEmpty else {
            throw ImportError.noValidData
        }
        return (.semanticSegmentsJSON, groundSegments, flights, warnings)
    }

    // MARK: - Format 2: Legacy Takeout `Records.json`

    private static func parseTakeoutRecords(
        _ locations: [[String: Any]]
    ) throws -> (GoogleTimelineFormat, [[RoutePoint]], [FlightRecord], [String]) {
        var rawPoints: [RoutePoint] = []
        rawPoints.reserveCapacity(locations.count)
        var filteredAccuracyCount = 0

        for loc in locations {
            if let acc = parseDouble(loc["accuracy"]), acc > maxAcceptableAccuracyMeters {
                filteredAccuracyCount += 1
                continue
            }
            let lat: Double?
            let lon: Double?
            if let latE7 = parseDouble(loc["latitudeE7"]), let lonE7 = parseDouble(loc["longitudeE7"]) {
                lat = latE7 / 1e7
                lon = lonE7 / 1e7
            } else {
                lat = parseDouble(loc["latitude"])
                lon = parseDouble(loc["longitude"])
            }
            guard let lat, let lon, isValidCoordinate(lat: lat, lon: lon) else { continue }

            let timestamp: Date
            if let tsStr = loc["timestamp"] as? String, let parsed = parseISODate(tsStr) {
                timestamp = parsed
            } else if let msVal = parseDouble(loc["timestampMs"]) {
                timestamp = Date(timeIntervalSince1970: msVal / 1_000.0)
            } else {
                continue
            }

            let altitude = parseDouble(loc["altitude"]).flatMap { (-500.0...15_000.0).contains($0) ? $0 : nil }
            let accuracy = parseDouble(loc["accuracy"])
            rawPoints.append(
                RoutePoint(
                    coordinate: GeoCoordinate(latitude: lat, longitude: lon),
                    timestamp: timestamp,
                    horizontalAccuracy: accuracy,
                    startsNewSegment: false,
                    altitudeMeters: altitude
                )
            )
        }

        rawPoints.sort { $0.timestamp < $1.timestamp }

        var groundSegments: [[RoutePoint]] = []
        var flights: [FlightRecord] = []
        appendSplittingFlights(rawPoints, into: &groundSegments, flights: &flights)

        var warnings: [String] = []
        if filteredAccuracyCount > 0 {
            warnings.append("已過濾 \(filteredAccuracyCount) 筆誤差超過 500 公尺的低精度定位點。")
        }

        guard !groundSegments.isEmpty || !flights.isEmpty else {
            throw ImportError.noValidData
        }
        return (.takeoutRecordsJSON, groundSegments, flights, warnings)
    }

    // MARK: - Format 3: Legacy Takeout `Semantic Location History` JSON

    private static func parseSemanticHistory(
        _ objects: [[String: Any]]
    ) throws -> (GoogleTimelineFormat, [[RoutePoint]], [FlightRecord], [String]) {
        var groundSegments: [[RoutePoint]] = []
        var flights: [FlightRecord] = []

        for obj in objects {
            if let visit = obj["placeVisit"] as? [String: Any],
               let location = visit["location"] as? [String: Any],
               let coord = parseE7Location(location) {
                let duration = visit["duration"] as? [String: Any]
                let ts = parseDurationDate(duration, start: true) ?? Date()
                groundSegments.append([
                    RoutePoint(coordinate: coord, timestamp: ts, startsNewSegment: true)
                ])
            } else if let activity = obj["activitySegment"] as? [String: Any] {
                let duration = activity["duration"] as? [String: Any]
                let startDate = parseDurationDate(duration, start: true) ?? Date()
                let endDate = parseDurationDate(duration, start: false) ?? startDate.addingTimeInterval(600)
                let activityType = (activity["activityType"] as? String)?.uppercased() ?? ""

                let startCoord = (activity["startLocation"] as? [String: Any]).flatMap(parseE7Location)
                let endCoord = (activity["endLocation"] as? [String: Any]).flatMap(parseE7Location)

                if let s = startCoord, let e = endCoord,
                   (activityType == "FLYING" || isImplicitFlight(from: s, to: e, start: startDate, end: endDate)) {
                    flights.append(makeFlightRecord(from: s, to: e, date: startDate))
                    continue
                }

                var points: [RoutePoint] = []
                if let simplified = activity["simplifiedRawPath"] as? [String: Any],
                   let rawPts = simplified["points"] as? [[String: Any]] {
                    for p in rawPts {
                        guard let coord = parseE7Location(p) else { continue }
                        let t = (p["timestamp"] as? String).flatMap(parseISODate)
                            ?? parseDouble(p["timestampMs"]).map { Date(timeIntervalSince1970: $0 / 1_000.0) }
                            ?? startDate
                        points.append(RoutePoint(coordinate: coord, timestamp: t, startsNewSegment: points.isEmpty))
                    }
                } else if let waypointPath = activity["waypointPath"] as? [String: Any],
                          let waypoints = waypointPath["waypoints"] as? [[String: Any]] {
                    let count = max(1, waypoints.count - 1)
                    let span = max(1.0, endDate.timeIntervalSince(startDate))
                    for (idx, wp) in waypoints.enumerated() {
                        guard let coord = parseE7Location(wp) else { continue }
                        let t = startDate.addingTimeInterval(span * Double(idx) / Double(count))
                        points.append(RoutePoint(coordinate: coord, timestamp: t, startsNewSegment: points.isEmpty))
                    }
                }

                if points.isEmpty {
                    if let s = startCoord {
                        points.append(RoutePoint(coordinate: s, timestamp: startDate, startsNewSegment: true))
                    }
                    if let e = endCoord {
                        points.append(RoutePoint(coordinate: e, timestamp: max(startDate, endDate), startsNewSegment: points.isEmpty))
                    }
                }
                appendSplittingFlights(points, into: &groundSegments, flights: &flights)
            }
        }

        guard !groundSegments.isEmpty || !flights.isEmpty else {
            throw ImportError.noValidData
        }
        return (.semanticHistoryJSON, groundSegments, flights, [])
    }

    // MARK: - Format 4: KML (`XMLParser`)

    private static func parseKML(
        _ data: Data
    ) throws -> (GoogleTimelineFormat, [[RoutePoint]], [FlightRecord], [String]) {
        let delegate = KMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else {
            throw ImportError.unsupportedFormat
        }

        var groundSegments: [[RoutePoint]] = []
        var flights: [FlightRecord] = []

        for (rawSeg, isFlyingFlag) in delegate.segments {
            if isFlyingFlag && rawSeg.count >= 2 {
                let p0 = rawSeg[0]
                let p1 = rawSeg[rawSeg.count - 1]
                flights.append(makeFlightRecord(from: p0.coordinate, to: p1.coordinate, date: p0.timestamp))
                continue
            }
            if rawSeg.count == 2 {
                let p0 = rawSeg[0]
                let p1 = rawSeg[1]
                if isImplicitFlight(from: p0.coordinate, to: p1.coordinate, start: p0.timestamp, end: p1.timestamp) {
                    flights.append(makeFlightRecord(from: p0.coordinate, to: p1.coordinate, date: p0.timestamp))
                    continue
                }
            }
            appendSplittingFlights(rawSeg, into: &groundSegments, flights: &flights)
        }

        guard !groundSegments.isEmpty || !flights.isEmpty else {
            throw ImportError.noValidData
        }
        return (.kml, groundSegments, flights, [])
    }

    private final class KMLParserDelegate: NSObject, XMLParserDelegate {
        var segments: [([RoutePoint], Bool)] = []

        private var inPlacemark = false
        private var inGxTrack = false
        private var inLineString = false
        private var inPoint = false
        private var currentElement = ""
        private var textBuffer = ""

        private var placemarkTimestamp: Date?
        private var placemarkIsFlying = false
        private var trackWhens: [Date] = []
        private var trackCoords: [(GeoCoordinate, Double?)] = []

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            let tag = (qName ?? elementName).lowercased()
            currentElement = tag
            textBuffer = ""

            switch tag {
            case "placemark":
                inPlacemark = true
                placemarkTimestamp = nil
                placemarkIsFlying = false
            case "gx:track", "track":
                inGxTrack = true
                trackWhens.removeAll(keepingCapacity: true)
                trackCoords.removeAll(keepingCapacity: true)
            case "linestring":
                inLineString = true
            case "point":
                inPoint = true
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            textBuffer += string
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            let tag = (qName ?? elementName).lowercased()
            let trimmed = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)

            if inPlacemark && tag == "name" {
                if trimmed.uppercased().contains("FLYING") || trimmed.contains("飛行") {
                    placemarkIsFlying = true
                }
            } else if tag == "begin" || (tag == "when" && !inGxTrack) {
                if let parsed = GoogleTimelineImporter.parseISODate(trimmed) {
                    placemarkTimestamp = placemarkTimestamp ?? parsed
                }
            } else if inGxTrack && tag == "when" {
                trackWhens.append(GoogleTimelineImporter.parseISODate(trimmed) ?? Date())
            } else if inGxTrack && (tag == "gx:coord" || tag == "coord") {
                let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 2,
                   let lon = Double(parts[0]),
                   let lat = Double(parts[1]),
                   GoogleTimelineImporter.isValidCoordinate(lat: lat, lon: lon) {
                    let alt = parts.count >= 3 ? Double(parts[2]) : nil
                    trackCoords.append((GeoCoordinate(latitude: lat, longitude: lon), alt))
                }
            } else if inGxTrack && (tag == "gx:track" || tag == "track") {
                inGxTrack = false
                if !trackCoords.isEmpty {
                    let fallbackBase = placemarkTimestamp ?? Date()
                    var pts: [RoutePoint] = []
                    for (idx, item) in trackCoords.enumerated() {
                        let ts = idx < trackWhens.count ? trackWhens[idx] : fallbackBase.addingTimeInterval(Double(idx) * 10.0)
                        pts.append(
                            RoutePoint(
                                coordinate: item.0,
                                timestamp: ts,
                                startsNewSegment: pts.isEmpty,
                                altitudeMeters: item.1
                            )
                        )
                    }
                    segments.append((pts, placemarkIsFlying))
                }
            } else if (inLineString || inPoint) && tag == "coordinates" {
                let tokens = trimmed.split(whereSeparator: { $0.isWhitespace })
                let baseDate = placemarkTimestamp ?? Date()
                var pts: [RoutePoint] = []
                for (idx, token) in tokens.enumerated() {
                    let comps = token.split(separator: ",")
                    guard comps.count >= 2,
                          let lon = Double(comps[0]),
                          let lat = Double(comps[1]),
                          GoogleTimelineImporter.isValidCoordinate(lat: lat, lon: lon) else { continue }
                    let alt = comps.count >= 3 ? Double(comps[2]) : nil
                    pts.append(
                        RoutePoint(
                            coordinate: GeoCoordinate(latitude: lat, longitude: lon),
                            timestamp: baseDate.addingTimeInterval(Double(idx) * 10.0),
                            startsNewSegment: pts.isEmpty,
                            altitudeMeters: alt
                        )
                    )
                }
                if !pts.isEmpty {
                    segments.append((pts, placemarkIsFlying))
                }
            } else if tag == "linestring" {
                inLineString = false
            } else if tag == "point" {
                inPoint = false
            } else if tag == "placemark" {
                inPlacemark = false
                placemarkIsFlying = false
            }

            currentElement = ""
            textBuffer = ""
        }
    }

    // MARK: - Flight Splitting & Shared Helpers

    private static func appendSplittingFlights(
        _ points: [RoutePoint],
        into groundSegments: inout [[RoutePoint]],
        flights: inout [FlightRecord]
    ) {
        guard !points.isEmpty else { return }
        var current: [RoutePoint] = []

        for pt in points {
            if let prev = current.last {
                let dist = prev.coordinate.distance(to: pt.coordinate)
                let dt = pt.timestamp.timeIntervalSince(prev.timestamp)
                if isImplicitFlight(distanceMeters: dist, dtSeconds: dt) {
                    if !current.isEmpty {
                        groundSegments.append(current)
                        current = []
                    }
                    flights.append(makeFlightRecord(from: prev.coordinate, to: pt.coordinate, date: prev.timestamp))
                    current.append(
                        RoutePoint(
                            coordinate: pt.coordinate,
                            timestamp: pt.timestamp,
                            horizontalAccuracy: pt.horizontalAccuracy,
                            startsNewSegment: true,
                            altitudeMeters: pt.altitudeMeters,
                            speedMetersPerSecond: pt.speedMetersPerSecond
                        )
                    )
                    continue
                } else if dist > 5_000.0 || dt > 1_800.0 {
                    if !current.isEmpty {
                        groundSegments.append(current)
                        current = []
                    }
                    current.append(
                        RoutePoint(
                            coordinate: pt.coordinate,
                            timestamp: pt.timestamp,
                            horizontalAccuracy: pt.horizontalAccuracy,
                            startsNewSegment: true,
                            altitudeMeters: pt.altitudeMeters,
                            speedMetersPerSecond: pt.speedMetersPerSecond
                        )
                    )
                    continue
                }
            }
            current.append(
                RoutePoint(
                    coordinate: pt.coordinate,
                    timestamp: pt.timestamp,
                    horizontalAccuracy: pt.horizontalAccuracy,
                    startsNewSegment: current.isEmpty,
                    altitudeMeters: pt.altitudeMeters,
                    speedMetersPerSecond: pt.speedMetersPerSecond
                )
            )
        }

        if !current.isEmpty {
            groundSegments.append(current)
        }
    }

    private static func isImplicitFlight(from start: GeoCoordinate, to end: GeoCoordinate, start t1: Date, end t2: Date) -> Bool {
        let dist = start.distance(to: end)
        let dt = t2.timeIntervalSince(t1)
        return isImplicitFlight(distanceMeters: dist, dtSeconds: dt)
    }

    private static func isImplicitFlight(distanceMeters: Double, dtSeconds: TimeInterval) -> Bool {
        guard distanceMeters > flightSplitDistanceMeters else { return false }
        guard dtSeconds > 0 else { return false }
        let kmh = (distanceMeters / dtSeconds) * 3.6
        return kmh > flightSplitSpeedKmh
    }

    private static func makeFlightRecord(
        from departure: GeoCoordinate,
        to arrival: GeoCoordinate,
        date: Date
    ) -> FlightRecord {
        let depInfo = resolveFlightEndpoint(departure)
        let arrInfo = resolveFlightEndpoint(arrival)
        return FlightRecord(
            departureCode: depInfo.code,
            departureName: depInfo.name,
            departureCoordinate: depInfo.coordinate,
            arrivalCode: arrInfo.code,
            arrivalName: arrInfo.name,
            arrivalCoordinate: arrInfo.coordinate,
            flightDate: date,
            flightNumber: nil,
            airline: "Google 時間軸航段"
        )
    }

    private static func resolveFlightEndpoint(_ coordinate: GeoCoordinate) -> (code: String, name: String, coordinate: GeoCoordinate) {
        var nearestAirport: (Airport, Double)?
        for airport in AirportCatalog.all {
            let d = coordinate.distance(to: airport.coordinate)
            if d <= airportSnapRadiusMeters {
                if let current = nearestAirport {
                    if d < current.1 {
                        nearestAirport = (airport, d)
                    }
                } else {
                    nearestAirport = (airport, d)
                }
            }
        }
        if let (airport, _) = nearestAirport {
            return (airport.code, airport.name, airport.coordinate)
        }
        if let resolved = CountryResolver.shared.resolve(coordinate) {
            return (resolved.isoCode, resolved.localizedName, coordinate)
        }
        return ("GPS", coordinate.formattedDecimal, coordinate)
    }

    private static func parseLatLngString(_ raw: String) -> GeoCoordinate? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.lowercased().hasPrefix("geo:") {
            cleaned = String(cleaned.dropFirst(4))
        }
        cleaned = cleaned.replacingOccurrences(of: "°", with: "")
        let parts = cleaned.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count >= 2,
              let lat = Double(parts[0]),
              let lon = Double(parts[1]),
              isValidCoordinate(lat: lat, lon: lon) else {
            return nil
        }
        return GeoCoordinate(latitude: lat, longitude: lon)
    }

    private static func parseE7Location(_ dict: [String: Any]) -> GeoCoordinate? {
        let lat: Double?
        let lon: Double?
        if let e7Lat = parseDouble(dict["latitudeE7"]), let e7Lon = parseDouble(dict["longitudeE7"]) {
            lat = e7Lat / 1e7
            lon = e7Lon / 1e7
        } else if let e7Lat = parseDouble(dict["latE7"]), let e7Lon = parseDouble(dict["lngE7"]) {
            lat = e7Lat / 1e7
            lon = e7Lon / 1e7
        } else {
            lat = parseDouble(dict["latitude"]) ?? parseDouble(dict["lat"])
            lon = parseDouble(dict["longitude"]) ?? parseDouble(dict["lng"]) ?? parseDouble(dict["lon"])
        }
        guard let lat, let lon, isValidCoordinate(lat: lat, lon: lon) else { return nil }
        return GeoCoordinate(latitude: lat, longitude: lon)
    }

    private static func parseDurationDate(_ duration: [String: Any]?, start: Bool) -> Date? {
        guard let duration else { return nil }
        let isoKey = start ? "startTimestamp" : "endTimestamp"
        let msKey = start ? "startTimestampMs" : "endTimestampMs"
        if let str = duration[isoKey] as? String, let d = parseISODate(str) {
            return d
        }
        if let ms = parseDouble(duration[msKey]) {
            return Date(timeIntervalSince1970: ms / 1_000.0)
        }
        return nil
    }

    private static func isValidCoordinate(lat: Double, lon: Double) -> Bool {
        lat.isFinite && lon.isFinite &&
        (-90.0...90.0).contains(lat) &&
        (-180.0...180.0).contains(lon) &&
        !(lat == 0.0 && lon == 0.0)
    }

    private static func parseDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d.isFinite ? d : nil }
        if let i = value as? Int { return Double(i) }
        if let s = value as? String, let d = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)), d.isFinite {
            return d
        }
        return nil
    }

    private static func parseISODate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFrac.date(from: raw) { return d }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: raw)
    }
}
