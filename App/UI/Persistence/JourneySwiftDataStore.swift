import Foundation
import MistCore
import os
import SwiftData

/// SwiftData persistent entity storing complete, uncompressed historical journeys
/// (including full breadcrumb trails, auto-tagged landmarks, era breakdown, and elevation gain).
@Model
public final class SDJourneyRecord {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var startedAt: Date
    public var endedAt: Date
    public var sourceRawValue: String
    public var distanceMeters: Double
    public var elevationGainMeters: Double
    public var newlyClearedCellCount: Int
    public var visitedLandmarkIDs: [String]
    public var eraCountsData: Data
    public var autoSummary: String
    public var routePointsData: Data

    public init(
        id: UUID = UUID(),
        title: String,
        startedAt: Date,
        endedAt: Date,
        sourceRawValue: String,
        distanceMeters: Double,
        elevationGainMeters: Double,
        newlyClearedCellCount: Int,
        visitedLandmarkIDs: [String],
        eraCountsData: Data,
        autoSummary: String,
        routePointsData: Data
    ) {
        self.id = id
        self.title = title
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.sourceRawValue = sourceRawValue
        self.distanceMeters = distanceMeters
        self.elevationGainMeters = elevationGainMeters
        self.newlyClearedCellCount = newlyClearedCellCount
        self.visitedLandmarkIDs = visitedLandmarkIDs
        self.eraCountsData = eraCountsData
        self.autoSummary = autoSummary
        self.routePointsData = routePointsData
    }
}

/// Lightweight value snapshot decoded from SwiftData for safe SwiftUI rendering.
public struct StoredJourneySnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let startedAt: Date
    public let endedAt: Date
    public let sourceRawValue: String
    public let distanceMeters: Double
    public let elevationGainMeters: Double
    public let newlyClearedCellCount: Int
    public let visitedLandmarkIDs: [String]
    public let eraCounts: [HistoricalEra: Int]
    public let autoSummary: String
    public let routePointCount: Int

    public var durationSeconds: TimeInterval {
        max(0, endedAt.timeIntervalSince(startedAt))
    }

    public var sourceDisplayName: String {
        switch sourceRawValue {
        case "liveGPS": return "即時 GPS"
        case "virtualWalk": return "虛擬漫步"
        case "gpxImport": return "GPX 匯入"
        case "csvImport": return "CSV 匯入"
        default: return "探索旅程"
        }
    }

    public var sourceSymbolName: String {
        switch sourceRawValue {
        case "liveGPS": return "location.north.circle.fill"
        case "virtualWalk": return "figure.walk.motion"
        case "gpxImport": return "square.and.arrow.down.fill"
        case "csvImport": return "tablecells.fill"
        default: return "map.fill"
        }
    }
}

/// `@MainActor` SwiftData repository for saving and querying uncompressed historical journeys.
@MainActor
public final class JourneySwiftDataStore {
    private static let logger = Logger(subsystem: "com.mistoferas.app", category: "JourneySwiftDataStore")

    private let container: ModelContainer?
    private var context: ModelContext? { container?.mainContext }

    public init(inMemory: Bool = false) {
        let schema = Schema([SDJourneyRecord.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            self.container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            Self.logger.error("SwiftData ModelContainer init failed: \(error.localizedDescription, privacy: .public)")
            self.container = nil
        }
    }

    public func fetchAllJourneys() throws -> [StoredJourneySnapshot] {
        guard let context else { return [] }
        let descriptor = FetchDescriptor<SDJourneyRecord>(
            sortBy: [SortDescriptor(\.endedAt, order: .reverse)]
        )
        let records = try context.fetch(descriptor)
        return records.map(Self.makeSnapshot(from:))
    }

    public func saveJourney(
        id: UUID,
        title: String,
        startedAt: Date,
        endedAt: Date,
        sourceRawValue: String,
        distanceMeters: Double,
        elevationGainMeters: Double,
        newlyClearedCellCount: Int,
        visitedLandmarkIDs: [String],
        eraCounts: [HistoricalEra: Int],
        autoSummary: String,
        routePoints: [RoutePoint]
    ) throws {
        guard let context else { return }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let rawEraDict = Dictionary(uniqueKeysWithValues: eraCounts.map { ($0.key.rawValue, $0.value) })
        let eraData = try encoder.encode(rawEraDict)
        let pointsData = try encoder.encode(routePoints)

        let record = SDJourneyRecord(
            id: id,
            title: title,
            startedAt: startedAt,
            endedAt: endedAt,
            sourceRawValue: sourceRawValue,
            distanceMeters: distanceMeters,
            elevationGainMeters: elevationGainMeters,
            newlyClearedCellCount: newlyClearedCellCount,
            visitedLandmarkIDs: visitedLandmarkIDs,
            eraCountsData: eraData,
            autoSummary: autoSummary,
            routePointsData: pointsData
        )
        context.insert(record)
        try context.save()
    }

    public func deleteJourney(id: UUID) throws {
        guard let context else { return }
        let descriptor = FetchDescriptor<SDJourneyRecord>(predicate: #Predicate { $0.id == id })
        let matches = try context.fetch(descriptor)
        for match in matches {
            context.delete(match)
        }
        try context.save()
    }

    public func deleteAllJourneys() throws {
        guard let context else { return }
        try context.delete(model: SDJourneyRecord.self)
        try context.save()
    }

    private static func makeSnapshot(from record: SDJourneyRecord) -> StoredJourneySnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decodedEraMap = (try? decoder.decode([String: Int].self, from: record.eraCountsData)) ?? [:]
        var eraCounts: [HistoricalEra: Int] = [:]
        for (raw, count) in decodedEraMap {
            if let era = HistoricalEra(rawValue: raw) {
                eraCounts[era] = count
            }
        }
        let points = (try? decoder.decode([RoutePoint].self, from: record.routePointsData)) ?? []

        return StoredJourneySnapshot(
            id: record.id,
            title: record.title,
            startedAt: record.startedAt,
            endedAt: record.endedAt,
            sourceRawValue: record.sourceRawValue,
            distanceMeters: record.distanceMeters,
            elevationGainMeters: record.elevationGainMeters,
            newlyClearedCellCount: record.newlyClearedCellCount,
            visitedLandmarkIDs: record.visitedLandmarkIDs,
            eraCounts: eraCounts,
            autoSummary: record.autoSummary,
            routePointCount: points.count
        )
    }
}
