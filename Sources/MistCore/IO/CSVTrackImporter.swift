import Foundation

/// Flexible CSV track & flight-log importer supporting standard coordinate headers.
public enum CSVTrackImporter {

    /// Parses CSV text into disconnected segments of `RoutePoint`.
    /// Recognizes `lat`/`latitude`, `lon`/`lng`/`longitude`, optional `time`/`timestamp`/`date`/`utc`,
    /// optional `segment`/`seg`/`track`/`track_id`, and optional `accuracy`.
    public static func parse(
        _ csvString: String,
        defaultBaseDate: Date = Date()
    ) throws -> (segments: [[RoutePoint]], warnings: [String]) {
        let rawLines = csvString
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { String($0) }

        guard let headerLine = rawLines.first else {
            throw TrackImportError.missingHeader
        }

        let headers = parseCSVRow(headerLine).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        guard let latIndex = headers.firstIndex(where: { $0 == "lat" || $0 == "latitude" }),
              let lonIndex = headers.firstIndex(where: { $0 == "lon" || $0 == "lng" || $0 == "longitude" }) else {
            throw TrackImportError.missingRequiredColumns
        }

        let timeIndex = headers.firstIndex(where: { ["time", "timestamp", "date", "utc", "datetime"].contains($0) })
        let segmentIndex = headers.firstIndex(where: { ["segment", "seg", "track", "track_id", "segment_id"].contains($0) })
        let accuracyIndex = headers.firstIndex(where: { ["accuracy", "horizontal_accuracy", "hdop"].contains($0) })
        let altitudeIndex = headers.firstIndex(where: { ["altitude", "alt", "ele", "elevation"].contains($0) })
        let speedIndex = headers.firstIndex(where: { ["speed", "velocity", "spd"].contains($0) })

        var segments: [[RoutePoint]] = []
        var currentSegment: [RoutePoint] = []
        var lastSegmentKey: String?
        var warnings: [String] = []
        var syntheticElapsedSeconds: TimeInterval = 0
        var lastSyntheticCoordinate: GeoCoordinate?

        for (lineOffset, line) in rawLines.dropFirst().enumerated() {
            let row = parseCSVRow(line)
            let maxRequired = max(latIndex, lonIndex)
            guard row.count > maxRequired else {
                warnings.append("第 \(lineOffset + 2) 列欄位數不足，已略過。")
                continue
            }

            let latStr = row[latIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            let lonStr = row[lonIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            guard let lat = Double(latStr), let lon = Double(lonStr),
                  lat.isFinite, lon.isFinite,
                  lat >= -90.0, lat <= 90.0,
                  lon >= -180.0, lon <= 180.0 else {
                warnings.append("第 \(lineOffset + 2) 列經緯度無效，已略過。")
                continue
            }

            let segKey: String? = if let segmentIndex, segmentIndex < row.count {
                row[segmentIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                nil
            }

            if let segKey, let prevSeg = lastSegmentKey, segKey != prevSeg, !currentSegment.isEmpty {
                segments.append(currentSegment)
                currentSegment = []
            }
            if let segKey {
                lastSegmentKey = segKey
            }

            let coord = GeoCoordinate(latitude: lat, longitude: lon)
            let timestamp: Date
            if let timeIndex, timeIndex < row.count {
                let rawTime = row[timeIndex].trimmingCharacters(in: .whitespacesAndNewlines)
                if let parsed = GPXCodec.parseISO8601Date(rawTime) {
                    timestamp = parsed
                } else if let unix = Double(rawTime), unix.isFinite {
                    timestamp = Date(timeIntervalSince1970: unix)
                } else {
                    if let prevCoord = lastSyntheticCoordinate {
                        syntheticElapsedSeconds += max(1.0, prevCoord.distance(to: coord) / 1.5)
                    }
                    lastSyntheticCoordinate = coord
                    timestamp = defaultBaseDate.addingTimeInterval(syntheticElapsedSeconds)
                    if !rawTime.isEmpty {
                        warnings.append("第 \(lineOffset + 2) 列時間格式無法辨識，已使用序列時間。")
                    }
                }
            } else {
                if let prevCoord = lastSyntheticCoordinate {
                    syntheticElapsedSeconds += max(1.0, prevCoord.distance(to: coord) / 1.5)
                }
                lastSyntheticCoordinate = coord
                timestamp = defaultBaseDate.addingTimeInterval(syntheticElapsedSeconds)
            }

            let accuracy: Double? = finiteDouble(in: row, at: accuracyIndex)
            let altitude: Double? = finiteDouble(in: row, at: altitudeIndex)
            let speed: Double? = finiteDouble(in: row, at: speedIndex)

            currentSegment.append(
                RoutePoint(
                    coordinate: coord,
                    timestamp: timestamp,
                    horizontalAccuracy: accuracy,
                    altitudeMeters: altitude,
                    speedMetersPerSecond: speed
                )
            )
        }

        if !currentSegment.isEmpty {
            segments.append(currentSegment)
        }

        guard !segments.isEmpty else {
            throw TrackImportError.noValidCoordinates
        }

        return (segments, warnings)
    }

    /// Parses and imports a CSV string into `engine`, separating segments via `markTrackBreak()`.
    @discardableResult
    public static func importCSV(
        _ csvString: String,
        into engine: FogOfWarEngine,
        defaultBaseDate: Date = Date()
    ) throws -> ImportReport {
        let parsed = try parse(csvString, defaultBaseDate: defaultBaseDate)
        let doc = GPXDocument(segments: parsed.segments, warnings: parsed.warnings)
        return GPXCodec.applyDocument(doc, into: engine, source: .csvImport)
    }

    /// Parses and imports CSV `Data` into `engine`.
    @discardableResult
    public static func importCSV(
        data: Data,
        into engine: FogOfWarEngine,
        defaultBaseDate: Date = Date()
    ) throws -> ImportReport {
        guard let string = String(data: data, encoding: .utf8) else {
            throw TrackImportError.invalidEncoding
        }
        return try importCSV(string, into: engine, defaultBaseDate: defaultBaseDate)
    }

    private static func parseCSVRow(_ line: String) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        var iterator = line.makeIterator()

        while let ch = iterator.next() {
            if ch == "\"" {
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        fields.append(current)
        return fields
    }

    private static func finiteDouble(in row: [String], at index: Int?) -> Double? {
        guard let index, index < row.count else { return nil }
        let raw = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(raw), value.isFinite else { return nil }
        return value
    }
}
