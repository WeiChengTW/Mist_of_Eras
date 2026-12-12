import Combine
import CoreLocation
import Foundation
import HealthKit
import MistCore

/// A single imported Apple Health workout route normalized into `MistCore.RoutePoint`s.
public struct HealthKitImportedRoute: Sendable, Hashable, Identifiable {
    public var id: String { workoutUUID }
    public let workoutUUID: String
    public let activityName: String
    public let startedAt: Date
    public let endedAt: Date
    public let points: [RoutePoint]

    public init(
        workoutUUID: String,
        activityName: String,
        startedAt: Date,
        endedAt: Date,
        points: [RoutePoint]
    ) {
        self.workoutUUID = workoutUUID
        self.activityName = activityName
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.points = points
    }
}

/// Summary report returned after scanning and importing Apple Health workout routes.
public struct HealthKitImportSummary: Sendable, Equatable {
    public let scannedWorkouts: Int
    public let importedWorkouts: Int
    public let skippedAlreadyImported: Int
    public let importedPoints: Int
    public let statusMessage: String

    public init(
        scannedWorkouts: Int,
        importedWorkouts: Int,
        skippedAlreadyImported: Int,
        importedPoints: Int,
        statusMessage: String
    ) {
        self.scannedWorkouts = scannedWorkouts
        self.importedWorkouts = importedWorkouts
        self.skippedAlreadyImported = skippedAlreadyImported
        self.importedPoints = importedPoints
        self.statusMessage = statusMessage
    }
}

/// Safely reads walking, running, hiking, and cycling GPS routes from Apple HealthKit,
/// deduplicating workouts by `workout.uuid.uuidString` across launches.
@MainActor
public final class HealthKitWorkoutImporter: ObservableObject {

    private static let importedUUIDsStorageKey = "MistOfEras.importedHealthKitWorkoutUUIDs"

    @Published public private(set) var isImporting: Bool = false
    @Published public private(set) var lastSummary: HealthKitImportSummary?
    @Published public private(set) var lastErrorMessage: String?

    private let healthStore: HKHealthStore?
    private let userDefaults: UserDefaults

    public var importedWorkoutCount: Int {
        loadImportedUUIDs().count
    }

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        self.healthStore = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil
    }

    /// Scans the past `days` of outdoor fitness workouts, filters out previously imported UUIDs,
    /// and collects normalized `RoutePoint`s for each workout with route data.
    public func fetchNewWorkoutRoutes(days: Int = 90) async -> (routes: [HealthKitImportedRoute], summary: HealthKitImportSummary) {
        guard !isImporting else {
            let busy = HealthKitImportSummary(
                scannedWorkouts: 0,
                importedWorkouts: 0,
                skippedAlreadyImported: 0,
                importedPoints: 0,
                statusMessage: "正在匯入健康路線中，請稍候"
            )
            return ([], busy)
        }

        isImporting = true
        lastErrorMessage = nil
        defer { isImporting = false }

        guard HKHealthStore.isHealthDataAvailable(), let store = healthStore else {
            let message = "此裝置不支援 Apple 健康資料（模擬器可改用 GPX 匯入測試）"
            let summary = HealthKitImportSummary(
                scannedWorkouts: 0,
                importedWorkouts: 0,
                skippedAlreadyImported: 0,
                importedPoints: 0,
                statusMessage: message
            )
            lastErrorMessage = message
            lastSummary = summary
            return ([], summary)
        }

        let readTypes: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKSeriesType.workoutRoute()
        ]

        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
        } catch {
            let message = "未取得 HealthKit 讀取授權或專案尚未啟用 HealthKit Capability（\(error.localizedDescription)）"
            let summary = HealthKitImportSummary(
                scannedWorkouts: 0,
                importedWorkouts: 0,
                skippedAlreadyImported: 0,
                importedPoints: 0,
                statusMessage: message
            )
            lastErrorMessage = message
            lastSummary = summary
            return ([], summary)
        }

        do {
            let snapshots = try await queryWorkouts(in: store, days: max(1, days))
            var importedUUIDs = loadImportedUUIDs()
            var skippedCount = 0
            var routes: [HealthKitImportedRoute] = []
            var totalPoints = 0

            for snapshot in snapshots {
                if importedUUIDs.contains(snapshot.uuidString) {
                    skippedCount += 1
                    continue
                }

                let routePoints = try await queryRoutePoints(forWorkoutUUID: snapshot.uuid, in: store)
                guard !routePoints.isEmpty else { continue }

                var taggedPoints: [RoutePoint] = []
                taggedPoints.reserveCapacity(routePoints.count)
                for (index, pt) in routePoints.enumerated() {
                    taggedPoints.append(
                        RoutePoint(
                            id: pt.id,
                            coordinate: pt.coordinate,
                            timestamp: pt.timestamp,
                            horizontalAccuracy: pt.horizontalAccuracy,
                            startsNewSegment: index == 0 ? true : pt.startsNewSegment,
                            altitudeMeters: pt.altitudeMeters,
                            speedMetersPerSecond: pt.speedMetersPerSecond
                        )
                    )
                }

                routes.append(
                    HealthKitImportedRoute(
                        workoutUUID: snapshot.uuidString,
                        activityName: snapshot.activityName,
                        startedAt: snapshot.startDate,
                        endedAt: snapshot.endDate,
                        points: taggedPoints
                    )
                )
                totalPoints += taggedPoints.count
                importedUUIDs.insert(snapshot.uuidString)
            }

            if !routes.isEmpty {
                saveImportedUUIDs(importedUUIDs)
            }

            let status: String
            if routes.isEmpty {
                if skippedCount > 0 {
                    status = "近 \(days) 天內共有 \(skippedCount) 筆運動紀錄已匯入過，無新增路線"
                } else {
                    status = "近 \(days) 天內未找到包含 GPS 路線的步行、跑步或健行紀錄"
                }
            } else {
                status = "成功匯入 \(routes.count) 趟運動路線（共 \(totalPoints) 個定位點）"
            }

            let summary = HealthKitImportSummary(
                scannedWorkouts: snapshots.count,
                importedWorkouts: routes.count,
                skippedAlreadyImported: skippedCount,
                importedPoints: totalPoints,
                statusMessage: status
            )
            lastSummary = summary
            return (routes, summary)
        } catch {
            let message = "讀取 Apple 健康路線時發生錯誤：\(error.localizedDescription)"
            let summary = HealthKitImportSummary(
                scannedWorkouts: 0,
                importedWorkouts: 0,
                skippedAlreadyImported: 0,
                importedPoints: 0,
                statusMessage: message
            )
            lastErrorMessage = message
            lastSummary = summary
            return ([], summary)
        }
    }

    /// Clears the locally persisted set of already-imported workout UUIDs.
    public func resetImportedWorkoutHistory() {
        userDefaults.removeObject(forKey: Self.importedUUIDsStorageKey)
    }

    // MARK: - Private HealthKit Queries

    private struct WorkoutSnapshot: Sendable {
        let uuid: UUID
        let uuidString: String
        let activityName: String
        let startDate: Date
        let endDate: Date
    }

    private final class RouteBatchAccumulator: @unchecked Sendable {
        private let lock = NSLock()
        private var points: [RoutePoint] = []
        private var completed = false

        func append(_ locations: [CLLocation]) {
            var converted: [RoutePoint] = []
            converted.reserveCapacity(locations.count)

            for loc in locations {
                let lat = loc.coordinate.latitude
                let lon = loc.coordinate.longitude
                guard lat.isFinite, lon.isFinite,
                      lat >= -90.0, lat <= 90.0,
                      lon >= -180.0, lon <= 180.0 else {
                    continue
                }

                let hAcc: Double? = (loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy.isFinite)
                    ? loc.horizontalAccuracy
                    : nil
                let alt: Double? = (loc.verticalAccuracy >= 0 && loc.altitude.isFinite)
                    ? loc.altitude
                    : nil
                let spd: Double? = (loc.speed >= 0 && loc.speed.isFinite)
                    ? loc.speed
                    : nil

                converted.append(
                    RoutePoint(
                        coordinate: GeoCoordinate(latitude: lat, longitude: lon),
                        timestamp: loc.timestamp,
                        horizontalAccuracy: hAcc,
                        startsNewSegment: false,
                        altitudeMeters: alt,
                        speedMetersPerSecond: spd
                    )
                )
            }

            lock.lock()
            points.append(contentsOf: converted)
            lock.unlock()
        }

        func finishOnce() -> [RoutePoint]? {
            lock.lock()
            defer { lock.unlock() }
            guard !completed else { return nil }
            completed = true
            return points
        }

        func markFailedOnce() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !completed else { return false }
            completed = true
            return true
        }
    }

    private nonisolated func queryWorkouts(in store: HKHealthStore, days: Int) async throws -> [WorkoutSnapshot] {
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -days, to: endDate)
            ?? endDate.addingTimeInterval(-Double(days) * 86_400)

        let datePredicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: endDate,
            options: .strictStartDate
        )
        let activityTypes: [HKWorkoutActivityType] = [.walking, .running, .hiking, .cycling]
        let typePredicates = activityTypes.map { HKQuery.predicateForWorkouts(with: $0) }
        let compoundType = NSCompoundPredicate(orPredicateWithSubpredicates: typePredicates)
        let finalPredicate = NSCompoundPredicate(andPredicateWithSubpredicates: [datePredicate, compoundType])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: finalPredicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sort]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let workouts = (samples as? [HKWorkout]) ?? []
                let mapped = workouts.map { workout in
                    WorkoutSnapshot(
                        uuid: workout.uuid,
                        uuidString: workout.uuid.uuidString,
                        activityName: Self.localizedActivityName(for: workout.workoutActivityType),
                        startDate: workout.startDate,
                        endDate: workout.endDate
                    )
                }
                continuation.resume(returning: mapped)
            }
            store.execute(query)
        }
    }

    private nonisolated func queryRoutePoints(forWorkoutUUID workoutUUID: UUID, in store: HKHealthStore) async throws -> [RoutePoint] {
        let routes = try await queryWorkoutRouteObjects(forWorkoutUUID: workoutUUID, in: store)
        guard !routes.isEmpty else { return [] }

        var allPoints: [RoutePoint] = []
        for route in routes {
            let batchPoints = try await readLocations(from: route, in: store)
            allPoints.append(contentsOf: batchPoints)
        }
        return allPoints.sorted { $0.timestamp < $1.timestamp }
    }

    private nonisolated func queryWorkoutRouteObjects(forWorkoutUUID workoutUUID: UUID, in store: HKHealthStore) async throws -> [HKWorkoutRoute] {
        let predicate = HKQuery.predicateForObject(with: workoutUUID)
        let workout: HKWorkout? = try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: 1,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: samples?.first as? HKWorkout)
            }
            store.execute(query)
        }

        guard let workout else { return [] }
        let routePredicate = HKQuery.predicateForObjects(from: workout)

        return try await withCheckedThrowingContinuation { continuation in
            let routeQuery = HKSampleQuery(
                sampleType: HKSeriesType.workoutRoute(),
                predicate: routePredicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (samples as? [HKWorkoutRoute]) ?? [])
            }
            store.execute(routeQuery)
        }
    }

    private nonisolated func readLocations(from route: HKWorkoutRoute, in store: HKHealthStore) async throws -> [RoutePoint] {
        try await withCheckedThrowingContinuation { continuation in
            let accumulator = RouteBatchAccumulator()
            let query = HKWorkoutRouteQuery(route: route) { _, locationsOrNil, done, error in
                if let error {
                    if accumulator.markFailedOnce() {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                if let locationsOrNil, !locationsOrNil.isEmpty {
                    accumulator.append(locationsOrNil)
                }
                if done, let collected = accumulator.finishOnce() {
                    continuation.resume(returning: collected)
                }
            }
            store.execute(query)
        }
    }

    private nonisolated static func localizedActivityName(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .walking: return "步行探索"
        case .running: return "慢跑巡禮"
        case .hiking: return "山林健行"
        case .cycling: return "單車騎行"
        default: return "戶外探索"
        }
    }

    // MARK: - Persistence

    private func loadImportedUUIDs() -> Set<String> {
        guard let array = userDefaults.stringArray(forKey: Self.importedUUIDsStorageKey) else {
            return []
        }
        return Set(array)
    }

    private func saveImportedUUIDs(_ uuids: Set<String>) {
        userDefaults.set(Array(uuids), forKey: Self.importedUUIDsStorageKey)
    }
}
