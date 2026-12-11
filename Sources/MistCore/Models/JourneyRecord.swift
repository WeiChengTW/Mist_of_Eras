import Foundation

/// Origin of an exploration journey.
public enum JourneySource: String, Sendable, Codable, Hashable, CaseIterable {
    case liveGPS
    case virtualWalk
    case gpxImport
    case csvImport

    public var displayName: String {
        switch self {
        case .liveGPS: return "即時 GPS 探索"
        case .virtualWalk: return "虛擬漫步"
        case .gpxImport: return "GPX 匯入"
        case .csvImport: return "CSV 匯入"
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
        routePoints: [RoutePoint]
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
        maxSegmentJumpMeters: Double = 5_000.0
    ) -> JourneyRecord {
        let startedAt = routePoints.first?.timestamp ?? Date()
        let endedAt = routePoints.last?.timestamp ?? startedAt

        var distanceMeters = 0.0
        var elevationGainMeters = 0.0
        var visitedIDs: [String] = []
        var visitedSet = Set<String>()

        func checkLandmarks(at coord: GeoCoordinate) {
            for landmark in landmarks where !visitedSet.contains(landmark.id) {
                if coord.distance(to: landmark.coordinate) <= landmark.unlockRadiusMeters {
                    visitedSet.insert(landmark.id)
                    visitedIDs.append(landmark.id)
                }
            }
        }

        for index in routePoints.indices {
            let curr = routePoints[index]
            checkLandmarks(at: curr.coordinate)

            if index > 0 && !curr.startsNewSegment {
                let prev = routePoints[index - 1]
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
            if let landmark = landmarks.first(where: { $0.id == landmarkID }) {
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
            routePoints: routePoints
        )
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
