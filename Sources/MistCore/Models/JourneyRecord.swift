import Foundation

/// Origin of an exploration journey.
public enum JourneySource: String, Sendable, Codable, Hashable, CaseIterable {
    case liveGPS
    case virtualWalk
    case gpxImport
    case csvImport
    case googleTimeline

    public var displayName: String {
        switch self {
        case .liveGPS: return "即時 GPS 探索"
        case .virtualWalk: return "虛擬漫步"
        case .gpxImport: return "GPX 匯入"
        case .csvImport: return "CSV 匯入"
        case .googleTimeline: return "Google 時間軸匯入"
        }
    }
}

/// Automatically annotated travel record summarizing route points, distance, climb, and discovered heritage eras.
public struct JourneyRecord: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let title: String
    public let startedAt: Date
    public let endedAt: Date
    public let source: JourneySource
    public let distanceMeters: Double
    public let elevationGainMeters: Double
    public let newlyClearedCellCount: Int
    public let visitedLandmarkIDs: [String]
    public let eraCounts: [HistoricalEra: Int]
    public let autoSummary: String
    public let routePoints: [RoutePoint]
    /// IANA time zone identifier where this journey occurred (e.g. `"Asia/Taipei"`).
    public let timeZoneIdentifier: String?
    /// Active moving duration in seconds (excluding stationary pauses > 5 min).
    public let activeDurationSeconds: TimeInterval?

    public init(
        id: UUID = UUID(),
        title: String,
        startedAt: Date,
        endedAt: Date,
        source: JourneySource,
        distanceMeters: Double,
        elevationGainMeters: Double,
        newlyClearedCellCount: Int,
        visitedLandmarkIDs: [String],
        eraCounts: [HistoricalEra: Int],
        autoSummary: String,
        routePoints: [RoutePoint],
        timeZoneIdentifier: String? = nil,
        activeDurationSeconds: TimeInterval? = nil
    ) {
        self.id = id
        self.title = title
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.source = source
        self.distanceMeters = distanceMeters
        self.elevationGainMeters = elevationGainMeters
        self.newlyClearedCellCount = newlyClearedCellCount
        self.visitedLandmarkIDs = visitedLandmarkIDs
        self.eraCounts = eraCounts
        self.autoSummary = autoSummary
        self.routePoints = routePoints
        self.timeZoneIdentifier = timeZoneIdentifier
        self.activeDurationSeconds = activeDurationSeconds
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case startedAt
        case endedAt
        case source
        case distanceMeters
        case elevationGainMeters
        case newlyClearedCellCount
        case visitedLandmarkIDs
        case eraCounts
        case autoSummary
        case routePoints
        case timeZoneIdentifier
        case activeDurationSeconds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.startedAt = try container.decode(Date.self, forKey: .startedAt)
        self.endedAt = try container.decode(Date.self, forKey: .endedAt)
        self.source = try container.decode(JourneySource.self, forKey: .source)
        self.distanceMeters = try container.decode(Double.self, forKey: .distanceMeters)
        self.elevationGainMeters = try container.decode(Double.self, forKey: .elevationGainMeters)
        self.newlyClearedCellCount = try container.decode(Int.self, forKey: .newlyClearedCellCount)
        self.visitedLandmarkIDs = try container.decode([String].self, forKey: .visitedLandmarkIDs)
        self.eraCounts = try container.decode([HistoricalEra: Int].self, forKey: .eraCounts)
        self.autoSummary = try container.decode(String.self, forKey: .autoSummary)
        self.routePoints = try container.decode([RoutePoint].self, forKey: .routePoints)
        self.timeZoneIdentifier = try container.decodeIfPresent(String.self, forKey: .timeZoneIdentifier)
        self.activeDurationSeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .activeDurationSeconds)
    }
}

/// Analyzes a sequence of `RoutePoint`s against known landmarks to build a richly annotated `JourneyRecord`.
public enum JourneyAnalyzer {

    public static func buildJourneyRecord(
        title: String? = nil,
        source: JourneySource,
        routePoints: [RoutePoint],
        newlyClearedCellCount: Int,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all,
        interpolationStepMeters: Double = 15.0,
        maxSegmentJumpMeters: Double = 5_000.0,
        maxLandmarkUnlockRadiusMeters: Double = 35.0,
        timeZoneIdentifier: String? = TimeZone.current.identifier
    ) -> JourneyRecord {
        let startedAt = routePoints.first?.timestamp ?? Date()
        let endedAt = routePoints.last?.timestamp ?? startedAt

        var distanceMeters = 0.0
        var elevationGainMeters = 0.0
        var activeDurationSeconds = 0.0
        var visitedIDs: [String] = []
        var visitedSet = Set<String>()
        let spatialIndex = LandmarkSpatialIndex.resolved(for: landmarks)

        func checkLandmarks(at coord: GeoCoordinate) {
            for landmark in spatialIndex.landmarksContaining(coord, maxRadiusMeters: maxLandmarkUnlockRadiusMeters)
            where !visitedSet.contains(landmark.id) {
                visitedSet.insert(landmark.id)
                visitedIDs.append(landmark.id)
            }
        }

        for index in routePoints.indices {
            let curr = routePoints[index]
            checkLandmarks(at: curr.coordinate)

            if index > 0 && !curr.startsNewSegment {
                let prev = routePoints[index - 1]
                let dt = curr.timestamp.timeIntervalSince(prev.timestamp)
                if dt > 0 && dt <= 300.0 {
                    activeDurationSeconds += dt
                }
                let segDist = prev.coordinate.distance(to: curr.coordinate)
                if segDist > 0 && segDist <= maxSegmentJumpMeters {
                    distanceMeters += segDist
                    if let pAlt = prev.altitudeMeters, let cAlt = curr.altitudeMeters {
                        let gain = cAlt - pAlt
                        if gain > 0 && gain <= 300.0 {
                            elevationGainMeters += gain
                        }
                    }

                    // Sample intermediate points so landmarks passed mid-segment are also detected.
                    let steps = max(1, Int(ceil(segDist / max(5.0, interpolationStepMeters))))
                    if steps > 1 {
                        for step in 1..<steps {
                            let sample = prev.coordinate.interpolated(
                                to: curr.coordinate,
                                fraction: Double(step) / Double(steps)
                            )
                            checkLandmarks(at: sample)
                        }
                    }
                }
            }
        }

        var eraCounts: [HistoricalEra: Int] = [:]
        for landmarkID in visitedIDs {
            if let landmark = spatialIndex.landmark(id: landmarkID) {
                eraCounts[landmark.era, default: 0] += 1
            }
        }

        let resolvedTitle = resolveTitle(explicitTitle: title, source: source, visitedIDs: visitedIDs, landmarks: landmarks)
        let summary = buildAutoSummary(
            distanceMeters: distanceMeters,
            newlyClearedCellCount: newlyClearedCellCount,
            visitedCount: visitedIDs.count,
            eraCounts: eraCounts
        )

        return JourneyRecord(
            title: resolvedTitle,
            startedAt: startedAt,
            endedAt: endedAt,
            source: source,
            distanceMeters: distanceMeters,
            elevationGainMeters: elevationGainMeters,
            newlyClearedCellCount: newlyClearedCellCount,
            visitedLandmarkIDs: visitedIDs,
            eraCounts: eraCounts,
            autoSummary: summary,
            routePoints: routePoints,
            timeZoneIdentifier: timeZoneIdentifier,
            activeDurationSeconds: activeDurationSeconds > 0 ? activeDurationSeconds : max(0, endedAt.timeIntervalSince(startedAt))
        )
    }

    /// Synchronizes an eraser stroke across archived journeys, removing points inside `radiusMeters` of `center`,
    /// splitting disconnected segments, and recalculating each affected journey's distance, climb, and summary.
    public static func applyErasure(
        around center: GeoCoordinate,
        radiusMeters: Double,
        to journeys: [JourneyRecord],
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all,
        maxSegmentJumpMeters: Double = 5_000.0
    ) -> [JourneyRecord] {
        let radius = max(10.0, radiusMeters)
        return journeys.map { journey in
            let points = journey.routePoints
            guard !points.isEmpty else { return journey }
            let removedIndices = Set(points.indices.filter { points[$0].coordinate.distance(to: center) <= radius })
            guard !removedIndices.isEmpty else { return journey }

            var surviving: [RoutePoint] = []
            surviving.reserveCapacity(max(0, points.count - removedIndices.count))
            for idx in points.indices where !removedIndices.contains(idx) {
                let pt = points[idx]
                let needsBreak = surviving.isEmpty || pt.startsNewSegment || removedIndices.contains(idx - 1)
                surviving.append(
                    RoutePoint(
                        id: pt.id,
                        coordinate: pt.coordinate,
                        timestamp: pt.timestamp,
                        horizontalAccuracy: pt.horizontalAccuracy,
                        startsNewSegment: needsBreak,
                        altitudeMeters: pt.altitudeMeters,
                        speedMetersPerSecond: pt.speedMetersPerSecond
                    )
                )
            }

            if surviving.isEmpty {
                return JourneyRecord(
                    id: journey.id,
                    title: journey.title,
                    startedAt: journey.startedAt,
                    endedAt: journey.endedAt,
                    source: journey.source,
                    distanceMeters: 0,
                    elevationGainMeters: 0,
                    newlyClearedCellCount: journey.newlyClearedCellCount,
                    visitedLandmarkIDs: journey.visitedLandmarkIDs,
                    eraCounts: journey.eraCounts,
                    autoSummary: "已擦除全部偏移軌跡（0 公尺）。",
                    routePoints: [],
                    timeZoneIdentifier: journey.timeZoneIdentifier,
                    activeDurationSeconds: 0
                )
            }

            let rebuilt = buildJourneyRecord(
                title: journey.title,
                source: journey.source,
                routePoints: surviving,
                newlyClearedCellCount: journey.newlyClearedCellCount,
                landmarks: landmarks,
                maxSegmentJumpMeters: maxSegmentJumpMeters,
                timeZoneIdentifier: journey.timeZoneIdentifier
            )

            return JourneyRecord(
                id: journey.id,
                title: journey.title,
                startedAt: rebuilt.startedAt,
                endedAt: rebuilt.endedAt,
                source: journey.source,
                distanceMeters: rebuilt.distanceMeters,
                elevationGainMeters: rebuilt.elevationGainMeters,
                newlyClearedCellCount: journey.newlyClearedCellCount,
                visitedLandmarkIDs: rebuilt.visitedLandmarkIDs,
                eraCounts: rebuilt.eraCounts,
                autoSummary: rebuilt.autoSummary,
                routePoints: surviving,
                timeZoneIdentifier: journey.timeZoneIdentifier,
                activeDurationSeconds: rebuilt.activeDurationSeconds
            )
        }
    }

    private static func resolveTitle(
        explicitTitle: String?,
        source: JourneySource,
        visitedIDs: [String],
        landmarks: [HistoricalLandmark]
    ) -> String {
        if let explicitTitle, !explicitTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return explicitTitle
        }
        if let firstID = visitedIDs.first,
           let firstName = landmarks.first(where: { $0.id == firstID })?.name {
            if visitedIDs.count > 1 {
                return "\(firstName)等 \(visitedIDs.count) 處古蹟探索"
            }
            return "\(firstName)踏查之旅"
        }
        return "\(source.displayName)紀錄"
    }

    private static func buildAutoSummary(
        distanceMeters: Double,
        newlyClearedCellCount: Int,
        visitedCount: Int,
        eraCounts: [HistoricalEra: Int]
    ) -> String {
        let distanceText: String
        if distanceMeters >= 1_000 {
            distanceText = String(format: "%.2f 公里", distanceMeters / 1_000.0)
        } else {
            distanceText = String(format: "%.0f 公尺", distanceMeters)
        }

        let orderedEras = eraCounts
            .sorted { $0.key.chronologicalOrder < $1.key.chronologicalOrder }
            .map { "\($0.value) 處\($0.key.displayName)" }

        if !orderedEras.isEmpty {
            return "這趟經過 \(orderedEras.joined(separator: "、"))，推進 \(distanceText)，新清除 \(newlyClearedCellCount) 格迷霧。"
        } else if visitedCount == 0 {
            return "推進 \(distanceText)，新清除 \(newlyClearedCellCount) 格歷史迷霧。"
        } else {
            return "走訪 \(visitedCount) 處歷史地標，推進 \(distanceText)。"
        }
    }
}
