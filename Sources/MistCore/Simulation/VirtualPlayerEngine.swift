import Foundation

/// Playback lifecycle state of `VirtualPlayerEngine`.
public enum VirtualPlayerState: String, Sendable, Codable, Hashable {
    case idle
    case playing
    case paused
    case completed
}

/// Movement mode of `VirtualPlayerEngine`.
public enum VirtualPlayerMode: String, Sendable, Codable, Hashable {
    case guidedRoute
    case freeRoam
}

/// Curated speed presets for joystick simulation (safely below the 70 m/s teleport guard).
public enum VirtualSpeedPreset: String, Sendable, Codable, Hashable, CaseIterable, Identifiable {
    case walk
    case jog
    case bike
    case drive
    case express

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .walk: return "散步"
        case .jog: return "慢跑"
        case .bike: return "單車"
        case .drive: return "車行"
        case .express: return "快速"
        }
    }

    public var kilometersPerHour: Double {
        switch self {
        case .walk: return 4.0
        case .jog: return 9.0
        case .bike: return 20.0
        case .drive: return 60.0
        case .express: return 120.0
        }
    }

    public var metersPerSecond: Double {
        kilometersPerHour / 3.6
    }
}

/// Immutable status snapshot of the virtual explorer for UI HUD binding.
public struct VirtualPlayerSnapshot: Sendable, Hashable {
    public let state: VirtualPlayerState
    public let mode: VirtualPlayerMode
    public let routeID: String?
    public let routeName: String?
    public let currentCoordinate: GeoCoordinate
    public let headingDegrees: Double
    public let speedMultiplier: Double
    public let baseMetersPerSecond: Double
    public let effectiveMetersPerSecond: Double
    public let distanceWalkedOnRoute: Double
    public let totalRouteDistance: Double
    public let routeProgress: Double
    public let waypointIndex: Int
    public let currentAltitudeMeters: Double
    public let currentSpeedMetersPerSecond: Double
    public let targetSpeedKilometersPerHour: Double
    public let joystickThrottle: Double

    public init(
        state: VirtualPlayerState,
        mode: VirtualPlayerMode,
        routeID: String?,
        routeName: String?,
        currentCoordinate: GeoCoordinate,
        headingDegrees: Double,
        speedMultiplier: Double,
        baseMetersPerSecond: Double,
        effectiveMetersPerSecond: Double,
        distanceWalkedOnRoute: Double,
        totalRouteDistance: Double,
        routeProgress: Double,
        waypointIndex: Int,
        currentAltitudeMeters: Double = 12.0,
        currentSpeedMetersPerSecond: Double = 0.0,
        targetSpeedKilometersPerHour: Double = 5.04,
        joystickThrottle: Double = 0.0
    ) {
        self.state = state
        self.mode = mode
        self.routeID = routeID
        self.routeName = routeName
        self.currentCoordinate = currentCoordinate
        self.headingDegrees = headingDegrees
        self.speedMultiplier = speedMultiplier
        self.baseMetersPerSecond = baseMetersPerSecond
        self.effectiveMetersPerSecond = effectiveMetersPerSecond
        self.distanceWalkedOnRoute = distanceWalkedOnRoute
        self.totalRouteDistance = totalRouteDistance
        self.routeProgress = routeProgress
        self.waypointIndex = waypointIndex
        self.currentAltitudeMeters = currentAltitudeMeters
        self.currentSpeedMetersPerSecond = currentSpeedMetersPerSecond
        self.targetSpeedKilometersPerHour = targetSpeedKilometersPerHour
        self.joystickThrottle = joystickThrottle
    }
}

/// Simulates walking or jogging along curated historical routes or free-roam bearings,
/// enabling iOS Simulator testing without hardware GPS.
public final class VirtualPlayerEngine: @unchecked Sendable {
    private let lock = NSLock()

    private var _state: VirtualPlayerState = .idle
    private var _mode: VirtualPlayerMode = .guidedRoute
    private var _selectedRoute: VirtualRoute
    private var _currentCoordinate: GeoCoordinate
    private var _headingDegrees: Double = 0
    private var _speedMultiplier: Double = 1.0
    private var _baseMetersPerSecond: Double = 1.4 // ~5.0 km/h walking speed
    private var _waypointIndex: Int = 0
    private var _segmentOffsetMeters: Double = 0
    private var _distanceWalkedOnRoute: Double = 0
    private var _totalRouteDistance: Double = 0
    private var _freeRoamElapsedSeconds: Double = 0
    private var _currentAltitudeMeters: Double = 12.0
    private var _joystickThrottle: Double = 0.0
    private var _isJoystickControlled: Bool = false
    private static let joystickDeadzone: Double = 0.08

    public init(
        initialRoute: VirtualRoute = VirtualRouteCatalog.taipeiHeritageExpress,
        baseMetersPerSecond: Double = 1.4,
        speedMultiplier: Double = 1.0
    ) {
        self._selectedRoute = initialRoute
        self._currentCoordinate = initialRoute.waypoints.first ?? GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        self._baseMetersPerSecond = max(0.25, baseMetersPerSecond)
        self._speedMultiplier = min(20.0, max(0.5, speedMultiplier))
        self._totalRouteDistance = initialRoute.totalDistanceMeters
        self._currentAltitudeMeters = initialRoute.waypointAltitudesMeters?.first ?? 12.0
        if initialRoute.waypoints.count >= 2 {
            self._headingDegrees = initialRoute.waypoints[0].bearing(to: initialRoute.waypoints[1])
        }
    }

    public var snapshot: VirtualPlayerSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return makeSnapshotLocked()
    }

    /// Current normalized joystick throttle in `[0, 1]` (values below `0.08` snap to `0`).
    public var joystickThrottle: Double {
        lock.lock()
        defer { lock.unlock() }
        return _joystickThrottle
    }

    /// Whether the engine is currently driven by directional joystick controls.
    public var isJoystickControlled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isJoystickControlled
    }

    public var speedMultiplier: Double {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _speedMultiplier
        }
        set {
            lock.lock()
            _speedMultiplier = min(20.0, max(0.5, newValue))
            lock.unlock()
        }
    }

    public var baseMetersPerSecond: Double {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _baseMetersPerSecond
        }
        set {
            lock.lock()
            _baseMetersPerSecond = max(0.25, newValue)
            lock.unlock()
        }
    }

    /// Selects a guided route and resets position to its first waypoint.
    public func selectRoute(_ route: VirtualRoute) {
        lock.lock()
        _mode = .guidedRoute
        _isJoystickControlled = false
        _joystickThrottle = 0
        _selectedRoute = route
        _state = .idle
        _waypointIndex = 0
        _segmentOffsetMeters = 0
        _distanceWalkedOnRoute = 0
        _totalRouteDistance = route.totalDistanceMeters
        _currentCoordinate = route.waypoints.first ?? _currentCoordinate
        _currentAltitudeMeters = route.waypointAltitudesMeters?.first ?? 12.0
        if route.waypoints.count >= 2 {
            _headingDegrees = route.waypoints[0].bearing(to: route.waypoints[1])
        }
        lock.unlock()
    }

    /// Selects a built-in route by ID if present.
    @discardableResult
    public func selectRoute(id: String) -> Bool {
        guard let route = VirtualRouteCatalog.route(id: id) else { return false }
        selectRoute(route)
        return true
    }

    /// Switches into organic free-roam mode starting at `coordinate`.
    public func startFreeRoam(
        from coordinate: GeoCoordinate? = nil,
        headingDegrees: Double = 45.0
    ) {
        lock.lock()
        _mode = .freeRoam
        _isJoystickControlled = false
        _joystickThrottle = 0
        if let coordinate {
            _currentCoordinate = coordinate
        }
        _headingDegrees = Self.normalizedBearing(headingDegrees)
        _distanceWalkedOnRoute = 0
        _totalRouteDistance = 0
        _freeRoamElapsedSeconds = 0
        _state = .playing
        lock.unlock()
    }

    /// Switches into directional joystick roam standing still (`throttle = 0`) at `coordinate`.
    public func startJoystickRoam(
        from coordinate: GeoCoordinate,
        speedKilometersPerHour: Double = 9.0
    ) {
        lock.lock()
        _mode = .freeRoam
        _isJoystickControlled = true
        _joystickThrottle = 0
        _currentCoordinate = coordinate
        _distanceWalkedOnRoute = 0
        _totalRouteDistance = 0
        _freeRoamElapsedSeconds = 0
        setTargetSpeedLocked(speedKilometersPerHour)
        _state = .playing
        lock.unlock()
    }

    /// Updates joystick bearing `[0, 360)` and normalized throttle `[0, 1]` (below `0.08` deadzone stops movement).
    public func setJoystickInput(headingDegrees: Double, throttle: Double) {
        lock.lock()
        _mode = .freeRoam
        _isJoystickControlled = true
        let clampedThrottle = min(1.0, max(0.0, throttle))
        _joystickThrottle = clampedThrottle < Self.joystickDeadzone ? 0.0 : clampedThrottle
        _headingDegrees = Self.normalizedBearing(headingDegrees)
        if _joystickThrottle > 0 && _state != .playing {
            _state = .playing
        }
        lock.unlock()
    }

    /// Sets the target movement speed in km/h (`1.0...120.0 km/h`, safely under the 70 m/s teleport guard).
    public func setTargetSpeedKilometersPerHour(_ kmh: Double) {
        lock.lock()
        setTargetSpeedLocked(kmh)
        lock.unlock()
    }

    /// Updates free-roam heading in degrees `[0, 360)`.
    public func setFreeRoamHeading(_ degrees: Double) {
        lock.lock()
        _headingDegrees = Self.normalizedBearing(degrees)
        lock.unlock()
    }

    public func play() {
        lock.lock()
        if _state == .completed && _mode == .guidedRoute {
            resetRouteLocked()
        }
        _state = .playing
        lock.unlock()
    }

    public func pause() {
        lock.lock()
        if _state == .playing {
            _state = .paused
        }
        lock.unlock()
    }

    public func resume() {
        lock.lock()
        if _state == .paused || _state == .idle {
            _state = .playing
        }
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        _state = .idle
        if _mode == .guidedRoute {
            resetRouteLocked()
        }
        lock.unlock()
    }

    public func reset() {
        lock.lock()
        _state = .idle
        if _mode == .guidedRoute {
            resetRouteLocked()
        } else {
            _distanceWalkedOnRoute = 0
            _freeRoamElapsedSeconds = 0
        }
        lock.unlock()
    }

    /// Advances simulation by `deltaTime` seconds and returns the updated `GeoCoordinate` if moving.
    @discardableResult
    public func tick(deltaTime: TimeInterval) -> GeoCoordinate? {
        guard deltaTime > 0 else { return nil }
        lock.lock()
        defer { lock.unlock() }

        guard _state == .playing else { return nil }
        if _isJoystickControlled && _joystickThrottle <= 0 {
            return nil
        }
        let throttleFactor = _isJoystickControlled ? _joystickThrottle : 1.0
        let stepMeters = _baseMetersPerSecond * _speedMultiplier * throttleFactor * deltaTime

        switch _mode {
        case .guidedRoute:
            return advanceGuidedRouteLocked(byMeters: stepMeters)
        case .freeRoam:
            return advanceFreeRoamLocked(byMeters: stepMeters, deltaTime: deltaTime)
        }
    }

    /// Convenience helper that advances simulation by `deltaTime` and feeds the position,
    /// altitude, and speed to `fogEngine`.
    @discardableResult
    public func step(
        deltaTime: TimeInterval,
        into fogEngine: FogOfWarEngine,
        timestamp: Date = Date()
    ) -> FogRevealResult? {
        guard let coordinate = tick(deltaTime: deltaTime) else {
            return nil
        }
        let snap = snapshot
        return fogEngine.processLocation(
            coordinate,
            timestamp: timestamp,
            altitudeMeters: snap.currentAltitudeMeters,
            speedMetersPerSecond: snap.currentSpeedMetersPerSecond
        )
    }

    /// Pre-generates a finite coordinate stream across the current route for deterministic previews or tests.
    public func generateCoordinateStream(
        stepDeltaTime: TimeInterval = 1.0,
        maxSteps: Int = 5_000
    ) -> [GeoCoordinate] {
        var coords: [GeoCoordinate] = []
        let initial = snapshot.currentCoordinate
        coords.append(initial)
        play()
        for _ in 0..<maxSteps {
            if let next = tick(deltaTime: stepDeltaTime) {
                coords.append(next)
            }
            if snapshot.state == .completed {
                break
            }
        }
        return coords
    }

    // MARK: - Private Locked Helpers

    private func resetRouteLocked() {
        _waypointIndex = 0
        _segmentOffsetMeters = 0
        _distanceWalkedOnRoute = 0
        _currentCoordinate = _selectedRoute.waypoints.first ?? _currentCoordinate
        _currentAltitudeMeters = _selectedRoute.waypointAltitudesMeters?.first ?? 12.0
        if _selectedRoute.waypoints.count >= 2 {
            _headingDegrees = _selectedRoute.waypoints[0].bearing(to: _selectedRoute.waypoints[1])
        }
    }

    private func advanceGuidedRouteLocked(byMeters stepMeters: Double) -> GeoCoordinate? {
        let waypoints = _selectedRoute.waypoints
        let altitudes = _selectedRoute.waypointAltitudesMeters
        guard waypoints.count >= 2 else {
            _state = .completed
            return _currentCoordinate
        }

        var remaining = stepMeters
        while remaining > 0 {
            if _waypointIndex >= waypoints.count - 1 {
                if _selectedRoute.isLoop {
                    _waypointIndex = 0
                    _segmentOffsetMeters = 0
                } else {
                    _currentCoordinate = waypoints[waypoints.count - 1]
                    if let lastAlt = altitudes?.last {
                        _currentAltitudeMeters = lastAlt
                    }
                    _distanceWalkedOnRoute = _totalRouteDistance
                    _state = .completed
                    return _currentCoordinate
                }
            }

            let start = waypoints[_waypointIndex]
            let end = waypoints[_waypointIndex + 1]
            let segmentLength = max(0.001, start.distance(to: end))
            let leftInSegment = segmentLength - _segmentOffsetMeters

            if remaining < leftInSegment {
                _segmentOffsetMeters += remaining
                _distanceWalkedOnRoute = min(_totalRouteDistance, _distanceWalkedOnRoute + remaining)
                let fraction = _segmentOffsetMeters / segmentLength
                _currentCoordinate = start.interpolated(to: end, fraction: fraction)
                _headingDegrees = start.bearing(to: end)
                if let altitudes, _waypointIndex + 1 < altitudes.count {
                    let startAlt = altitudes[_waypointIndex]
                    let endAlt = altitudes[_waypointIndex + 1]
                    _currentAltitudeMeters = startAlt + (endAlt - startAlt) * fraction
                } else {
                    _currentAltitudeMeters = 12.0 + 3.0 * sin(_distanceWalkedOnRoute / 250.0)
                }
                remaining = 0
            } else {
                _distanceWalkedOnRoute = min(_totalRouteDistance, _distanceWalkedOnRoute + leftInSegment)
                remaining -= leftInSegment
                _waypointIndex += 1
                _segmentOffsetMeters = 0
                _currentCoordinate = end
                _headingDegrees = start.bearing(to: end)
                if let altitudes, _waypointIndex < altitudes.count {
                    _currentAltitudeMeters = altitudes[_waypointIndex]
                }
            }
        }

        return _currentCoordinate
    }

    private func advanceFreeRoamLocked(byMeters stepMeters: Double, deltaTime: TimeInterval) -> GeoCoordinate {
        _freeRoamElapsedSeconds += deltaTime
        if !_isJoystickControlled {
            // Gentle sinusoidal wandering (+/- 6 degrees/sec) so classic free roam explores organically.
            let gentleDrift = sin(_freeRoamElapsedSeconds * 0.35) * 6.0 * deltaTime
            _headingDegrees = Self.normalizedBearing(_headingDegrees + gentleDrift)
        }
        _currentCoordinate = _currentCoordinate.moved(byMeters: stepMeters, bearingDegrees: _headingDegrees)
        _distanceWalkedOnRoute += stepMeters
        _currentAltitudeMeters = 12.0 + 4.5 * sin(_distanceWalkedOnRoute / 180.0)
        return _currentCoordinate
    }

    private func setTargetSpeedLocked(_ kmh: Double) {
        let clampedKmh = min(120.0, max(1.0, kmh))
        _baseMetersPerSecond = clampedKmh / 3.6
        _speedMultiplier = 1.0
    }

    private static func normalizedBearing(_ degrees: Double) -> Double {
        ((degrees.truncatingRemainder(dividingBy: 360.0)) + 360.0)
            .truncatingRemainder(dividingBy: 360.0)
    }

    private func makeSnapshotLocked() -> VirtualPlayerSnapshot {
        let progress: Double
        if _mode == .guidedRoute && _totalRouteDistance > 0 {
            progress = min(1.0, max(0.0, _distanceWalkedOnRoute / _totalRouteDistance))
        } else {
            progress = 0
        }
        let throttleFactor = _isJoystickControlled ? _joystickThrottle : 1.0
        let effectiveSpeed = _baseMetersPerSecond * _speedMultiplier * throttleFactor
        let activeSpeed = (_state == .playing) ? effectiveSpeed : 0.0
        let targetKmh = _baseMetersPerSecond * _speedMultiplier * 3.6
        let displayName: String
        if _mode == .guidedRoute {
            displayName = _selectedRoute.name
        } else {
            displayName = _isJoystickControlled ? "虛擬搖桿漫步" : "自由漫步模式"
        }

        return VirtualPlayerSnapshot(
            state: _state,
            mode: _mode,
            routeID: _mode == .guidedRoute ? _selectedRoute.id : nil,
            routeName: displayName,
            currentCoordinate: _currentCoordinate,
            headingDegrees: _headingDegrees,
            speedMultiplier: _speedMultiplier,
            baseMetersPerSecond: _baseMetersPerSecond,
            effectiveMetersPerSecond: effectiveSpeed,
            distanceWalkedOnRoute: _distanceWalkedOnRoute,
            totalRouteDistance: _totalRouteDistance,
            routeProgress: progress,
            waypointIndex: _waypointIndex,
            currentAltitudeMeters: _currentAltitudeMeters,
            currentSpeedMetersPerSecond: activeSpeed,
            targetSpeedKilometersPerHour: targetKmh,
            joystickThrottle: _isJoystickControlled ? _joystickThrottle : 0.0
        )
    }
}
