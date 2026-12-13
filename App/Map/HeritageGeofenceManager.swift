import Combine
import CoreLocation
import Foundation
import MistCore
import UserNotifications

/// Battery-efficient region monitoring manager for historical landmarks.
///
/// Strictly enforces iOS's 20-region CoreLocation limit (`maxMonitoredRegions = 20`),
/// diffs monitored `CLCircularRegion`s incrementally without tearing down unchanged regions,
/// rotates monitored regions automatically via Significant Location Change every ~1 km,
/// and emits local proximity notifications when entering a landmark perimeter.
@MainActor
public final class HeritageGeofenceManager: NSObject, ObservableObject {

    /// Hard iOS CoreLocation limit on simultaneously monitored regions per app.
    public static let maxMonitoredRegions: Int = 20
    /// Minimum displacement (meters) before rotating the nearest 20 monitored regions.
    public static let defaultRefreshDistanceMeters: Double = 1_000.0
    private static let regionIdentifierPrefix = "moe.landmark."
    private static let arrivalNotificationEnabledKey = "mist_of_eras.geofence.arrival_notification_enabled"

    // MARK: - Published State

    @Published public private(set) var isGeofencingEnabled: Bool = false
    @Published public var isArrivalNotificationEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isArrivalNotificationEnabled, forKey: Self.arrivalNotificationEnabledKey)
        }
    }
    @Published public private(set) var monitoredLandmarkIDs: [String] = []
    @Published public private(set) var monitoredRegionCount: Int = 0
    @Published public private(set) var lastRefreshCoordinate: GeoCoordinate?
    @Published public private(set) var lastEnteredLandmarkID: String?
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus
    @Published public private(set) var hasAlwaysAuthorization: Bool
    @Published public private(set) var notificationAuthorized: Bool = false
    @Published public private(set) var lastStatusMessage: String?

    // MARK: - Event Callback

    public var onEnterLandmarkRegion: ((String) -> Void)?

    // MARK: - Configuration & State

    public var refreshDistanceThresholdMeters: Double = HeritageGeofenceManager.defaultRefreshDistanceMeters

    private nonisolated(unsafe) let locationManager: CLLocationManager
    private var cachedLandmarks: [HistoricalLandmark] = []
    private var cachedUnlockedStages: [String: Int] = [:]

    // MARK: - Initialization

    public override init() {
        let manager = CLLocationManager()
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.arrivalNotificationEnabledKey) != nil {
            self.isArrivalNotificationEnabled = defaults.bool(forKey: Self.arrivalNotificationEnabledKey)
        } else {
            self.isArrivalNotificationEnabled = true
        }
        self.locationManager = manager
        self.authorizationStatus = manager.authorizationStatus
        self.hasAlwaysAuthorization = (manager.authorizationStatus == .authorizedAlways)
        super.init()
        manager.delegate = self
    }

    deinit {
        locationManager.stopMonitoringSignificantLocationChanges()
    }

    // MARK: - Public Controls

    /// Enables or disables low-power background geofencing and Significant Location Change rotation.
    public func setGeofencingEnabled(
        _ enabled: Bool,
        landmarks: [HistoricalLandmark] = [],
        unlockedStages: [String: Int] = [:],
        currentCoordinate: GeoCoordinate? = nil
    ) {
        if !landmarks.isEmpty {
            cachedLandmarks = landmarks
        }
        if !unlockedStages.isEmpty {
            cachedUnlockedStages = unlockedStages
        }

        isGeofencingEnabled = enabled
        lastStatusMessage = nil

        guard enabled else {
            locationManager.stopMonitoringSignificantLocationChanges()
            clearAllLandmarkRegions()
            lastStatusMessage = "已關閉省電地理圍欄"
            return
        }

        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            isGeofencingEnabled = false
            lastStatusMessage = "此裝置不支援地理圍欄監測"
            return
        }

        requestPermissionsIfNeeded()

        guard hasAlwaysAuthorization else {
            clearAllLandmarkRegions()
            lastStatusMessage = "需「永遠允許」定位權限才能背景監測古蹟圍欄"
            return
        }

        if CLLocationManager.significantLocationChangeMonitoringAvailable() {
            locationManager.startMonitoringSignificantLocationChanges()
        }

        if let currentCoordinate, !cachedLandmarks.isEmpty {
            updateMonitoredRegions(
                around: currentCoordinate,
                landmarks: cachedLandmarks,
                unlockedStages: cachedUnlockedStages
            )
        }
    }

    /// Refreshes the nearest 20 monitored regions when `currentLocation` has moved past `refreshDistanceThresholdMeters`.
    public func refreshIfNeeded(
        around currentLocation: GeoCoordinate,
        landmarks: [HistoricalLandmark],
        unlockedStages: [String: Int]
    ) {
        guard isGeofencingEnabled else { return }
        cachedLandmarks = landmarks
        cachedUnlockedStages = unlockedStages

        if let lastRefreshCoordinate,
           lastRefreshCoordinate.distance(to: currentLocation) < refreshDistanceThresholdMeters,
           !monitoredLandmarkIDs.isEmpty {
            return
        }

        updateMonitoredRegions(
            around: currentLocation,
            landmarks: landmarks,
            unlockedStages: unlockedStages
        )
    }

    /// Selects the nearest up to 20 landmarks (prioritizing landmarks not yet mastered)
    /// and incrementally adds/removes only the changed `CLCircularRegion`s.
    public func updateMonitoredRegions(
        around currentLocation: GeoCoordinate,
        landmarks: [HistoricalLandmark],
        unlockedStages: [String: Int] = [:]
    ) {
        cachedLandmarks = landmarks
        cachedUnlockedStages = unlockedStages
        lastRefreshCoordinate = currentLocation

        guard isGeofencingEnabled else { return }
        guard hasAlwaysAuthorization else {
            clearAllLandmarkRegions()
            lastStatusMessage = "需「永遠允許」定位權限才能背景監測古蹟圍欄"
            return
        }
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            lastStatusMessage = "此裝置不支援地理圍欄監測"
            return
        }

        // Fast O(N) top-20 selection avoiding O(N log N) Haversine sorting across 2,000+ landmarks.
        let selected = Self.selectNearestLandmarks(
            from: landmarks,
            around: currentLocation,
            unlockedStages: unlockedStages,
            limit: Self.maxMonitoredRegions
        )
        let maxSystemRadius = locationManager.maximumRegionMonitoringDistance > 0
            ? locationManager.maximumRegionMonitoringDistance
            : 100_000.0

        var desiredRegionsByID: [String: CLCircularRegion] = [:]
        var orderedIDs: [String] = []
        orderedIDs.reserveCapacity(selected.count)

        for landmark in selected {
            let identifier = Self.regionIdentifierPrefix + landmark.id
            let clampedRadius = min(max(landmark.unlockRadiusMeters, 80.0), max(80.0, maxSystemRadius))
            let region = CLCircularRegion(
                center: CLLocationCoordinate2D(
                    latitude: landmark.coordinate.latitude,
                    longitude: landmark.coordinate.longitude
                ),
                radius: clampedRadius,
                identifier: identifier
            )
            region.notifyOnEntry = true
            region.notifyOnExit = false
            desiredRegionsByID[identifier] = region
            orderedIDs.append(landmark.id)
        }

        // Diff against existing CoreLocation monitored regions.
        let existingLandmarkRegions = locationManager.monitoredRegions.compactMap { region -> CLCircularRegion? in
            guard let circular = region as? CLCircularRegion,
                  circular.identifier.hasPrefix(Self.regionIdentifierPrefix) else {
                return nil
            }
            return circular
        }

        var retainedIdentifiers: Set<String> = []
        for existing in existingLandmarkRegions {
            if let desired = desiredRegionsByID[existing.identifier],
               abs(existing.radius - desired.radius) < 5.0 {
                retainedIdentifiers.insert(existing.identifier)
            } else {
                locationManager.stopMonitoring(for: existing)
            }
        }

        // Respect global 20-region limit across any non-app regions (stopMonitoring is async in CoreLocation).
        let nonAppRegionCount = locationManager.monitoredRegions.filter {
            !$0.identifier.hasPrefix(Self.regionIdentifierPrefix)
        }.count
        var availableSlots = max(0, Self.maxMonitoredRegions - nonAppRegionCount - retainedIdentifiers.count)

        var activeIDs: [String] = []
        for landmark in selected {
            let identifier = Self.regionIdentifierPrefix + landmark.id
            if retainedIdentifiers.contains(identifier) {
                activeIDs.append(landmark.id)
            } else if availableSlots > 0, let regionToStart = desiredRegionsByID[identifier] {
                locationManager.startMonitoring(for: regionToStart)
                availableSlots -= 1
                activeIDs.append(landmark.id)
            }
        }

        monitoredLandmarkIDs = activeIDs
        monitoredRegionCount = activeIDs.count
        lastStatusMessage = "已鎖定最近 \(activeIDs.count) / \(Self.maxMonitoredRegions) 座遺跡圍欄"
    }

    // MARK: - Permissions & Notifications

    public func requestPermissionsIfNeeded() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            #if os(iOS)
            locationManager.requestAlwaysAuthorization()
            #endif
        default:
            break
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let center = UNUserNotificationCenter.current()
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                self.notificationAuthorized = granted
            } catch {
                self.notificationAuthorized = false
            }
        }
    }

    private func clearAllLandmarkRegions() {
        for region in locationManager.monitoredRegions where region.identifier.hasPrefix(Self.regionIdentifierPrefix) {
            locationManager.stopMonitoring(for: region)
        }
        monitoredLandmarkIDs = []
        monitoredRegionCount = 0
    }

    private var preferredLanguage: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: "mist_of_eras.app_language") ?? AppLanguage.system.rawValue
        return (AppLanguage(rawValue: raw) ?? .system).resolved
    }

    private func handleRegionEntry(identifier: String) {
        guard identifier.hasPrefix(Self.regionIdentifierPrefix) else { return }
        let landmarkID = String(identifier.dropFirst(Self.regionIdentifierPrefix.count))
        lastEnteredLandmarkID = landmarkID
        onEnterLandmarkRegion?(landmarkID)

        guard isArrivalNotificationEnabled else { return }
        let lang = preferredLanguage
        let landmarkName = cachedLandmarks.first(where: { $0.id == landmarkID })?.localizedName(for: lang)
            ?? L10n.tr("歷史遺跡", lang: lang)
        scheduleProximityNotification(landmarkID: landmarkID, landmarkName: landmarkName, language: lang)
    }

    private func scheduleProximityNotification(landmarkID: String, landmarkName: String, language lang: AppLanguage) {
        guard isArrivalNotificationEnabled, notificationAuthorized else { return }
        let content = UNMutableNotificationContent()
        content.title = L10n.tr("即將抵達歷史遺跡", lang: lang)
        content.body = L10n.fmt("「%@」就在附近，打開時代迷霧撥開歷史印記！", lang: lang, landmarkName)
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "moe.proximity.\(landmarkID)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
    }

    /// Selects the nearest `limit` landmarks (prioritizing `visitCount < 3`) in O(N) using a fast
    /// squared equirectangular filter and exact Haversine tie-breaking on the small candidate set.
    private static func selectNearestLandmarks(
        from landmarks: [HistoricalLandmark],
        around origin: GeoCoordinate,
        unlockedStages: [String: Int],
        limit: Int
    ) -> [HistoricalLandmark] {
        guard limit > 0, !landmarks.isEmpty else { return [] }
        let cosLat = max(0.05, cos(origin.latitude * .pi / 180.0))
        let candidateCap = min(landmarks.count, limit + 8)

        var unmastered: [(landmark: HistoricalLandmark, score: Double)] = []
        var mastered: [(landmark: HistoricalLandmark, score: Double)] = []
        unmastered.reserveCapacity(candidateCap + 1)
        mastered.reserveCapacity(candidateCap + 1)

        func insertCandidate(_ landmark: HistoricalLandmark, score: Double, into list: inout [(landmark: HistoricalLandmark, score: Double)]) {
            if list.count < candidateCap {
                list.append((landmark, score))
                if list.count == candidateCap {
                    list.sort { $0.score < $1.score }
                }
            } else if score < list[candidateCap - 1].score {
                let idx = list.firstIndex(where: { score < $0.score }) ?? candidateCap
                list.insert((landmark, score), at: idx)
                list.removeLast()
            }
        }

        for landmark in landmarks {
            let dLat = landmark.coordinate.latitude - origin.latitude
            var dLon = landmark.coordinate.longitude - origin.longitude
            if dLon > 180.0 { dLon -= 360.0 } else if dLon < -180.0 { dLon += 360.0 }
            let scaledLon = dLon * cosLat
            let score = dLat * dLat + scaledLon * scaledLon

            if (unlockedStages[landmark.id] ?? 0) >= 3 {
                insertCandidate(landmark, score: score, into: &mastered)
            } else {
                insertCandidate(landmark, score: score, into: &unmastered)
            }
        }

        let sortedUnmastered = unmastered
            .map(\.landmark)
            .sorted { origin.distance(to: $0.coordinate) < origin.distance(to: $1.coordinate) }
        if sortedUnmastered.count >= limit {
            return Array(sortedUnmastered.prefix(limit))
        }

        let remaining = limit - sortedUnmastered.count
        let sortedMastered = mastered
            .map(\.landmark)
            .sorted { origin.distance(to: $0.coordinate) < origin.distance(to: $1.coordinate) }
        return sortedUnmastered + Array(sortedMastered.prefix(remaining))
    }
}

// MARK: - CLLocationManagerDelegate

extension HeritageGeofenceManager: CLLocationManagerDelegate {

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorizationStatus = status
            self.hasAlwaysAuthorization = (status == .authorizedAlways)
            if self.isGeofencingEnabled {
                if status == .authorizedAlways {
                    if CLLocationManager.significantLocationChangeMonitoringAvailable() {
                        self.locationManager.startMonitoringSignificantLocationChanges()
                    }
                    if let coord = self.lastRefreshCoordinate, !self.cachedLandmarks.isEmpty {
                        self.updateMonitoredRegions(
                            around: coord,
                            landmarks: self.cachedLandmarks,
                            unlockedStages: self.cachedUnlockedStages
                        )
                    }
                } else {
                    self.clearAllLandmarkRegions()
                    self.lastStatusMessage = "需「永遠允許」定位權限才能背景監測古蹟圍欄"
                    #if os(iOS)
                    if status == .authorizedWhenInUse {
                        self.locationManager.requestAlwaysAuthorization()
                    }
                    #endif
                }
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last, latest.horizontalAccuracy >= 0 else { return }
        let geo = GeoCoordinate(latitude: latest.coordinate.latitude, longitude: latest.coordinate.longitude)
        Task { @MainActor [weak self] in
            guard let self, self.isGeofencingEnabled else { return }
            self.refreshIfNeeded(
                around: geo,
                landmarks: self.cachedLandmarks,
                unlockedStages: self.cachedUnlockedStages
            )
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let identifier = region.identifier
        Task { @MainActor [weak self] in
            self?.handleRegionEntry(identifier: identifier)
        }
    }

    nonisolated public func locationManager(
        _ manager: CLLocationManager,
        monitoringDidFailFor region: CLRegion?,
        withError error: Error
    ) {
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            self?.lastStatusMessage = "圍欄監測失敗：\(message)"
        }
    }
}
