import Foundation
import MistCore
import os
import SwiftData

// MARK: - SwiftData VersionedSchema V1 → V2 & Lightweight Migration Plan

public enum JourneySchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version {
        Schema.Version(1, 0, 0)
    }

    public static var models: [any PersistentModel.Type] {
        [SDJourneyRecord.self]
    }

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
}

public enum JourneySchemaV2: VersionedSchema {
    public static var versionIdentifier: Schema.Version {
        Schema.Version(2, 0, 0)
    }

    public static var models: [any PersistentModel.Type] {
        [SDJourneyRecord.self]
    }

    /// SwiftData persistent entity storing complete, uncompressed historical journeys
    /// (including breadcrumb trails, landmarks, era breakdown, elevation gain, time zone, and active duration).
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
        public var timeZoneIdentifier: String?
        public var activeDurationSeconds: Double?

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
            routePointsData: Data,
            timeZoneIdentifier: String? = nil,
            activeDurationSeconds: Double? = nil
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
            self.timeZoneIdentifier = timeZoneIdentifier
            self.activeDurationSeconds = activeDurationSeconds
        }
    }
}

public typealias SDJourneyRecord = JourneySchemaV2.SDJourneyRecord

public enum JourneyMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [JourneySchemaV1.self, JourneySchemaV2.self]
    }

    public static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: JourneySchemaV1.self, toVersion: JourneySchemaV2.self)
        ]
    }
}

// MARK: - Lightweight Snapshot for SwiftUI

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
    public let timeZoneIdentifier: String?
    public let activeDurationSeconds: TimeInterval?

    public var durationSeconds: TimeInterval {
        activeDurationSeconds ?? max(0, endedAt.timeIntervalSince(startedAt))
    }

    public var sourceDisplayName: String {
        switch sourceRawValue {
        case "liveGPS": return "即時 GPS"
        case "virtualWalk": return "虛擬漫步"
        case "gpxImport": return "GPX 匯入"
        case "csvImport": return "CSV 匯入"
        case "googleTimeline": return "Google 時間軸"
        default: return "探索旅程"
        }
    }

    public func sourceDisplayName(for lang: AppLanguage) -> String {
        L10n.tr(sourceDisplayName, lang: lang)
    }

    public var sourceSymbolName: String {
        switch sourceRawValue {
        case "liveGPS": return "location.north.circle.fill"
        case "virtualWalk": return "figure.walk.motion"
        case "gpxImport": return "square.and.arrow.down.fill"
        case "csvImport": return "tablecells.fill"
        case "googleTimeline": return "clock.arrow.circlepath"
        default: return "map.fill"
        }
    }
}

// MARK: - SwiftData Repository

/// `@MainActor` SwiftData repository for saving, querying, erasing, and backing up uncompressed historical journeys.
@MainActor
public final class JourneySwiftDataStore {
    private static let logger = Logger(subsystem: "com.mistoferas.app", category: "JourneySwiftDataStore")

    private let container: ModelContainer?
    private var context: ModelContext? { container?.mainContext }

    public init(inMemory: Bool = false) {
        let schema = Schema(versionedSchema: JourneySchemaV2.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            self.container = try ModelContainer(
                for: schema,
                migrationPlan: JourneyMigrationPlan.self,
                configurations: [config]
            )
        } catch {
            Self.logger.error("SwiftData ModelContainer init with migration plan failed: \(error.localizedDescription, privacy: .public)")
            do {
                self.container = try ModelContainer(for: schema, configurations: [config])
            } catch {
                Self.logger.error("SwiftData fallback ModelContainer init failed: \(error.localizedDescription, privacy: .public)")
                self.container = nil
            }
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

    /// Exports all stored SwiftData journeys as full `JourneyRecord` values (for `BackupManager` and `RecapBuilder`).
    public func fetchAllJourneyRecords() throws -> [JourneyRecord] {
        guard let context else { return [] }
        let descriptor = FetchDescriptor<SDJourneyRecord>(
            sortBy: [SortDescriptor(\.startedAt, order: .forward)]
        )
        let records = try context.fetch(descriptor)
        return records.map(Self.makeJourneyRecord(from:))
    }

    public func saveJourneyRecord(_ record: JourneyRecord) throws {
        try saveJourney(
            id: record.id,
            title: record.title,
            startedAt: record.startedAt,
            endedAt: record.endedAt,
            sourceRawValue: record.source.rawValue,
            distanceMeters: record.distanceMeters,
            elevationGainMeters: record.elevationGainMeters,
            newlyClearedCellCount: record.newlyClearedCellCount,
            visitedLandmarkIDs: record.visitedLandmarkIDs,
            eraCounts: record.eraCounts,
            autoSummary: record.autoSummary,
            routePoints: record.routePoints,
            timeZoneIdentifier: record.timeZoneIdentifier,
            activeDurationSeconds: record.activeDurationSeconds
        )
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
        routePoints: [RoutePoint],
        timeZoneIdentifier: String? = nil,
        activeDurationSeconds: TimeInterval? = nil
    ) throws {
        guard let context else { return }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let rawEraDict = Dictionary(uniqueKeysWithValues: eraCounts.map { ($0.key.rawValue, $0.value) })
        let eraData = try encoder.encode(rawEraDict)
        let pointsData = try encoder.encode(routePoints)

        let descriptor = FetchDescriptor<SDJourneyRecord>(predicate: #Predicate { $0.id == id })
        if let existing = try context.fetch(descriptor).first {
            existing.title = title
            existing.startedAt = startedAt
            existing.endedAt = endedAt
            existing.sourceRawValue = sourceRawValue
            existing.distanceMeters = distanceMeters
            existing.elevationGainMeters = elevationGainMeters
            existing.newlyClearedCellCount = newlyClearedCellCount
            existing.visitedLandmarkIDs = visitedLandmarkIDs
            existing.eraCountsData = eraData
            existing.autoSummary = autoSummary
            existing.routePointsData = pointsData
            existing.timeZoneIdentifier = timeZoneIdentifier
            existing.activeDurationSeconds = activeDurationSeconds
        } else {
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
                routePointsData: pointsData,
                timeZoneIdentifier: timeZoneIdentifier,
                activeDurationSeconds: activeDurationSeconds
            )
            context.insert(record)
        }
        try context.save()
    }

    /// Replaces all stored journeys with `records` (used when restoring a versioned backup).
    public func replaceAllJourneys(_ records: [JourneyRecord]) throws {
        guard let context else { return }
        try context.delete(model: SDJourneyRecord.self)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        for record in records {
            let rawEraDict = Dictionary(uniqueKeysWithValues: record.eraCounts.map { ($0.key.rawValue, $0.value) })
            let eraData = try encoder.encode(rawEraDict)
            let pointsData = try encoder.encode(record.routePoints)
            let entity = SDJourneyRecord(
                id: record.id,
                title: record.title,
                startedAt: record.startedAt,
                endedAt: record.endedAt,
                sourceRawValue: record.source.rawValue,
                distanceMeters: record.distanceMeters,
                elevationGainMeters: record.elevationGainMeters,
                newlyClearedCellCount: record.newlyClearedCellCount,
                visitedLandmarkIDs: record.visitedLandmarkIDs,
                eraCountsData: eraData,
                autoSummary: record.autoSummary,
                routePointsData: pointsData,
                timeZoneIdentifier: record.timeZoneIdentifier,
                activeDurationSeconds: record.activeDurationSeconds
            )
            context.insert(entity)
        }
        try context.save()
    }

    /// Synchronizes an eraser brush stroke across all archived journeys, removing drifted route points
    /// inside `radiusMeters` of `center` and recalculating distance, elevation gain, and summaries.
    @discardableResult
    public func applyErasure(
        around center: GeoCoordinate,
        radiusMeters: Double,
        landmarks: [HistoricalLandmark]
    ) throws -> Bool {
        guard let context else { return false }
        let descriptor = FetchDescriptor<SDJourneyRecord>()
        let entities = try context.fetch(descriptor)
        guard !entities.isEmpty else { return false }

        let originalRecords = entities.map(Self.makeJourneyRecord(from:))
        let updatedRecords = JourneyAnalyzer.applyErasure(
            around: center,
            radiusMeters: radiusMeters,
            to: originalRecords,
            landmarks: landmarks
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var didModifyAny = false

        for (entity, updated) in zip(entities, updatedRecords) {
            let original = originalRecords.first { $0.id == entity.id }
            guard original != updated else { continue }
            didModifyAny = true
            let rawEraDict = Dictionary(uniqueKeysWithValues: updated.eraCounts.map { ($0.key.rawValue, $0.value) })
            entity.distanceMeters = updated.distanceMeters
            entity.elevationGainMeters = updated.elevationGainMeters
            entity.visitedLandmarkIDs = updated.visitedLandmarkIDs
            entity.eraCountsData = try encoder.encode(rawEraDict)
            entity.autoSummary = updated.autoSummary
            entity.routePointsData = try encoder.encode(updated.routePoints)
            entity.activeDurationSeconds = updated.activeDurationSeconds
        }

        if didModifyAny {
            try context.save()
        }
        return didModifyAny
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

    private static func decodeEraCounts(from data: Data, decoder: JSONDecoder) -> [HistoricalEra: Int] {
        let decodedEraMap = (try? decoder.decode([String: Int].self, from: data)) ?? [:]
        var eraCounts: [HistoricalEra: Int] = [:]
        for (raw, count) in decodedEraMap {
            if let era = HistoricalEra(rawValue: raw) {
                eraCounts[era] = count
            }
        }
        return eraCounts
    }

    private static func makeSnapshot(from record: SDJourneyRecord) -> StoredJourneySnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let eraCounts = decodeEraCounts(from: record.eraCountsData, decoder: decoder)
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
            routePointCount: points.count,
            timeZoneIdentifier: record.timeZoneIdentifier,
            activeDurationSeconds: record.activeDurationSeconds
        )
    }

    private static func makeJourneyRecord(from record: SDJourneyRecord) -> JourneyRecord {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let eraCounts = decodeEraCounts(from: record.eraCountsData, decoder: decoder)
        let points = (try? decoder.decode([RoutePoint].self, from: record.routePointsData)) ?? []
        let source = JourneySource(rawValue: record.sourceRawValue) ?? .liveGPS

        return JourneyRecord(
            id: record.id,
            title: record.title,
            startedAt: record.startedAt,
            endedAt: record.endedAt,
            source: source,
            distanceMeters: record.distanceMeters,
            elevationGainMeters: record.elevationGainMeters,
            newlyClearedCellCount: record.newlyClearedCellCount,
            visitedLandmarkIDs: record.visitedLandmarkIDs,
            eraCounts: eraCounts,
            autoSummary: record.autoSummary,
            routePoints: points,
            timeZoneIdentifier: record.timeZoneIdentifier,
            activeDurationSeconds: record.activeDurationSeconds
        )
    }
}
