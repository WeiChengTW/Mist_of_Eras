import Foundation

/// Detailed summary produced when importing a GPX or CSV track into `FogOfWarEngine`.
public struct ImportReport: Sendable, Hashable {
    public let importedPointCount: Int
    public let segmentCount: Int
    public let newlyClearedCellCount: Int
    public let addedDistanceMeters: Double
    public let addedAreaSquareMeters: Double
    public let newlyUnlockedLandmarks: [HistoricalLandmark]
    public let newlyEarnedMedals: [Medal]
    public let newlyIssuedCertificates: [Certificate]
    public let journeyRecord: JourneyRecord?
    public let warnings: [String]

    public init(
        importedPointCount: Int,
        segmentCount: Int,
        newlyClearedCellCount: Int,
        addedDistanceMeters: Double,
        addedAreaSquareMeters: Double,
        newlyUnlockedLandmarks: [HistoricalLandmark],
        newlyEarnedMedals: [Medal],
        newlyIssuedCertificates: [Certificate],
        journeyRecord: JourneyRecord? = nil,
        warnings: [String] = []
    ) {
        self.importedPointCount = importedPointCount
        self.segmentCount = segmentCount
        self.newlyClearedCellCount = newlyClearedCellCount
        self.addedDistanceMeters = addedDistanceMeters
        self.addedAreaSquareMeters = addedAreaSquareMeters
        self.newlyUnlockedLandmarks = newlyUnlockedLandmarks
        self.newlyEarnedMedals = newlyEarnedMedals
        self.newlyIssuedCertificates = newlyIssuedCertificates
        self.journeyRecord = journeyRecord
        self.warnings = warnings
    }
}

/// Errors raised during GPX or CSV parsing and import.
public enum TrackImportError: Error, Sendable, LocalizedError, Equatable {
    case invalidEncoding
    case malformedXML(String)
    case missingHeader
    case missingRequiredColumns
    case noValidCoordinates

    public var errorDescription: String? {
        switch self {
        case .invalidEncoding:
            return "檔案編碼無法辨識，請確認為 UTF-8 格式。"
        case .malformedXML(let detail):
            return "GPX XML 格式解析失敗：\(detail)"
        case .missingHeader:
            return "CSV 檔案缺少標題列。"
        case .missingRequiredColumns:
            return "CSV 缺少必要的經緯度欄位（lat / lon 或 latitude / longitude）。"
        case .noValidCoordinates:
            return "檔案中找不到任何有效的地理座標點。"
        }
    }
}

/// Parsed GPX track structure consisting of disconnected segments and standalone waypoints.
public struct GPXDocument: Sendable, Hashable {
    public let name: String?
    public let segments: [[RoutePoint]]
    public let waypoints: [RoutePoint]
    public let warnings: [String]

    public var totalPointCount: Int {
        segments.reduce(0) { $0 + $1.count } + waypoints.count
    }

    public init(
        name: String? = nil,
        segments: [[RoutePoint]] = [],
        waypoints: [RoutePoint] = [],
        warnings: [String] = []
    ) {
        self.name = name
        self.segments = segments
        self.waypoints = waypoints
        self.warnings = warnings
    }
}

/// Strict, Foundation-only GPX 1.0/1.1 parser, importer, and exporter.
public enum GPXCodec {

    /// Built-in sample Taipei heritage tour GPX (2 disconnected segments) for one-tap simulator testing.
    public static let sampleTaipeiTourGPX: String = """
    <?xml version="1.0" encoding="UTF-8"?>
    <gpx version="1.1" creator="MistOfEras" xmlns="http://www.topografix.com/GPX/1/1">
      <metadata>
        <name>臺北歷史小旅行範例路線</name>
      </metadata>
      <trk>
        <name>北門至大稻埕暨博愛特區巡禮</name>
        <trkseg>
          <trkpt lat="25.04765" lon="121.51115"><time>2026-10-10T01:00:00Z</time></trkpt>
          <trkpt lat="25.04715" lon="121.51065"><time>2026-10-10T01:01:00Z</time></trkpt>
          <trkpt lat="25.04680" lon="121.51035"><time>2026-10-10T01:02:00Z</time></trkpt>
          <trkpt lat="25.04990" lon="121.51040"><time>2026-10-10T01:06:00Z</time></trkpt>
          <trkpt lat="25.05280" lon="121.50990"><time>2026-10-10T01:10:00Z</time></trkpt>
          <trkpt lat="25.05580" lon="121.50970"><time>2026-10-10T01:14:00Z</time></trkpt>
        </trkseg>
        <trkseg>
          <trkpt lat="25.04005" lon="121.51195"><time>2026-10-10T02:00:00Z</time></trkpt>
          <trkpt lat="25.03790" lon="121.51020"><time>2026-10-10T02:04:00Z</time></trkpt>
          <trkpt lat="25.03575" lon="121.50820"><time>2026-10-10T02:08:00Z</time></trkpt>
        </trkseg>
      </trk>
    </gpx>
    """

    /// Parses GPX XML string into `GPXDocument`.
    public static func parse(_ gpxString: String, defaultBaseDate: Date = Date()) throws -> GPXDocument {
        guard let data = gpxString.data(using: .utf8) else {
            throw TrackImportError.invalidEncoding
        }
        return try parse(data: data, defaultBaseDate: defaultBaseDate)
    }

    /// Parses GPX XML `Data` into `GPXDocument`.
    public static func parse(data: Data, defaultBaseDate: Date = Date()) throws -> GPXDocument {
        let delegate = GPXParserDelegate(defaultBaseDate: defaultBaseDate)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false

        guard parser.parse() else {
            let reason = delegate.parseErrorDescription ?? parser.parserError?.localizedDescription ?? "Unknown XML error"
            throw TrackImportError.malformedXML(reason)
        }

        let doc = delegate.buildDocument()
        guard doc.totalPointCount > 0 else {
            throw TrackImportError.noValidCoordinates
        }
        return doc
    }

    /// Parses and imports a GPX string into `engine`, automatically inserting `markTrackBreak()` per `<trkseg>`/`<rte>`/`<wpt>`.
    @discardableResult
    public static func importGPX(
        _ gpxString: String,
        into engine: FogOfWarEngine,
        defaultBaseDate: Date = Date()
    ) throws -> ImportReport {
        let doc = try parse(gpxString, defaultBaseDate: defaultBaseDate)
        return applyDocument(doc, into: engine)
    }

    /// Parses and imports GPX `Data` into `engine`.
    @discardableResult
    public static func importGPX(
        data: Data,
        into engine: FogOfWarEngine,
        defaultBaseDate: Date = Date()
    ) throws -> ImportReport {
        let doc = try parse(data: data, defaultBaseDate: defaultBaseDate)
        return applyDocument(doc, into: engine)
    }

    /// Exports `progress.routeHistory` into valid GPX 1.1 XML, splitting `<trkseg>` whenever `startsNewSegment == true`.
    public static func exportGPX(
        from progress: ExplorerProgress,
        trackName: String = "時代迷霧探索軌跡"
    ) -> String {
        var lines: [String] = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            #"<gpx version="1.1" creator="MistOfEras" xmlns="http://www.topografix.com/GPX/1/1">"#,
            "  <metadata>",
            "    <name>\(xmlEscaped(trackName))</name>",
            "    <time>\(iso8601String(from: progress.lastUpdatedAt))</time>",
            "  </metadata>",
            "  <trk>",
            "    <name>\(xmlEscaped(trackName))</name>"
        ]

        if !progress.routeHistory.isEmpty {
            var currentSegmentOpen = false
            for (index, point) in progress.routeHistory.enumerated() {
                if index == 0 || point.startsNewSegment {
                    if currentSegmentOpen {
                        lines.append("    </trkseg>")
                    }
                    lines.append("    <trkseg>")
                    currentSegmentOpen = true
                }
                let latStr = String(format: "%.7f", point.coordinate.latitude)
                let lonStr = String(format: "%.7f", point.coordinate.longitude)
                let timeStr = iso8601String(from: point.timestamp)
                lines.append(#"      <trkpt lat="\#(latStr)" lon="\#(lonStr)"><time>\#(timeStr)</time></trkpt>"#)
            }
            if currentSegmentOpen {
                lines.append("    </trkseg>")
            }
        }

        lines.append("  </trk>")
        lines.append("</gpx>")
        return lines.joined(separator: "\n")
    }

    // MARK: - Internal Application & Date Helpers

    static func applyDocument(
        _ document: GPXDocument,
        into engine: FogOfWarEngine,
        source: JourneySource = .gpxImport
    ) -> ImportReport {
        // Ensure subsequent live GPS/virtual updates never interpolate from the end of an imported file.
        defer { engine.markTrackBreak() }

        var clearedCount = 0
        var addedDistance = 0.0
        var addedArea = 0.0
        var unlockedLandmarks: [HistoricalLandmark] = []
        var earnedMedals: [Medal] = []
        var issuedCertificates: [Certificate] = []
        var importedRoutePoints: [RoutePoint] = []

        var totalPoints = 0
        var segmentCount = 0

        for segment in document.segments where !segment.isEmpty {
            segmentCount += 1
            engine.markTrackBreak()
            for (idx, point) in segment.enumerated() {
                totalPoints += 1
                importedRoutePoints.append(
                    RoutePoint(
                        id: point.id,
                        coordinate: point.coordinate,
                        timestamp: point.timestamp,
                        horizontalAccuracy: point.horizontalAccuracy,
                        startsNewSegment: idx == 0,
                        altitudeMeters: point.altitudeMeters,
                        speedMetersPerSecond: point.speedMetersPerSecond
                    )
                )
                let result = engine.processLocation(
                    point.coordinate,
                    timestamp: point.timestamp,
                    accuracy: point.horizontalAccuracy,
                    altitudeMeters: point.altitudeMeters,
                    speedMetersPerSecond: point.speedMetersPerSecond
                )
                clearedCount += result.newlyClearedCells.count
                addedDistance += result.addedDistanceMeters
                addedArea += result.addedAreaSquareMeters
                unlockedLandmarks.append(contentsOf: result.newlyUnlockedLandmarks)
                earnedMedals.append(contentsOf: result.newlyEarnedMedals)
                issuedCertificates.append(contentsOf: result.newlyIssuedCertificates)
            }
        }

        for waypoint in document.waypoints {
            segmentCount += 1
            totalPoints += 1
            engine.markTrackBreak()
            importedRoutePoints.append(
                RoutePoint(
                    id: waypoint.id,
                    coordinate: waypoint.coordinate,
                    timestamp: waypoint.timestamp,
                    horizontalAccuracy: waypoint.horizontalAccuracy,
                    startsNewSegment: true,
                    altitudeMeters: waypoint.altitudeMeters,
                    speedMetersPerSecond: waypoint.speedMetersPerSecond
                )
            )
            let result = engine.processLocation(
                waypoint.coordinate,
                timestamp: waypoint.timestamp,
                accuracy: waypoint.horizontalAccuracy,
                altitudeMeters: waypoint.altitudeMeters,
                speedMetersPerSecond: waypoint.speedMetersPerSecond
            )
            clearedCount += result.newlyClearedCells.count
            addedDistance += result.addedDistanceMeters
            addedArea += result.addedAreaSquareMeters
            unlockedLandmarks.append(contentsOf: result.newlyUnlockedLandmarks)
            earnedMedals.append(contentsOf: result.newlyEarnedMedals)
            issuedCertificates.append(contentsOf: result.newlyIssuedCertificates)
        }

        let journeyRecord: JourneyRecord? = importedRoutePoints.isEmpty ? nil : JourneyAnalyzer.buildJourneyRecord(
            title: document.name,
            source: source,
            routePoints: importedRoutePoints,
            newlyClearedCellCount: clearedCount,
            landmarks: engine.landmarks,
            interpolationStepMeters: engine.configuration.interpolationStepMeters,
            maxSegmentJumpMeters: engine.configuration.maxTrackJumpMeters
        )

        return ImportReport(
            importedPointCount: totalPoints,
            segmentCount: segmentCount,
            newlyClearedCellCount: clearedCount,
            addedDistanceMeters: addedDistance,
            addedAreaSquareMeters: addedArea,
            newlyUnlockedLandmarks: unlockedLandmarks,
            newlyEarnedMedals: earnedMedals,
            newlyIssuedCertificates: issuedCertificates,
            journeyRecord: journeyRecord,
            warnings: document.warnings
        )
    }

    static func parseISO8601Date(_ raw: String) -> Date? {
        DateFormatterCache.shared.parse(raw)
    }

    private static func iso8601String(from date: Date) -> String {
        DateFormatterCache.shared.formatISO8601(date)
    }

    private static func xmlEscaped(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

/// Thread-safe cached date formatters for fast multi-thousand-point GPX/CSV parsing.
private final class DateFormatterCache: @unchecked Sendable {
    static let shared = DateFormatterCache()

    private let lock = NSLock()
    private let fractionalISO: ISO8601DateFormatter
    private let standardISO: ISO8601DateFormatter
    private let spaceFormatters: [DateFormatter]

    private init() {
        let frac = ISO8601DateFormatter()
        frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.fractionalISO = frac

        let std = ISO8601DateFormatter()
        std.formatOptions = [.withInternetDateTime]
        self.standardISO = std

        let formats = ["yyyy-MM-dd HH:mm:ss", "yyyy/MM/dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss"]
        self.spaceFormatters = formats.map { fmt in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.timeZone = TimeZone(secondsFromGMT: 0)
            df.dateFormat = fmt
            return df
        }
    }

    func parse(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        lock.lock()
        defer { lock.unlock() }

        if let date = fractionalISO.date(from: trimmed) {
            return date
        }
        if let date = standardISO.date(from: trimmed) {
            return date
        }
        for formatter in spaceFormatters {
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    func formatISO8601(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return standardISO.string(from: date)
    }
}

// MARK: - XMLParser Delegate

private final class GPXParserDelegate: NSObject, XMLParserDelegate {
    private let defaultBaseDate: Date
    private var syntheticElapsedSeconds: TimeInterval = 0
    private var lastSyntheticCoordinate: GeoCoordinate?

    private var documentName: String?
    private var segments: [[RoutePoint]] = []
    private var currentSegment: [RoutePoint] = []
    private var currentRoute: [RoutePoint] = []
    private var waypoints: [RoutePoint] = []
    private var warnings: [String] = []
    var parseErrorDescription: String?

    private enum ActivePointKind {
        case trackPoint
        case routePoint
        case waypoint
    }

    private var inMetadata = false
    private var inTrack = false
    private var inTrackSegment = false
    private var inRoute = false
    private var activePointKind: ActivePointKind?
    private var activeCoordinate: GeoCoordinate?
    private var activeTimestamp: Date?
    private var currentElementName: String = ""
    private var textBuffer: String = ""

    init(defaultBaseDate: Date) {
        self.defaultBaseDate = defaultBaseDate
    }

    func buildDocument() -> GPXDocument {
        GPXDocument(
            name: documentName,
            segments: segments,
            waypoints: waypoints,
            warnings: warnings
        )
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let tag = localTagName(elementName)
        currentElementName = tag
        textBuffer = ""

        switch tag {
        case "metadata":
            inMetadata = true
        case "trk":
            inTrack = true
        case "trkseg":
            inTrackSegment = true
            currentSegment = []
        case "rte":
            inRoute = true
            currentRoute = []
        case "trkpt":
            beginPoint(.trackPoint, attributes: attributeDict)
        case "rtept":
            beginPoint(.routePoint, attributes: attributeDict)
        case "wpt":
            beginPoint(.waypoint, attributes: attributeDict)
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        textBuffer.append(string)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let tag = localTagName(elementName)
        let trimmed = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)

        switch tag {
        case "name":
            if !trimmed.isEmpty && (inMetadata || inTrack || inRoute) && documentName == nil {
                documentName = trimmed
            }
        case "time":
            if activePointKind != nil && !trimmed.isEmpty {
                if let parsed = GPXCodec.parseISO8601Date(trimmed) {
                    activeTimestamp = parsed
                } else {
                    warnings.append("無法解析時間格式：\(trimmed)，已改用序列時間戳。")
                }
            }
        case "trkpt", "rtept", "wpt":
            finishActivePoint()
        case "trkseg":
            if !currentSegment.isEmpty {
                segments.append(currentSegment)
            }
            currentSegment = []
            inTrackSegment = false
        case "trk":
            if !currentSegment.isEmpty {
                segments.append(currentSegment)
                currentSegment = []
            }
            inTrack = false
        case "rte":
            if !currentRoute.isEmpty {
                segments.append(currentRoute)
            }
            currentRoute = []
            inRoute = false
        case "metadata":
            inMetadata = false
        default:
            break
        }

        textBuffer = ""
        currentElementName = ""
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        parseErrorDescription = parseError.localizedDescription
    }

    private func beginPoint(_ kind: ActivePointKind, attributes: [String: String]) {
        activePointKind = kind
        activeTimestamp = nil

        var latValue: Double?
        var lonValue: Double?
        for (key, value) in attributes {
            let lowered = key.lowercased()
            if lowered == "lat" {
                latValue = Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
            } else if lowered == "lon" {
                lonValue = Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        if let lat = latValue, let lon = lonValue,
           lat.isFinite, lon.isFinite,
           lat >= -90.0, lat <= 90.0,
           lon >= -180.0, lon <= 180.0 {
            activeCoordinate = GeoCoordinate(latitude: lat, longitude: lon)
        } else {
            activeCoordinate = nil
            warnings.append("略過無效經緯度座標點。")
        }
    }

    private func finishActivePoint() {
        defer {
            activePointKind = nil
            activeCoordinate = nil
            activeTimestamp = nil
        }
        guard let kind = activePointKind, let coord = activeCoordinate else { return }

        let timestamp: Date
        if let activeTimestamp {
            timestamp = activeTimestamp
        } else {
            if let prevCoord = lastSyntheticCoordinate {
                syntheticElapsedSeconds += max(1.0, prevCoord.distance(to: coord) / 1.5)
            }
            lastSyntheticCoordinate = coord
            timestamp = defaultBaseDate.addingTimeInterval(syntheticElapsedSeconds)
        }
        let point = RoutePoint(coordinate: coord, timestamp: timestamp)

        switch kind {
        case .trackPoint:
            if inTrackSegment {
                currentSegment.append(point)
            } else {
                // Tolerate <trkpt> directly under <trk> without <trkseg>
                currentSegment.append(point)
            }
        case .routePoint:
            currentRoute.append(point)
        case .waypoint:
            waypoints.append(point)
        }
    }

    private func localTagName(_ elementName: String) -> String {
        let stripped = elementName.split(separator: ":").last.map(String.init) ?? elementName
        return stripped.lowercased()
    }
}
