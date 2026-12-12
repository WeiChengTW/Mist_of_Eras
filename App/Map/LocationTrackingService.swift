import Combine
import CoreLocation
import Foundation
import MistCore

/// Active positioning source for `LocationTrackingService`.
public enum TrackingMode: String, CaseIterable, Identifiable, Sendable {
    case virtual
    case gps

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .virtual: return "虛擬漫步"
        case .gps: return "真實 GPS"
        }
    }
}

/// Lifecycle state of location tracking.
public enum TrackingStatus: Equatable, Sendable {
    case idle
    case active
    case paused
    case completed
}

/// Unified position update emitted by either hardware GPS or `VirtualPlayerEngine`.
public struct LocationSample: Sendable, Equatable {
    public let coordinate: GeoCoordinate
    public let timestamp: Date
    public let horizontalAccuracy: Double?
    public let altitudeMeters: Double?
    public let speedMetersPerSecond: Double
    public let headingDegrees: Double
    public let isSimulated: Bool
    public let startsNewSegment: Bool

    public init(
        coordinate: GeoCoordinate,
        timestamp: Date = Date(),
        horizontalAccuracy: Double? = nil,
        altitudeMeters: Double? = nil,
        speedMetersPerSecond: Double = 0,
        headingDegrees: Double = 0,
        isSimulated: Bool,
        startsNewSegment: Bool = false
    ) {
        self.coordinate = coordinate
        self.timestamp = timestamp
        self.horizontalAccuracy = horizontalAccuracy
        self.altitudeMeters = altitudeMeters
        self.speedMetersPerSecond = max(0, speedMetersPerSecond)
        self.headingDegrees = headingDegrees
        self.isSimulated = isSimulated
        self.startsNewSegment = startsNewSegment
    }
}

/// Manages real-time running/walking positioning across CoreLocation GPS and `VirtualPlayerEngine`.
///
/// Publishes filtered coordinates, pace (min/km), speed, cumulative session distance, and heading,
/// and optionally feeds updates directly into a `FogOfWarEngine`.
@MainActor
public final class LocationTrackingService: NSObject, ObservableObject {

    // MARK: - Published State

    @Published public private(set) var trackingMode: TrackingMode
    @Published public private(set) var trackingStatus: TrackingStatus = .idle
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus
    @Published public private(set) var isReducedAccuracy: Bool = false
    @Published public private(set) var isSystemLocationPaused: Bool = false
    @Published public private(set) var currentCoordinate: GeoCoordinate?
    @Published public private(set) var latestSample: LocationSample?
    @Published public private(set) var latestRevealResult: FogRevealResult?

    @Published public private(set) var headingDegrees: Double = 0
    @Published public private(set) var speedMetersPerSecond: Double = 0
    @Published public private(set) var currentAltitudeMeters: Double = 0
    @Published public private(set) var sessionDistanceMeters: Double = 0
    @Published public private(set) var elapsedActiveSeconds: TimeInterval = 0

    @Published public private(set) var selectedRoute: VirtualRoute
    @Published public private(set) var speedMultiplier: Double
    @Published public private(set) var virtualTargetSpeedKmh: Double = 9.0
    @Published public private(set) var isJoystickActive: Bool = false
    @Published public private(set) var virtualSnapshot: VirtualPlayerSnapshot
    @Published public private(set) var powerProfile: TrackingPowerProfile
    @Published public var datumConversionMode: CoordinateConverter.DatumConversionMode = .wgs84
    @Published public private(set) var lastErrorMessage: String?

    // MARK: - Streams

    public let revealPublisher = PassthroughSubject<FogRevealResult, Never>()

    // MARK: - Derived Metrics

    /// Instantaneous speed in km/h.
    public var speedKilometersPerHour: Double {
        speedMetersPerSecond * 3.6
    }

    /// Running/walking pace in seconds per kilometer (`nil` when stationary).
    public var paceSecondsPerKilometer: Double? {
        guard speedMetersPerSecond >= 0.25 else { return nil }
        return 1_000.0 / speedMetersPerSecond
    }

    /// Human-readable pace formatted as `m'ss" /km`.
    public var formattedPace: String {
        CoordinateConverter.formatPace(secondsPerKilometer: paceSecondsPerKilometer)
    }

    /// Human-readable cumulative session distance (`m` or `km`).
    public var formattedSessionDistance: String {
        CoordinateConverter.formatDistance(sessionDistanceMeters)
    }

    public var availableRoutes: [VirtualRoute] {
        VirtualRouteCatalog.all
    }

    public var isTrackingActive: Bool {
        trackingStatus == .active
    }

    // MARK: - Dependencies & Configuration

    public let virtualPlayer: VirtualPlayerEngine
    public var fogEngine: FogOfWarEngine?
    public var geofenceManager: HeritageGeofenceManager?

    /// Maximum horizontal accuracy (in meters) accepted from hardware GPS.
    public var maxAcceptedGPSAccuracyMeters: Double = 50.0
    /// Minimum GPS displacement (in meters) required to emit a new point when stationary.
    public var minimumGPSDisplacementMeters: Double = 2.5

    private nonisolated(unsafe) let locationManager: CLLocationManager
    private nonisolated(unsafe) var virtualTimer: Timer?
    private var lastTickDate: Date?
    private var lastAcceptedGPSLocation: CLLocation?
    private var pendingTrackBreak: Bool = true

    // MARK: - Initialization

    public init(
        initialMode: TrackingMode = .gps,
        virtualPlayer: VirtualPlayerEngine = VirtualPlayerEngine(),
        fogEngine: FogOfWarEngine? = nil,
        geofenceManager: HeritageGeofenceManager? = nil
    ) {
        self.trackingMode = initialMode
        self.virtualPlayer = virtualPlayer
        self.fogEngine = fogEngine
        self.geofenceManager = geofenceManager
        self.locationManager = CLLocationManager()
        self.authorizationStatus = locationManager.authorizationStatus
        self.isReducedAccuracy = (locationManager.accuracyAuthorization == .reducedAccuracy)

        let initialSnapshot = virtualPlayer.snapshot
        self.virtualSnapshot = initialSnapshot
        self.selectedRoute = VirtualRouteCatalog.route(id: initialSnapshot.routeID ?? "") ?? VirtualRouteCatalog.taipeiHeritageExpress
        self.speedMultiplier = initialSnapshot.speedMultiplier
        self.virtualTargetSpeedKmh = initialSnapshot.targetSpeedKilometersPerHour
        self.isJoystickActive = virtualPlayer.isJoystickControlled
        self.powerProfile = fogEngine?.powerProfile ?? .balanced

        super.init()

        configureLocationManager()
        applyPowerProfile(self.powerProfile)

        if initialMode == .virtual {
            self.currentCoordinate = initialSnapshot.currentCoordinate
            self.headingDegrees = initialSnapshot.headingDegrees
            self.currentAltitudeMeters = initialSnapshot.currentAltitudeMeters
        }
    }

    deinit {
        virtualTimer?.invalidate()
        locationManager.stopUpdatingLocation()
        #if os(iOS)
        locationManager.stopUpdatingHeading()
        #endif
    }

    // MARK: - Permissions

    /// Requests foreground location permission when needed.
    public func requestAuthorization() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        default:
            authorizationStatus = locationManager.authorizationStatus
        }
    }

    // MARK: - Power & Precision Profile

    /// Switches power consumption and GPS precision preset, updating both `CLLocationManager`
    /// and `FogOfWarEngine` interpolation granularity so battery-saver mode never leaves fog gaps.
    public func setPowerProfile(_ profile: TrackingPowerProfile) {
        powerProfile = profile
        fogEngine?.setPowerProfile(profile)
        applyPowerProfile(profile)
    }

    private func applyPowerProfile(_ profile: TrackingPowerProfile) {
        locationManager.distanceFilter = profile.distanceFilterMeters
        maxAcceptedGPSAccuracyMeters = profile.maxAcceptableHorizontalAccuracyMeters

        switch profile {
        case .highAccuracy:
            locationManager.desiredAccuracy = kCLLocationAccuracyBest
            locationManager.activityType = .fitness
            minimumGPSDisplacementMeters = 2.5
        case .balanced:
            locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            locationManager.activityType = .fitness
            minimumGPSDisplacementMeters = 5.0
        case .batterySaver:
            locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            locationManager.activityType = .other
            minimumGPSDisplacementMeters = 10.0
        }

        if hasLocationBackgroundMode {
            locationManager.pausesLocationUpdatesAutomatically = profile.pausesLocationUpdatesAutomatically
        }
    }

    private var hasLocationBackgroundMode: Bool {
        guard let backgroundModes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] else {
            return false
        }
        return backgroundModes.contains("location")
    }

    // MARK: - Mode Switching

    /// Seamlessly switches between real GPS and virtual exploration modes.
    public func setTrackingMode(_ mode: TrackingMode) {
        guard mode != trackingMode else { return }
        let wasActive = trackingStatus == .active

        stopActiveSource()
        trackingMode = mode
        lastErrorMessage = nil
        lastAcceptedGPSLocation = nil
        isSystemLocationPaused = false
        markTrackBreak()

        switch mode {
        case .gps:
            isJoystickActive = false
            virtualPlayer.setJoystickInput(headingDegrees: headingDegrees, throttle: 0)
            speedMetersPerSecond = 0
            requestAuthorization()
            if wasActive {
                startGPSUpdates()
                trackingStatus = .active
            } else {
                trackingStatus = .idle
            }

        case .virtual:
            let snap = virtualPlayer.snapshot
            virtualSnapshot = snap
            currentCoordinate = snap.currentCoordinate
            headingDegrees = snap.headingDegrees
            speedMetersPerSecond = (wasActive && !isJoystickActive) ? snap.effectiveMetersPerSecond : 0
            if wasActive {
                virtualPlayer.play()
                if !isJoystickActive {
                    emitCurrentVirtualPosition(isInitialStep: true)
                    startVirtualLoop(interval: 0.25)
                } else if snap.joystickThrottle > 0 {
                    startVirtualLoop(interval: 0.1)
                }
                trackingStatus = .active
            } else {
                trackingStatus = .idle
            }
        }
    }

    // MARK: - Tracking Controls

    /// Starts or resumes tracking in the active `trackingMode`.
    public func startTracking() {
        lastErrorMessage = nil
        switch trackingMode {
        case .gps:
            lastAcceptedGPSLocation = nil
            markTrackBreak()
            requestAuthorization()
            startGPSUpdates()
            trackingStatus = .active

        case .virtual:
            if isJoystickActive {
                virtualPlayer.play()
                syncVirtualSnapshot()
                trackingStatus = .active
                if virtualSnapshot.joystickThrottle > 0 {
                    startVirtualLoop(interval: 0.1)
                }
                return
            }
            if virtualPlayer.snapshot.state == .completed {
                virtualPlayer.reset()
                sessionDistanceMeters = 0
                elapsedActiveSeconds = 0
                markTrackBreak()
            } else if trackingStatus == .idle {
                markTrackBreak()
            }
            virtualPlayer.play()
            syncVirtualSnapshot()
            emitCurrentVirtualPosition(isInitialStep: true)
            startVirtualLoop(interval: 0.25)
            trackingStatus = .active
        }
    }

    /// Pauses active tracking without clearing current session metrics.
    public func pauseTracking() {
        guard trackingStatus == .active else { return }
        stopActiveSource()
        if trackingMode == .virtual {
            if isJoystickActive {
                virtualPlayer.setJoystickInput(headingDegrees: headingDegrees, throttle: 0)
            }
            virtualPlayer.pause()
            syncVirtualSnapshot()
        } else {
            lastAcceptedGPSLocation = nil
            markTrackBreak()
        }
        speedMetersPerSecond = 0
        isSystemLocationPaused = false
        trackingStatus = .paused
    }

    /// Resumes from a paused state.
    public func resumeTracking() {
        switch trackingStatus {
        case .paused:
            if trackingMode == .virtual {
                virtualPlayer.resume()
                syncVirtualSnapshot()
                if isJoystickActive {
                    if virtualSnapshot.joystickThrottle > 0 {
                        startVirtualLoop(interval: 0.1)
                    }
                } else {
                    startVirtualLoop(interval: 0.25)
                }
                trackingStatus = .active
            } else {
                lastAcceptedGPSLocation = nil
                markTrackBreak()
                startGPSUpdates()
                trackingStatus = .active
            }
        case .idle, .completed:
            startTracking()
        case .active:
            break
        }
    }

    /// Toggles between active tracking and paused.
    public func toggleTracking() {
        if trackingStatus == .active {
            pauseTracking()
        } else {
            resumeTracking()
        }
    }

    /// Stops tracking and resets session-specific distance/elapsed timers.
    public func resetTracking() {
        stopActiveSource()
        sessionDistanceMeters = 0
        elapsedActiveSeconds = 0
        speedMetersPerSecond = 0
        lastAcceptedGPSLocation = nil
        isSystemLocationPaused = false
        markTrackBreak()
        fogEngine?.resetSessionDistance()

        if trackingMode == .virtual {
            virtualPlayer.reset()
            syncVirtualSnapshot()
            currentCoordinate = virtualSnapshot.currentCoordinate
            headingDegrees = virtualSnapshot.headingDegrees
        }

        trackingStatus = .idle
    }

    // MARK: - Virtual Player Controls

    /// Selects a curated historical route for virtual exploration and moves the player to its start.
    public func selectRoute(_ route: VirtualRoute) {
        let wasActive = trackingStatus == .active && trackingMode == .virtual
        stopVirtualTimer()

        isJoystickActive = false
        selectedRoute = route
        virtualPlayer.selectRoute(route)
        sessionDistanceMeters = 0
        elapsedActiveSeconds = 0
        markTrackBreak()
        syncVirtualSnapshot()
        currentCoordinate = virtualSnapshot.currentCoordinate
        headingDegrees = virtualSnapshot.headingDegrees

        if wasActive {
            virtualPlayer.play()
            syncVirtualSnapshot()
            emitCurrentVirtualPosition(isInitialStep: true)
            startVirtualLoop(interval: 0.25)
            trackingStatus = .active
        } else {
            trackingStatus = .idle
        }
    }

    /// Selects a curated route by ID.
    @discardableResult
    public func selectRoute(id: String) -> Bool {
        guard let route = VirtualRouteCatalog.route(id: id) else { return false }
        selectRoute(route)
        return true
    }

    /// Updates virtual simulation speed multiplier (supports presets such as 1x, 3x, 5x, 8x, 10x).
    public func setSpeedMultiplier(_ multiplier: Double) {
        virtualPlayer.speedMultiplier = multiplier
        syncVirtualSnapshot()
        speedMultiplier = virtualSnapshot.speedMultiplier
        virtualTargetSpeedKmh = virtualSnapshot.targetSpeedKilometersPerHour
        if trackingMode == .virtual && trackingStatus == .active {
            speedMetersPerSecond = virtualSnapshot.effectiveMetersPerSecond
        }
    }

    /// Starts directional joystick roam standing still (`throttle = 0`) at `coordinate`.
    public func startVirtualJoystickMode(at coordinate: GeoCoordinate? = nil) {
        stopActiveSource()
        trackingMode = .virtual
        lastErrorMessage = nil
        lastAcceptedGPSLocation = nil
        isSystemLocationPaused = false
        isJoystickActive = true
        markTrackBreak()

        let startCoord = coordinate ?? currentCoordinate ?? virtualPlayer.snapshot.currentCoordinate
        virtualPlayer.startJoystickRoam(from: startCoord, speedKilometersPerHour: virtualTargetSpeedKmh)
        syncVirtualSnapshot()
        currentCoordinate = virtualSnapshot.currentCoordinate
        headingDegrees = virtualSnapshot.headingDegrees
        speedMetersPerSecond = 0
        trackingStatus = .active
    }

    /// Updates virtual joystick direction `[0, 360)` and normalized throttle `[0, 1]`.
    /// Automatically starts the 10Hz drive loop when pushed and stops the timer when released.
    public func updateJoystick(headingDegrees: Double, throttle: Double) {
        if trackingMode != .virtual || !isJoystickActive {
            startVirtualJoystickMode(at: currentCoordinate)
        }

        virtualPlayer.setJoystickInput(headingDegrees: headingDegrees, throttle: throttle)
        syncVirtualSnapshot()
        self.headingDegrees = virtualSnapshot.headingDegrees

        if virtualSnapshot.joystickThrottle > 0 {
            trackingStatus = .active
            speedMetersPerSecond = virtualSnapshot.currentSpeedMetersPerSecond
            if virtualTimer == nil {
                startVirtualLoop(interval: 0.1)
            }
        } else {
            speedMetersPerSecond = 0
            stopVirtualTimer()
        }
    }

    /// Updates target simulation speed in km/h (`1.0...120.0 km/h`) and syncs to `VirtualPlayerEngine`.
    public func setVirtualSpeed(kmh: Double) {
        let clamped = min(120.0, max(1.0, kmh))
        virtualTargetSpeedKmh = clamped
        virtualPlayer.setTargetSpeedKilometersPerHour(clamped)
        syncVirtualSnapshot()
        speedMultiplier = virtualSnapshot.speedMultiplier

        if trackingMode == .virtual && trackingStatus == .active {
            if isJoystickActive && virtualSnapshot.joystickThrottle <= 0 {
                speedMetersPerSecond = 0
            } else {
                speedMetersPerSecond = virtualSnapshot.currentSpeedMetersPerSecond > 0
                    ? virtualSnapshot.currentSpeedMetersPerSecond
                    : virtualSnapshot.effectiveMetersPerSecond
            }
        }
    }

    /// Starts organic free-roam simulation from `coordinate` (or current coordinate).
    public func startFreeRoam(from coordinate: GeoCoordinate? = nil, headingDegrees: Double = 45.0) {
        if trackingMode != .virtual {
            setTrackingMode(.virtual)
        }
        stopVirtualTimer()
        isJoystickActive = false
        markTrackBreak()
        virtualPlayer.startFreeRoam(from: coordinate ?? currentCoordinate, headingDegrees: headingDegrees)
        syncVirtualSnapshot()
        currentCoordinate = virtualSnapshot.currentCoordinate
        self.headingDegrees = virtualSnapshot.headingDegrees
        emitCurrentVirtualPosition(isInitialStep: true)
        startVirtualLoop(interval: 0.25)
        trackingStatus = .active
    }

    /// Updates virtual free-roam heading in degrees `[0, 360)`.
    public func setFreeRoamHeading(_ degrees: Double) {
        virtualPlayer.setFreeRoamHeading(degrees)
        syncVirtualSnapshot()
        headingDegrees = virtualSnapshot.headingDegrees
    }

    /// Manually advances the virtual simulation by `deltaTime` seconds (useful for deterministic previews/tests).
    public func stepVirtualPlayer(deltaTime: TimeInterval) {
        guard trackingMode == .virtual else { return }
        advanceVirtualSimulation(deltaTime: deltaTime, timestamp: Date())
    }

    // MARK: - Private Configuration & Loop

    private func configureLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.activityType = .fitness
        locationManager.distanceFilter = 4.0
        #if os(iOS)
        locationManager.headingFilter = 5.0
        #endif

        if hasLocationBackgroundMode {
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.pausesLocationUpdatesAutomatically = powerProfile.pausesLocationUpdatesAutomatically
        }
    }

    private func startGPSUpdates() {
        locationManager.startUpdatingLocation()
        #if os(iOS)
        if CLLocationManager.headingAvailable() {
            locationManager.startUpdatingHeading()
        }
        #endif
    }

    private func stopActiveSource() {
        stopVirtualTimer()
        locationManager.stopUpdatingLocation()
        #if os(iOS)
        locationManager.stopUpdatingHeading()
        #endif
    }

    private func startVirtualLoop(interval: TimeInterval = 0.25) {
        stopVirtualTimer()
        lastTickDate = Date()
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleVirtualTimerTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        virtualTimer = timer
    }

    private func stopVirtualTimer() {
        virtualTimer?.invalidate()
        virtualTimer = nil
        lastTickDate = nil
    }

    private func handleVirtualTimerTick() {
        guard trackingMode == .virtual, trackingStatus == .active else {
            stopVirtualTimer()
            return
        }
        let now = Date()
        let deltaTime = min(1.0, max(0.02, now.timeIntervalSince(lastTickDate ?? now)))
        lastTickDate = now
        advanceVirtualSimulation(deltaTime: deltaTime, timestamp: now)
    }

    private func markTrackBreak() {
        pendingTrackBreak = true
        fogEngine?.markTrackBreak()
    }

    private func advanceVirtualSimulation(deltaTime: TimeInterval, timestamp: Date) {
        let previousCoord = virtualPlayer.snapshot.currentCoordinate
        guard let newCoord = virtualPlayer.tick(deltaTime: deltaTime) else {
            syncVirtualSnapshot()
            if isJoystickActive {
                speedMetersPerSecond = 0
                stopVirtualTimer()
            } else if virtualSnapshot.state == .completed {
                completeVirtualRoute()
            }
            return
        }

        let stepDistance = previousCoord.distance(to: newCoord)
        sessionDistanceMeters += stepDistance
        elapsedActiveSeconds += deltaTime
        syncVirtualSnapshot()

        let snapSpeed = virtualSnapshot.currentSpeedMetersPerSecond > 0
            ? virtualSnapshot.currentSpeedMetersPerSecond
            : virtualSnapshot.effectiveMetersPerSecond

        let isSegmentStart = pendingTrackBreak
        let sample = LocationSample(
            coordinate: newCoord,
            timestamp: timestamp,
            horizontalAccuracy: 5.0,
            altitudeMeters: virtualSnapshot.currentAltitudeMeters,
            speedMetersPerSecond: snapSpeed,
            headingDegrees: virtualSnapshot.headingDegrees,
            isSimulated: true,
            startsNewSegment: isSegmentStart
        )
        publishSample(sample)

        if virtualSnapshot.state == .completed {
            completeVirtualRoute()
        }
    }

    private func emitCurrentVirtualPosition(isInitialStep: Bool) {
        let snap = virtualPlayer.snapshot
        let snapSpeed = snap.currentSpeedMetersPerSecond > 0
            ? snap.currentSpeedMetersPerSecond
            : snap.effectiveMetersPerSecond
        let sample = LocationSample(
            coordinate: snap.currentCoordinate,
            timestamp: Date(),
            horizontalAccuracy: 5.0,
            altitudeMeters: snap.currentAltitudeMeters,
            speedMetersPerSecond: isInitialStep ? snapSpeed : 0,
            headingDegrees: snap.headingDegrees,
            isSimulated: true,
            startsNewSegment: pendingTrackBreak
        )
        publishSample(sample)
    }

    private func completeVirtualRoute() {
        stopVirtualTimer()
        speedMetersPerSecond = 0
        trackingStatus = .completed
    }

    private func syncVirtualSnapshot() {
        virtualSnapshot = virtualPlayer.snapshot
    }

    private func publishSample(_ sample: LocationSample) {
        pendingTrackBreak = false
        currentCoordinate = sample.coordinate
        headingDegrees = sample.headingDegrees
        speedMetersPerSecond = sample.speedMetersPerSecond
        if let altitude = sample.altitudeMeters {
            currentAltitudeMeters = altitude
        }
        latestSample = sample

        if let fogEngine {
            let result = fogEngine.processLocation(
                sample.coordinate,
                timestamp: sample.timestamp,
                accuracy: sample.horizontalAccuracy,
                altitudeMeters: sample.altitudeMeters,
                speedMetersPerSecond: sample.speedMetersPerSecond
            )
            latestRevealResult = result
            revealPublisher.send(result)

            if let geofenceManager, geofenceManager.isGeofencingEnabled {
                geofenceManager.refreshIfNeeded(
                    around: sample.coordinate,
                    landmarks: fogEngine.landmarks,
                    unlockedStages: fogEngine.progress.landmarkVisitCounts
                )
            }
        } else if let geofenceManager, geofenceManager.isGeofencingEnabled {
            geofenceManager.refreshIfNeeded(
                around: sample.coordinate,
                landmarks: LandmarkCatalog.all,
                unlockedStages: [:]
            )
        }
    }

    // MARK: - Real GPS Filtering

    private func processIncomingGPSLocation(_ location: CLLocation) {
        guard trackingMode == .gps, trackingStatus == .active else { return }

        // Reject invalid, stale, or low-precision fixes.
        guard location.horizontalAccuracy >= 0,
              location.horizontalAccuracy <= maxAcceptedGPSAccuracyMeters,
              abs(location.timestamp.timeIntervalSinceNow) <= 15.0 else {
            return
        }

        let newGeo = location.coordinate.geoCoordinate
        let validAltitude: Double? = location.verticalAccuracy >= 0 ? location.altitude : nil
        var computedSpeed = location.speed >= 0 ? location.speed : 0
        var computedHeading = location.course >= 0 ? location.course : headingDegrees

        if let previous = lastAcceptedGPSLocation {
            let deltaMeters = location.distance(from: previous)
            let deltaTime = location.timestamp.timeIntervalSince(previous.timestamp)

            // Suppress stationary GPS jitter.
            if deltaMeters < minimumGPSDisplacementMeters && computedSpeed < 0.35 {
                speedMetersPerSecond = 0
                return
            }

            if deltaTime > 0.1 {
                elapsedActiveSeconds += min(deltaTime, 10.0)
                if location.speed < 0 {
                    computedSpeed = deltaMeters / deltaTime
                }
            }
            if location.course < 0 && deltaMeters >= 1.5 {
                let prevGeo = previous.coordinate.geoCoordinate
                computedHeading = prevGeo.bearing(to: newGeo)
            }
            sessionDistanceMeters += deltaMeters
        }

        lastAcceptedGPSLocation = location
        isSystemLocationPaused = false

        let sample = LocationSample(
            coordinate: newGeo,
            timestamp: location.timestamp,
            horizontalAccuracy: location.horizontalAccuracy,
            altitudeMeters: validAltitude,
            speedMetersPerSecond: computedSpeed,
            headingDegrees: computedHeading,
            isSimulated: false,
            startsNewSegment: pendingTrackBreak
        )
        publishSample(sample)
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationTrackingService: CLLocationManagerDelegate {

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        let reduced = (manager.accuracyAuthorization == .reducedAccuracy)
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorizationStatus = status
            self.isReducedAccuracy = reduced
            if self.trackingMode == .gps && self.trackingStatus == .active {
                #if os(iOS)
                let isAuthorized = (status == .authorizedWhenInUse || status == .authorizedAlways)
                #else
                let isAuthorized = (status == .authorizedAlways)
                #endif
                if isAuthorized {
                    self.startGPSUpdates()
                } else if status == .denied || status == .restricted {
                    self.lastErrorMessage = "未取得定位權限，請於系統設定中開啟「時代迷霧」位置權限，或切換至虛擬漫步模式。"
                    self.pauseTracking()
                }
            }
        }
    }

    nonisolated public func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in
            guard let self, self.trackingMode == .gps else { return }
            self.isSystemLocationPaused = true
            self.lastAcceptedGPSLocation = nil
            self.speedMetersPerSecond = 0
            self.markTrackBreak()
        }
    }

    nonisolated public func locationManagerDidResumeLocationUpdates(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isSystemLocationPaused = false
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let bestRecent = locations.last else { return }
        Task { @MainActor [weak self] in
            self?.processIncomingGPSLocation(bestRecent)
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let validHeading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        guard validHeading >= 0 else { return }
        Task { @MainActor [weak self] in
            guard let self, self.trackingMode == .gps else { return }
            if self.speedMetersPerSecond < 0.5 {
                self.headingDegrees = validHeading
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, self.trackingMode == .gps else { return }
            self.lastErrorMessage = message
        }
    }
}
