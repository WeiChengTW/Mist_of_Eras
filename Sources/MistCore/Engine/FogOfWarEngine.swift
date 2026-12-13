import Foundation

/// Parameters controlling fog grid resolution, clearing radius, path interpolation, and revisit cooldown.
public struct FogConfiguration: Sendable, Codable, Hashable {
    public let zoomLevel: Int
    public let clearRadiusMeters: Double
    public let interpolationStepMeters: Double
    public let maxTrackJumpMeters: Double
    public let referenceAreaSquareMeters: Double
    public let revisitCooldownSeconds: TimeInterval
    public let landmarkRevisitCooldownSeconds: TimeInterval
    public let journeyAutoSplitIdleSeconds: TimeInterval
    public let journeyAutoSplitMidnightGapSeconds: TimeInterval
    public let maxLandmarkUnlockRadiusMeters: Double

    public static let `default` = FogConfiguration(
        zoomLevel: WebMercatorProjection.defaultZoom,
        clearRadiusMeters: 45.0,
        interpolationStepMeters: 10.0,
        maxTrackJumpMeters: 5_000.0,
        referenceAreaSquareMeters: ExplorerProgress.defaultReferenceAreaSquareMeters,
        revisitCooldownSeconds: 60.0,
        landmarkRevisitCooldownSeconds: 4 * 3600.0,
        journeyAutoSplitIdleSeconds: 30 * 60.0,
        journeyAutoSplitMidnightGapSeconds: 10 * 60.0,
        maxLandmarkUnlockRadiusMeters: 35.0
    )

    public init(
        zoomLevel: Int = WebMercatorProjection.defaultZoom,
        clearRadiusMeters: Double = 45.0,
        interpolationStepMeters: Double = 10.0,
        maxTrackJumpMeters: Double = 5_000.0,
        referenceAreaSquareMeters: Double = ExplorerProgress.defaultReferenceAreaSquareMeters,
        revisitCooldownSeconds: TimeInterval = 60.0,
        landmarkRevisitCooldownSeconds: TimeInterval = 4 * 3600.0,
        journeyAutoSplitIdleSeconds: TimeInterval = 30 * 60.0,
        journeyAutoSplitMidnightGapSeconds: TimeInterval = 10 * 60.0,
        maxLandmarkUnlockRadiusMeters: Double = 35.0
    ) {
        self.zoomLevel = min(23, max(14, zoomLevel))
        self.clearRadiusMeters = max(5.0, clearRadiusMeters)
        self.interpolationStepMeters = max(2.0, interpolationStepMeters)
        self.maxTrackJumpMeters = max(100.0, maxTrackJumpMeters)
        self.referenceAreaSquareMeters = max(1.0, referenceAreaSquareMeters)
        self.revisitCooldownSeconds = max(0.0, revisitCooldownSeconds)
        self.landmarkRevisitCooldownSeconds = max(0.0, landmarkRevisitCooldownSeconds)
        self.journeyAutoSplitIdleSeconds = max(60.0, journeyAutoSplitIdleSeconds)
        self.journeyAutoSplitMidnightGapSeconds = max(60.0, journeyAutoSplitMidnightGapSeconds)
        self.maxLandmarkUnlockRadiusMeters = max(5.0, maxLandmarkUnlockRadiusMeters)
    }

    private enum CodingKeys: String, CodingKey {
        case zoomLevel
        case clearRadiusMeters
        case interpolationStepMeters
        case maxTrackJumpMeters
        case referenceAreaSquareMeters
        case revisitCooldownSeconds
        case landmarkRevisitCooldownSeconds
        case journeyAutoSplitIdleSeconds
        case journeyAutoSplitMidnightGapSeconds
        case maxLandmarkUnlockRadiusMeters
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let zoomLevel = try container.decode(Int.self, forKey: .zoomLevel)
        let clearRadius = try container.decode(Double.self, forKey: .clearRadiusMeters)
        let stepMeters = try container.decode(Double.self, forKey: .interpolationStepMeters)
        let maxJump = try container.decode(Double.self, forKey: .maxTrackJumpMeters)
        let refArea = try container.decode(Double.self, forKey: .referenceAreaSquareMeters)
        let cooldown = try container.decode(TimeInterval.self, forKey: .revisitCooldownSeconds)
        let landmarkCooldown = try container.decodeIfPresent(TimeInterval.self, forKey: .landmarkRevisitCooldownSeconds) ?? (4 * 3600.0)
        let autoSplitIdle = try container.decodeIfPresent(TimeInterval.self, forKey: .journeyAutoSplitIdleSeconds) ?? (30 * 60.0)
        let autoSplitMidnight = try container.decodeIfPresent(TimeInterval.self, forKey: .journeyAutoSplitMidnightGapSeconds) ?? (10 * 60.0)
        let maxUnlock = try container.decodeIfPresent(Double.self, forKey: .maxLandmarkUnlockRadiusMeters) ?? 35.0
        self.init(
            zoomLevel: zoomLevel,
            clearRadiusMeters: clearRadius,
            interpolationStepMeters: stepMeters,
            maxTrackJumpMeters: maxJump,
            referenceAreaSquareMeters: refArea,
            revisitCooldownSeconds: cooldown,
            landmarkRevisitCooldownSeconds: landmarkCooldown,
            journeyAutoSplitIdleSeconds: autoSplitIdle,
            journeyAutoSplitMidnightGapSeconds: autoSplitMidnight,
            maxLandmarkUnlockRadiusMeters: maxUnlock
        )
    }
}

/// Nearest locked heritage site match with exact Haversine distance and 8-point compass direction.
public struct NearestLandmarkMatch: Sendable, Hashable, Identifiable {
    public var id: String { landmark.id }
    public let landmark: HistoricalLandmark
    public let distanceMeters: Double
    public let bearingDegrees: Double
    public let cardinalDirection: String

    public init(
        landmark: HistoricalLandmark,
        distanceMeters: Double,
        bearingDegrees: Double,
        cardinalDirection: String? = nil
    ) {
        self.landmark = landmark
        self.distanceMeters = distanceMeters
        self.bearingDegrees = bearingDegrees
        self.cardinalDirection = cardinalDirection ?? Self.cardinalDirection(for: bearingDegrees)
    }

    /// Converts a `[0, 360)` compass bearing into an 8-direction Traditional Chinese cardinal string.
    public static func cardinalDirection(for bearingDegrees: Double) -> String {
        let normalized = (bearingDegrees.truncatingRemainder(dividingBy: 360.0) + 360.0)
            .truncatingRemainder(dividingBy: 360.0)
        let directions = ["北", "東北", "東", "東南", "南", "西南", "西", "西北"]
        let index = Int(((normalized + 22.5) / 45.0).rounded(.down)) % 8
        return directions[index]
    }
}

/// Core thread-safe fog-of-war exploration engine.
///
/// Tracks explored Web Mercator grid cells, interpolates paths so fast movement never leaves gaps,
/// deduplicates explored ground area, tracks visit depth, unlocks landmarks within radius, and triggers medals/certificates.
public final class FogOfWarEngine: @unchecked Sendable {
    public typealias Configuration = FogConfiguration
    private let lock = NSLock()
    private var _progress: ExplorerProgress
    private var _pendingTrackBreak: Bool = false
    private var _activeFootprintTiles: Set<FogTileKey> = []
    private var _activeLandmarkIDs: Set<String> = []
    private var _powerProfile: TrackingPowerProfile = .balanced
    private var _eraseUndoStack: [ExplorerProgress] = []
    private var _isInEraseStroke: Bool = false
    private var _hasPushedStrokeSnapshot: Bool = false
    private var _journeyStartRouteIndex: Int = 0
    private var _journeyNewlyClearedCount: Int = 0
    private var _formalProgressBeforeSandbox: ExplorerProgress?
    private static let maxEraseUndoCount: Int = 20
    public static let maxPlausibleSpeedMetersPerSecond: Double = 70.0
    public let landmarks: [HistoricalLandmark]
    public let landmarkIndex: LandmarkSpatialIndex
    public let medals: [Medal]
    public let placeOrigins: [PlaceNameOrigin]
    public private(set) var configuration: FogConfiguration

    public init(
        progress: ExplorerProgress = ExplorerProgress(),
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all,
        medals: [Medal] = MedalCatalog.all,
        placeOrigins: [PlaceNameOrigin] = PlaceNameOriginCatalog.all,
        configuration: FogConfiguration = .default
    ) {
        var normalized = progress
        normalized.referenceAreaSquareMeters = configuration.referenceAreaSquareMeters
        self._progress = normalized
        self.landmarks = landmarks
        self.landmarkIndex = LandmarkSpatialIndex.resolved(for: landmarks)
        self.medals = medals
        self.placeOrigins = placeOrigins
        self.configuration = configuration
    }

    /// Snapshot of current exploration state.
    public var progress: ExplorerProgress {
        lock.lock()
        defer { lock.unlock() }
        return _progress
    }

    /// Updates the explorer's display name for future certificates.
    public func setExplorerName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lock.lock()
        _progress.explorerName = trimmed
        _progress.lastUpdatedAt = Date()
        lock.unlock()
    }

    /// Resets the current single-session distance counter (e.g., when starting a new walk).
    public func resetSessionDistance() {
        lock.lock()
        _progress.currentSessionDistanceMeters = 0
        _progress.lastUpdatedAt = Date()
        lock.unlock()
    }

    /// Current tracking power profile preset.
    public var powerProfile: TrackingPowerProfile {
        lock.lock()
        defer { lock.unlock() }
        return _powerProfile
    }

    /// Updates interpolation step precision to match `profile`.
    public func setPowerProfile(_ profile: TrackingPowerProfile) {
        lock.lock()
        _powerProfile = profile
        configuration = FogConfiguration(
            zoomLevel: configuration.zoomLevel,
            clearRadiusMeters: configuration.clearRadiusMeters,
            interpolationStepMeters: profile.interpolationStepMeters,
            maxTrackJumpMeters: configuration.maxTrackJumpMeters,
            referenceAreaSquareMeters: configuration.referenceAreaSquareMeters,
            revisitCooldownSeconds: configuration.revisitCooldownSeconds,
            landmarkRevisitCooldownSeconds: configuration.landmarkRevisitCooldownSeconds,
            journeyAutoSplitIdleSeconds: configuration.journeyAutoSplitIdleSeconds,
            journeyAutoSplitMidnightGapSeconds: configuration.journeyAutoSplitMidnightGapSeconds,
            maxLandmarkUnlockRadiusMeters: configuration.maxLandmarkUnlockRadiusMeters
        )
        lock.unlock()
    }

    /// Marks a track discontinuity so the next `processLocation` clears fog only at the new point
    /// without interpolating a straight line from the previous point or adding travel distance.
    public func markTrackBreak() {
        lock.lock()
        _pendingTrackBreak = true
        _activeFootprintTiles.removeAll(keepingCapacity: true)
        _activeLandmarkIDs.removeAll(keepingCapacity: true)
        lock.unlock()
    }

    /// Replaces the entire progress snapshot (e.g., after loading from disk or backup restore).
    public func replaceProgress(_ newProgress: ExplorerProgress) {
        lock.lock()
        var normalized = newProgress
        normalized.referenceAreaSquareMeters = configuration.referenceAreaSquareMeters
        _progress = normalized
        _pendingTrackBreak = true
        _activeFootprintTiles.removeAll(keepingCapacity: true)
        _activeLandmarkIDs.removeAll(keepingCapacity: true)
        _eraseUndoStack.removeAll(keepingCapacity: true)
        _isInEraseStroke = false
        _hasPushedStrokeSnapshot = false
        _journeyStartRouteIndex = _progress.routeHistory.count
        _journeyNewlyClearedCount = 0
        lock.unlock()
    }

    /// Clears all exploration history, unlocked landmarks, medals, and certificates.
    public func resetAllProgress(explorerName: String? = nil) {
        lock.lock()
        let name = explorerName ?? _progress.explorerName
        _progress = ExplorerProgress(
            explorerName: name,
            referenceAreaSquareMeters: configuration.referenceAreaSquareMeters
        )
        _formalProgressBeforeSandbox = nil
        _pendingTrackBreak = false
        _activeFootprintTiles.removeAll(keepingCapacity: true)
        _activeLandmarkIDs.removeAll(keepingCapacity: true)
        _eraseUndoStack.removeAll(keepingCapacity: true)
        _isInEraseStroke = false
        _hasPushedStrokeSnapshot = false
        _journeyStartRouteIndex = 0
        _journeyNewlyClearedCount = 0
        lock.unlock()
    }

    /// Whether the engine is currently isolated inside a virtual-walk sandbox.
    public var isInVirtualSandbox: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _formalProgressBeforeSandbox != nil
    }

    /// Enters an isolated virtual-walk sandbox without mutating formal exploration progress.
    public func enterVirtualSandbox(freshProgress: ExplorerProgress? = nil) {
        lock.lock()
        if _formalProgressBeforeSandbox == nil {
            _formalProgressBeforeSandbox = _progress
        }
        let formalName = _formalProgressBeforeSandbox?.explorerName ?? _progress.explorerName
        var sandbox = freshProgress ?? ExplorerProgress(
            explorerName: formalName,
            referenceAreaSquareMeters: configuration.referenceAreaSquareMeters
        )
        sandbox.referenceAreaSquareMeters = configuration.referenceAreaSquareMeters
        _progress = sandbox
        _pendingTrackBreak = false
        _activeFootprintTiles.removeAll(keepingCapacity: true)
        _activeLandmarkIDs.removeAll(keepingCapacity: true)
        _eraseUndoStack.removeAll(keepingCapacity: true)
        _isInEraseStroke = false
        _hasPushedStrokeSnapshot = false
        _journeyStartRouteIndex = _progress.routeHistory.count
        _journeyNewlyClearedCount = 0
        lock.unlock()
    }

    /// Exits the virtual-walk sandbox and restores the formal exploration progress snapshot.
    @discardableResult
    public func exitVirtualSandbox() -> Bool {
        lock.lock()
        guard let restored = _formalProgressBeforeSandbox else {
            lock.unlock()
            return false
        }
        _progress = restored
        _formalProgressBeforeSandbox = nil
        _pendingTrackBreak = true
        _activeFootprintTiles.removeAll(keepingCapacity: true)
        _activeLandmarkIDs.removeAll(keepingCapacity: true)
        _eraseUndoStack.removeAll(keepingCapacity: true)
        _isInEraseStroke = false
        _hasPushedStrokeSnapshot = false
        _journeyStartRouteIndex = _progress.routeHistory.count
        _journeyNewlyClearedCount = 0
        lock.unlock()
        return true
    }

    /// Records a reverse-geocoded city/admin result for a 5 km coarse tile into formal progress.
    @discardableResult
    public func recordResolvedCity(
        tileKey: String,
        countryCode: String?,
        adminArea: String?,
        city: String?,
        coordinate: GeoCoordinate,
        visitedAt: Date = Date(),
        timeZone: TimeZone = .current
    ) -> [Medal] {
        lock.lock()
        defer { lock.unlock() }
        guard _formalProgressBeforeSandbox == nil else {
            return []
        }

        _progress.resolvedGeocodeTiles.insert(tileKey)
        _progress.pendingGeocodeTiles.removeValue(forKey: tileKey)

        let dayKey = PlaceVisitRecord.dayKey(for: visitedAt, timeZone: timeZone)
        let trimmedISO = countryCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let resolvedOffline = CountryResolver.shared.resolve(coordinate)
        let iso = (trimmedISO?.isEmpty == false ? trimmedISO : nil) ?? resolvedOffline?.isoCode ?? "XX"
        let countryRecordID = iso != "XX" ? PlaceVisitRecord.countryID(isoCode: iso) : nil

        if let countryRecordID {
            upsertPlaceLocked(
                id: countryRecordID,
                level: .country,
                name: canonicalCountryName(for: iso),
                isoCode: iso,
                parentID: nil,
                coordinate: coordinate,
                timestamp: visitedAt,
                dayKey: dayKey,
                timeZone: timeZone
            )
        }

        let trimmedAdmin = adminArea?.trimmingCharacters(in: .whitespacesAndNewlines)
        var adminRecordID: String?
        if let trimmedAdmin, !trimmedAdmin.isEmpty {
            let id = PlaceVisitRecord.adminAreaID(isoCode: iso, name: trimmedAdmin)
            adminRecordID = id
            upsertPlaceLocked(
                id: id,
                level: .adminArea,
                name: trimmedAdmin,
                isoCode: iso,
                parentID: countryRecordID,
                coordinate: coordinate,
                timestamp: visitedAt,
                dayKey: dayKey,
                timeZone: timeZone
            )
        }

        let trimmedCity = city?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveCity = (trimmedCity?.isEmpty == false ? trimmedCity : nil)
            ?? (trimmedAdmin?.isEmpty == false ? trimmedAdmin : nil)
        if let effectiveCity, !effectiveCity.isEmpty {
            upsertPlaceLocked(
                id: PlaceVisitRecord.cityID(isoCode: iso, name: effectiveCity),
                level: .city,
                name: effectiveCity,
                isoCode: iso,
                parentID: adminRecordID ?? countryRecordID,
                coordinate: coordinate,
                timestamp: visitedAt,
                dayKey: dayKey,
                timeZone: timeZone
            )
        }

        let medalEval = AchievementEvaluator.evaluateMedals(
            into: &_progress,
            landmarks: landmarks,
            medals: medals,
            triggerCoordinate: coordinate,
            timestamp: visitedAt
        )
        _progress.lastUpdatedAt = max(_progress.lastUpdatedAt, visitedAt)
        return medalEval.medals
    }

    /// Backfills offline countries and pending 5 km coarse geocode tiles from existing progress history.
    @discardableResult
    public func backfillVisitedCountries(
        countryResolver: CountryResolver = .shared,
        timeZone: TimeZone = .current
    ) -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard _formalProgressBeforeSandbox == nil else {
            return 0
        }

        let beforeCount = _progress.visitedCountryCount
        struct SampleBucket {
            let tileKey: String
            let coordinate: GeoCoordinate
            let timestamp: Date
            let dayKey: String
        }

        var buckets: [String: SampleBucket] = [:]
        for point in _progress.routeHistory {
            let tileKey = CoarsePlaceGrid.tileKey(for: point.coordinate)
            let dayKey = PlaceVisitRecord.dayKey(for: point.timestamp, timeZone: timeZone)
            let dedupKey = "\(tileKey)|\(dayKey)"
            if buckets[dedupKey] == nil {
                buckets[dedupKey] = SampleBucket(
                    tileKey: tileKey,
                    coordinate: point.coordinate,
                    timestamp: point.timestamp,
                    dayKey: dayKey
                )
            }
        }
        for (cellKey, cell) in _progress.exploredCells {
            let coord = WebMercatorProjection.centerCoordinate(of: cellKey)
            let tileKey = CoarsePlaceGrid.tileKey(for: coord)
            let dayKey = PlaceVisitRecord.dayKey(for: cell.lastVisitedAt, timeZone: timeZone)
            let dedupKey = "\(tileKey)|\(dayKey)"
            if buckets[dedupKey] == nil {
                buckets[dedupKey] = SampleBucket(
                    tileKey: tileKey,
                    coordinate: coord,
                    timestamp: cell.lastVisitedAt,
                    dayKey: dayKey
                )
            }
        }

        var resolvedTilesCache: [String: ResolvedCountry?] = [:]
        var lastCoord: GeoCoordinate?
        var latestDate = _progress.lastUpdatedAt

        for bucket in buckets.values {
            if !_progress.resolvedGeocodeTiles.contains(bucket.tileKey) &&
                _progress.pendingGeocodeTiles[bucket.tileKey] == nil {
                _progress.pendingGeocodeTiles[bucket.tileKey] = CoarsePlaceGrid.centerCoordinate(for: bucket.tileKey) ?? bucket.coordinate
            }

            let resolved: ResolvedCountry?
            if let cached = resolvedTilesCache[bucket.tileKey] {
                resolved = cached
            } else {
                let fresh = countryResolver.resolve(bucket.coordinate)
                resolvedTilesCache[bucket.tileKey] = fresh
                resolved = fresh
            }

            if let resolved {
                upsertPlaceLocked(
                    id: PlaceVisitRecord.countryID(isoCode: resolved.isoCode),
                    level: .country,
                    name: resolved.localizedName,
                    isoCode: resolved.isoCode,
                    parentID: nil,
                    coordinate: bucket.coordinate,
                    timestamp: bucket.timestamp,
                    dayKey: bucket.dayKey,
                    timeZone: timeZone
                )
            }
            lastCoord = bucket.coordinate
            if bucket.timestamp > latestDate {
                latestDate = bucket.timestamp
            }
        }

        if let lastCoord {
            _ = AchievementEvaluator.evaluateMedals(
                into: &_progress,
                landmarks: landmarks,
                medals: medals,
                triggerCoordinate: lastCoord,
                timestamp: latestDate
            )
            _progress.lastUpdatedAt = latestDate
        }

        return max(0, _progress.visitedCountryCount - beforeCount)
    }

    // MARK: - Great-Circle Flight Records (Passport-Only, Zero Fog/Walking Inflation)

    /// Records a flight arc into `_progress.flights` and illuminates departure/arrival countries and airport cities
    /// in `visitedPlaces`, without clearing ground fog or adding walking distance/area.
    @discardableResult
    public func addFlight(_ flight: FlightRecord) -> Bool {
        addFlights([flight]) > 0
    }

    /// Batch-records multiple flight arcs, deduplicating by `FlightRecord.id`, without clearing ground fog or inflating walking metrics.
    @discardableResult
    public func addFlights(_ flights: [FlightRecord]) -> Int {
        guard !flights.isEmpty else { return 0 }
        lock.lock()
        defer { lock.unlock() }

        var existingIDs = Set(_progress.flights.map(\.id))
        var addedCount = 0
        var latestCoord: GeoCoordinate?
        var latestDate = _progress.lastUpdatedAt

        for flight in flights where !existingIDs.contains(flight.id) {
            existingIDs.insert(flight.id)
            _progress.flights.append(flight)
            addedCount += 1

            if _formalProgressBeforeSandbox == nil {
                recordFlightEndpointLocked(
                    coordinate: flight.departureCoordinate,
                    airportCode: flight.departureCode,
                    timestamp: flight.flightDate
                )
                recordFlightEndpointLocked(
                    coordinate: flight.arrivalCoordinate,
                    airportCode: flight.arrivalCode,
                    timestamp: flight.flightDate
                )
                latestCoord = flight.arrivalCoordinate
                if flight.flightDate > latestDate {
                    latestDate = flight.flightDate
                }
            }
        }

        if addedCount > 0 {
            _progress.flights.sort { $0.flightDate < $1.flightDate }
            if _formalProgressBeforeSandbox == nil, let latestCoord {
                _ = AchievementEvaluator.evaluateMedals(
                    into: &_progress,
                    landmarks: landmarks,
                    medals: medals,
                    triggerCoordinate: latestCoord,
                    timestamp: latestDate
                )
            }
            _progress.lastUpdatedAt = max(_progress.lastUpdatedAt, latestDate)
        }
        return addedCount
    }

    /// Removes a recorded flight arc by its identifier.
    @discardableResult
    public func deleteFlight(id: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let before = _progress.flights.count
        _progress.flights.removeAll { $0.id == id }
        let removed = _progress.flights.count < before
        if removed {
            _progress.lastUpdatedAt = Date()
        }
        return removed
    }

    private func recordFlightEndpointLocked(
        coordinate: GeoCoordinate,
        airportCode: String,
        timestamp: Date
    ) {
        let dayKey = PlaceVisitRecord.dayKey(for: timestamp, timeZone: .current)
        let resolvedCountry = CountryResolver.shared.resolve(coordinate)
        let airport = AirportCatalog.airport(code: airportCode)
        let iso = resolvedCountry?.isoCode ?? airport?.countryCode

        if let iso, !iso.isEmpty {
            let countryName = resolvedCountry?.localizedName ?? canonicalCountryName(for: iso)
            let countryID = PlaceVisitRecord.countryID(isoCode: iso)
            upsertPlaceLocked(
                id: countryID,
                level: .country,
                name: countryName,
                isoCode: iso,
                parentID: nil,
                coordinate: coordinate,
                timestamp: timestamp,
                dayKey: dayKey,
                timeZone: .current
            )

            if let airportCity = airport?.city, !airportCity.isEmpty {
                upsertPlaceLocked(
                    id: PlaceVisitRecord.cityID(isoCode: iso, name: airportCity),
                    level: .city,
                    name: airportCity,
                    isoCode: iso,
                    parentID: countryID,
                    coordinate: coordinate,
                    timestamp: timestamp,
                    dayKey: dayKey,
                    timeZone: .current
                )
            }
        }
    }

    /// Starts tracking a fresh live or virtual journey segment for `finalizeCurrentJourney`.
    public func beginJourney() {
        lock.lock()
        _journeyStartRouteIndex = _progress.routeHistory.count
        _journeyNewlyClearedCount = 0
        lock.unlock()
    }

    /// Builds an automatically annotated `JourneyRecord` for the route points accumulated since the last
    /// `beginJourney()` / `finalizeCurrentJourney()` call, resetting the live buffer afterward.
    public func finalizeCurrentJourney(
        title: String? = nil,
        source: JourneySource = .liveGPS
    ) -> JourneyRecord? {
        lock.lock()
        let startIdx = min(_journeyStartRouteIndex, _progress.routeHistory.count)
        let points = Array(_progress.routeHistory[startIdx...])
        let clearedCount = _journeyNewlyClearedCount
        _journeyStartRouteIndex = _progress.routeHistory.count
        _journeyNewlyClearedCount = 0
        lock.unlock()

        guard !points.isEmpty else { return nil }
        return JourneyAnalyzer.buildJourneyRecord(
            title: title,
            source: source,
            routePoints: points,
            newlyClearedCellCount: clearedCount,
            landmarks: landmarks,
            interpolationStepMeters: configuration.interpolationStepMeters,
            maxSegmentJumpMeters: configuration.maxTrackJumpMeters,
            maxLandmarkUnlockRadiusMeters: configuration.maxLandmarkUnlockRadiusMeters
        )
    }

    /// Number of separate visits recorded for `landmarkID` (`0` if never visited).
    public func visitCount(forLandmark landmarkID: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return _progress.landmarkVisitCount(for: landmarkID)
    }

    /// Progressive unlock stage for `landmarkID`.
    public func unlockStage(forLandmark landmarkID: String) -> LandmarkUnlockStage {
        lock.lock()
        defer { lock.unlock() }
        return _progress.unlockStage(for: landmarkID)
    }

    /// Returns landmarks optionally filtered by a specific `HistoricalEra`.
    public func landmarks(in era: HistoricalEra?) -> [HistoricalLandmark] {
        guard let era else { return landmarks }
        return landmarks.filter { $0.era == era }
    }

    /// Saves or updates a personal travel journal note for `landmarkID`.
    public func saveNote(
        for landmarkID: String,
        content: String,
        mood: String = "🏛️ 感動巡禮",
        updatedAt: Date = Date()
    ) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            deleteNote(for: landmarkID)
            return
        }
        lock.lock()
        _progress.landmarkNotes[landmarkID] = LandmarkNote(
            landmarkID: landmarkID,
            content: trimmed,
            mood: mood,
            updatedAt: updatedAt
        )
        _progress.lastUpdatedAt = updatedAt
        lock.unlock()
    }

    /// Deletes any saved travel journal note for `landmarkID`.
    public func deleteNote(for landmarkID: String) {
        lock.lock()
        if _progress.landmarkNotes.removeValue(forKey: landmarkID) != nil {
            _progress.lastUpdatedAt = Date()
        }
        lock.unlock()
    }

    /// Returns the travel journal note for `landmarkID`, if one exists.
    public func note(for landmarkID: String) -> LandmarkNote? {
        lock.lock()
        defer { lock.unlock() }
        return _progress.landmarkNotes[landmarkID]
    }

    /// Returns true if at least one fog-erase operation can be undone.
    public var canUndoErase: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !_eraseUndoStack.isEmpty
    }

    /// Begins a continuous drag-erase gesture so all `eraseFog` calls before `endEraseStroke()`
    /// share at most one undo snapshot.
    public func beginEraseStroke() {
        lock.lock()
        _isInEraseStroke = true
        _hasPushedStrokeSnapshot = false
        lock.unlock()
    }

    /// Ends the current drag-erase gesture.
    public func endEraseStroke() {
        lock.lock()
        _isInEraseStroke = false
        _hasPushedStrokeSnapshot = false
        lock.unlock()
    }

    /// Erases explored fog cells and drifted route points within `radiusMeters` of `center`,
    /// splitting affected route segments and recording an undo snapshot (up to 20 steps).
    @discardableResult
    public func eraseFog(around center: GeoCoordinate, radiusMeters: Double) -> FogEraseResult {
        let radius = max(10.0, radiusMeters)

        lock.lock()
        defer { lock.unlock() }

        let keysToRemove = _progress.exploredCells.keys.filter {
            $0.centerCoordinate.distance(to: center) <= radius
        }
        let routeIndicesToRemove = _progress.routeHistory.indices.filter {
            _progress.routeHistory[$0].coordinate.distance(to: center) <= radius
        }

        if keysToRemove.isEmpty && routeIndicesToRemove.isEmpty {
            return FogEraseResult(
                erasedCellCount: 0,
                erasedRoutePointCount: 0,
                remainingExploredAreaSquareMeters: _progress.exploredAreaSquareMeters,
                remainingDistanceMeters: _progress.totalDistanceMeters,
                canUndo: !_eraseUndoStack.isEmpty
            )
        }

        if !_isInEraseStroke || !_hasPushedStrokeSnapshot {
            _eraseUndoStack.append(_progress)
            if _eraseUndoStack.count > Self.maxEraseUndoCount {
                _eraseUndoStack.removeFirst(_eraseUndoStack.count - Self.maxEraseUndoCount)
            }
            if _isInEraseStroke {
                _hasPushedStrokeSnapshot = true
            }
        }

        for key in keysToRemove {
            _progress.exploredCells.removeValue(forKey: key)
            _activeFootprintTiles.remove(key)
        }
        _progress.exploredAreaSquareMeters = _progress.exploredCells.keys.reduce(0.0) { partial, key in
            partial + WebMercatorProjection.cellAreaSquareMeters(for: key)
        }

        if !routeIndicesToRemove.isEmpty {
            let oldRoute = _progress.routeHistory
            let removedSet = Set(routeIndicesToRemove)
            var removedDistance = 0.0
            var removedElevationGain = 0.0

            for idx in 1..<oldRoute.count {
                let curr = oldRoute[idx]
                let prev = oldRoute[idx - 1]
                guard !curr.startsNewSegment else { continue }
                if removedSet.contains(idx - 1) || removedSet.contains(idx) {
                    let segDist = prev.coordinate.distance(to: curr.coordinate)
                    if segDist <= configuration.maxTrackJumpMeters {
                        removedDistance += segDist
                        if let pAlt = prev.altitudeMeters, let cAlt = curr.altitudeMeters {
                            let gain = cAlt - pAlt
                            if gain > 0 && gain <= 300.0 {
                                removedElevationGain += gain
                            }
                        }
                    }
                }
            }

            var newRoute: [RoutePoint] = []
            newRoute.reserveCapacity(max(0, oldRoute.count - removedSet.count))
            for idx in oldRoute.indices where !removedSet.contains(idx) {
                let pt = oldRoute[idx]
                let needsBreak = newRoute.isEmpty || pt.startsNewSegment || removedSet.contains(idx - 1)
                newRoute.append(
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

            _progress.routeHistory = newRoute
            _progress.totalDistanceMeters = max(0.0, _progress.totalDistanceMeters - removedDistance)
            _progress.totalElevationGainMeters = max(0.0, _progress.totalElevationGainMeters - removedElevationGain)

            if removedSet.contains(oldRoute.count - 1) {
                _pendingTrackBreak = true
            }
        }

        _progress.lastUpdatedAt = Date()

        return FogEraseResult(
            erasedCellCount: keysToRemove.count,
            erasedRoutePointCount: routeIndicesToRemove.count,
            remainingExploredAreaSquareMeters: _progress.exploredAreaSquareMeters,
            remainingDistanceMeters: _progress.totalDistanceMeters,
            canUndo: !_eraseUndoStack.isEmpty
        )
    }

    /// Restores the exploration state prior to the most recent `eraseFog` operation.
    @discardableResult
    public func undoLastErase() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let snapshot = _eraseUndoStack.popLast() else {
            return false
        }
        _progress = snapshot
        _pendingTrackBreak = true
        _activeFootprintTiles.removeAll(keepingCapacity: true)
        return true
    }

    /// Ranks the most frequently revisited locations, prioritizing nearby historical landmarks.
    public func topRevisitedHotspots(limit: Int = 5) -> [RevisitHotspot] {
        guard limit > 0 else { return [] }
        lock.lock()
        let cells = Array(_progress.exploredCells.values)
        lock.unlock()

        guard !cells.isEmpty else { return [] }

        var results: [RevisitHotspot] = []
        var claimedCellKeys = Set<FogTileKey>()

        // 1. Aggregate visit depth around known historical landmarks first.
        for landmark in landmarks {
            let matchRadius = min(landmark.unlockRadiusMeters, configuration.maxLandmarkUnlockRadiusMeters)
            var matching: [ExploredCell] = []
            for cell in cells {
                if cell.key.centerCoordinate.distance(to: landmark.coordinate) <= matchRadius {
                    matching.append(cell)
                }
            }
            guard !matching.isEmpty else { continue }
            let peakVisit = matching.map(\.visitCount).max() ?? 1
            for cell in matching {
                claimedCellKeys.insert(cell.key)
            }
            results.append(
                RevisitHotspot(
                    id: "hotspot-landmark-\(landmark.id)",
                    title: landmark.name,
                    subtitle: "\(landmark.region) • \(landmark.era.shortTitle)",
                    landmarkID: landmark.id,
                    coordinate: landmark.coordinate,
                    totalVisitCount: peakVisit,
                    cellCount: matching.count,
                    depthLevel: VisitDepthLevel(visitCount: peakVisit)
                )
            )
        }

        // 2. Cluster remaining unclaimed cells by highest visit count (120m radius).
        let remaining = cells
            .filter { !claimedCellKeys.contains($0.key) }
            .sorted { $0.visitCount > $1.visitCount }

        for seed in remaining {
            guard !claimedCellKeys.contains(seed.key) else { continue }
            let seedCoord = seed.key.centerCoordinate
            var clusterCount = 0
            for candidate in remaining where !claimedCellKeys.contains(candidate.key) {
                if candidate.key.centerCoordinate.distance(to: seedCoord) <= 120.0 {
                    claimedCellKeys.insert(candidate.key)
                    clusterCount += 1
                }
            }
            results.append(
                RevisitHotspot(
                    id: "hotspot-cell-\(seed.key.x)-\(seed.key.y)",
                    title: "深度探索熱區",
                    subtitle: seedCoord.formattedDecimal,
                    landmarkID: nil,
                    coordinate: seedCoord,
                    totalVisitCount: seed.visitCount,
                    cellCount: max(1, clusterCount),
                    depthLevel: seed.depthLevel
                )
            )
            if results.count >= limit * 3 {
                break
            }
        }

        return Array(
            results
                .sorted { lhs, rhs in
                    if lhs.totalVisitCount != rhs.totalVisitCount {
                        return lhs.totalVisitCount > rhs.totalVisitCount
                    }
                    if (lhs.landmarkID != nil) != (rhs.landmarkID != nil) {
                        return lhs.landmarkID != nil
                    }
                    return lhs.cellCount > rhs.cellCount
                }
                .prefix(limit)
        )
    }

    /// Returns the number of distinct visits recorded for `key` (`0` if unexplored).
    public func visitCount(for key: FogTileKey) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return _progress.exploredCells[key]?.visitCount ?? 0
    }

    /// Returns the qualitative `VisitDepthLevel` for `key`, or `nil` if unexplored.
    public func visitDepth(for key: FogTileKey) -> VisitDepthLevel? {
        lock.lock()
        defer { lock.unlock() }
        return _progress.exploredCells[key]?.depthLevel
    }

    /// Returns all explored cells with their visit counts and timestamps.
    public func allExploredCells() -> [ExploredCell] {
        lock.lock()
        defer { lock.unlock() }
        return Array(_progress.exploredCells.values)
    }

    /// Returns the highest visit count across all explored cells.
    public func maxVisitCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return _progress.maxVisitCount
    }

    /// Toggles a landmark in the explorer's wishlist, returning the new membership state.
    @discardableResult
    public func toggleWishlist(landmarkID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let added: Bool
        if _progress.wishlistLandmarkIDs.contains(landmarkID) {
            _progress.wishlistLandmarkIDs.remove(landmarkID)
            added = false
        } else {
            _progress.wishlistLandmarkIDs.insert(landmarkID)
            added = true
        }
        _progress.lastUpdatedAt = Date()
        return added
    }

    /// Explicitly adds or removes a landmark from the wishlist.
    public func setWishlist(_ included: Bool, landmarkID: String) {
        lock.lock()
        if included {
            _progress.wishlistLandmarkIDs.insert(landmarkID)
        } else {
            _progress.wishlistLandmarkIDs.remove(landmarkID)
        }
        _progress.lastUpdatedAt = Date()
        lock.unlock()
    }

    /// Checks whether a landmark is currently saved in the wishlist.
    public func isWishlisted(_ landmarkID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return _progress.wishlistLandmarkIDs.contains(landmarkID)
    }

    /// Checks whether a specific Web Mercator grid key has already been cleared.
    public func isTileExplored(_ key: FogTileKey) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return _progress.exploredCells[key] != nil
    }

    /// Checks whether a landmark has already been unlocked.
    public func isLandmarkUnlocked(_ landmarkID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return _progress.unlockedLandmarks[landmarkID] != nil
    }

    /// Returns the nearest still-locked landmark from `coordinate`, if any remain.
    public func nearestLockedLandmark(from coordinate: GeoCoordinate) -> (landmark: HistoricalLandmark, distanceMeters: Double)? {
        lock.lock()
        let unlocked = _progress.unlockedLandmarks
        lock.unlock()

        let excludedIDs = Set(unlocked.keys)
        for radius in [25_000.0, 200_000.0] {
            if let hit = landmarkIndex.nearestLandmark(
                to: coordinate,
                maxSearchRadiusMeters: radius,
                excluding: excludedIDs
            ) {
                return hit
            }
        }

        var best: (HistoricalLandmark, Double)?
        for landmark in landmarks where unlocked[landmark.id] == nil {
            let distance = coordinate.distance(to: landmark.coordinate)
            if let currentBest = best {
                if distance < currentBest.1 {
                    best = (landmark, distance)
                }
            } else {
                best = (landmark, distance)
            }
        }
        return best
    }

    /// Returns up to `limit` nearest still-locked landmarks within `maxRadiusMeters`, sorted by ascending distance.
    public func nearestLockedLandmarks(
        from coordinate: GeoCoordinate,
        limit: Int = 3,
        maxRadiusMeters: Double = 25_000
    ) -> [NearestLandmarkMatch] {
        guard limit > 0 else { return [] }
        lock.lock()
        let unlocked = _progress.unlockedLandmarks
        lock.unlock()

        let candidates = landmarkIndex.candidates(near: coordinate, radiusMeters: maxRadiusMeters)
        var matches: [(HistoricalLandmark, Double)] = []
        matches.reserveCapacity(min(32, candidates.count))

        for landmark in candidates where unlocked[landmark.id] == nil {
            let distance = coordinate.distance(to: landmark.coordinate)
            if distance <= maxRadiusMeters {
                matches.append((landmark, distance))
            }
        }

        return matches
            .sorted { $0.1 < $1.1 }
            .prefix(limit)
            .map { landmark, distance in
                let bearing = coordinate.bearing(to: landmark.coordinate)
                return NearestLandmarkMatch(
                    landmark: landmark,
                    distanceMeters: distance,
                    bearingDegrees: bearing
                )
            }
    }

    /// Generates evenly spaced sample points from `start` to `end` so rapid movement leaves no fog gaps.
    public func interpolatedPoints(
        from start: GeoCoordinate,
        to end: GeoCoordinate,
        stepMeters: Double? = nil
    ) -> [GeoCoordinate] {
        let distance = start.distance(to: end)
        let step = max(1.0, stepMeters ?? configuration.interpolationStepMeters)
        guard distance > step else {
            return [start, end]
        }

        let segments = max(1, Int(ceil(distance / step)))
        var points: [GeoCoordinate] = []
        points.reserveCapacity(segments + 1)
        for index in 0...segments {
            let fraction = Double(index) / Double(segments)
            points.append(start.interpolated(to: end, fraction: fraction))
        }
        return points
    }

    /// Returns all `FogTileKey`s at `configuration.zoomLevel` within `radiusMeters` of `center`.
    /// Uses center-tile index offsets with longitudinal wrap-around so antimeridian (±180°) never expands to world width.
    public func tileKeysInCircle(center: GeoCoordinate, radiusMeters: Double? = nil) -> [FogTileKey] {
        let radius = max(1.0, radiusMeters ?? configuration.clearRadiusMeters)
        let zoom = configuration.zoomLevel
        let gridSize = 1 << zoom

        let centerKey = WebMercatorProjection.tileKey(for: center, zoom: zoom)
        let cellSide = max(1.0, WebMercatorProjection.cellSideMeters(atLatitude: center.latitude, zoom: zoom))
        let spanTiles = Int(ceil(radius / cellSide)) + 2

        let minY = max(0, centerKey.y - spanTiles)
        let maxY = min(gridSize - 1, centerKey.y + spanTiles)

        var keys: [FogTileKey] = []
        keys.reserveCapacity((spanTiles * 2 + 1) * (spanTiles * 2 + 1))

        for dx in (-spanTiles)...spanTiles {
            let tx = ((centerKey.x + dx) % gridSize + gridSize) % gridSize
            for ty in minY...maxY {
                let key = FogTileKey(zoom: zoom, x: tx, y: ty)
                if key == centerKey {
                    keys.append(key)
                } else {
                    let tileCenter = WebMercatorProjection.centerCoordinate(of: key)
                    if center.distance(to: tileCenter) <= radius {
                        keys.append(key)
                    }
                }
            }
        }
        return keys
    }

    /// Processes a new explorer coordinate, clearing fog along the interpolated path,
    /// deduplicating area, unlocking landmarks, and awarding medals/certificates.
    @discardableResult
    public func processLocation(
        _ coordinate: GeoCoordinate,
        timestamp: Date = Date(),
        accuracy: Double? = nil,
        altitudeMeters: Double? = nil,
        speedMetersPerSecond: Double? = nil
    ) -> FogRevealResult {
        lock.lock()
        defer { lock.unlock() }

        let isManualBreak = _pendingTrackBreak
        _pendingTrackBreak = false

        let previousPoint = _progress.routeHistory.last
        let samplePoints: [GeoCoordinate]
        var addedDistance: Double = 0
        var addedElevationGain: Double = 0
        let startsNewSegment: Bool
        var autoArchivedJourney: JourneyRecord?
        let isSandbox = (_formalProgressBeforeSandbox != nil)

        if !isManualBreak, let prevPoint = previousPoint {
            let segmentDistance = prevPoint.coordinate.distance(to: coordinate)
            let dt = timestamp.timeIntervalSince(prevPoint.timestamp)
            if segmentDistance <= configuration.maxTrackJumpMeters,
               dt >= 0.1,
               (segmentDistance / dt) > Self.maxPlausibleSpeedMetersPerSecond {
                // Reject implausible local GPS jump (> 70 m/s ≈ 252 km/h): no interpolation, no distance, no fog clearing.
                return FogRevealResult()
            }

            let isIdleGap = dt >= configuration.journeyAutoSplitIdleSeconds
            let isMidnightGap = dt >= configuration.journeyAutoSplitMidnightGapSeconds &&
                !Calendar.current.isDate(prevPoint.timestamp, inSameDayAs: timestamp)
            let isTeleportJump = segmentDistance > configuration.maxTrackJumpMeters
            let didAutoSplit = !isSandbox && (isIdleGap || isMidnightGap || isTeleportJump)

            if didAutoSplit {
                let startIdx = min(_journeyStartRouteIndex, _progress.routeHistory.count)
                let priorPoints = Array(_progress.routeHistory[startIdx...])
                if priorPoints.count >= 2 {
                    autoArchivedJourney = JourneyAnalyzer.buildJourneyRecord(
                        source: .liveGPS,
                        routePoints: priorPoints,
                        newlyClearedCellCount: _journeyNewlyClearedCount,
                        landmarks: landmarks,
                        interpolationStepMeters: configuration.interpolationStepMeters,
                        maxSegmentJumpMeters: configuration.maxTrackJumpMeters,
                        maxLandmarkUnlockRadiusMeters: configuration.maxLandmarkUnlockRadiusMeters
                    )
                }
                _journeyStartRouteIndex = _progress.routeHistory.count
                _journeyNewlyClearedCount = 0
            }

            if !didAutoSplit && !isIdleGap && !isMidnightGap &&
                segmentDistance > 0 && segmentDistance <= configuration.maxTrackJumpMeters {
                addedDistance = segmentDistance
                samplePoints = interpolatedPoints(from: prevPoint.coordinate, to: coordinate)
                startsNewSegment = false

                if let prevAlt = prevPoint.altitudeMeters, let currAlt = altitudeMeters {
                    let deltaAlt = currAlt - prevAlt
                    if deltaAlt > 0 && deltaAlt <= 300.0 {
                        addedElevationGain = deltaAlt
                    }
                }
            } else if !didAutoSplit && !isIdleGap && !isMidnightGap && segmentDistance == 0 {
                samplePoints = [coordinate]
                startsNewSegment = false
            } else {
                // First point after a long teleport, idle gap (>= 30 min), or midnight crossing (>= 10 min):
                // clear fog at destination without inventing straight-line travel distance.
                samplePoints = [coordinate]
                startsNewSegment = true
            }
        } else {
            samplePoints = [coordinate]
            startsNewSegment = true
        }

        // Any valid new exploration invalidates pre-exploration erase undo snapshots so undo cannot eat new progress.
        _eraseUndoStack.removeAll(keepingCapacity: true)
        _isInEraseStroke = false
        _hasPushedStrokeSnapshot = false

        _progress.routeHistory.append(
            RoutePoint(
                coordinate: coordinate,
                timestamp: timestamp,
                horizontalAccuracy: accuracy,
                startsNewSegment: startsNewSegment,
                altitudeMeters: altitudeMeters,
                speedMetersPerSecond: speedMetersPerSecond
            )
        )
        // Compact only older breadcrumbs strictly before the active journey start when history exceeds 5,000 points.
        if _progress.routeHistory.count > 5_000 {
            let compactionLimit = min(_journeyStartRouteIndex, _progress.routeHistory.count / 2)
            if compactionLimit >= 2 {
                var compacted: [RoutePoint] = []
                compacted.reserveCapacity(compactionLimit / 2 + (_progress.routeHistory.count - compactionLimit))
                for idx in 0..<compactionLimit where idx == 0 || idx.isMultiple(of: 2) || _progress.routeHistory[idx].startsNewSegment {
                    compacted.append(_progress.routeHistory[idx])
                }
                let removedCount = compactionLimit - compacted.count
                compacted.append(contentsOf: _progress.routeHistory[compactionLimit...])
                _progress.routeHistory = compacted
                _journeyStartRouteIndex = max(0, _journeyStartRouteIndex - removedCount)
            }
        }
        _progress.totalDistanceMeters += addedDistance
        _progress.totalElevationGainMeters += addedElevationGain
        _progress.currentSessionDistanceMeters += addedDistance

        var newlyCleared: [FogTileKey] = []
        var updatedCells: [ExploredCell] = []
        var addedArea: Double = 0
        var visitedExistingKeysThisStep = Set<FogTileKey>()

        for sample in samplePoints {
            let circleKeys = tileKeysInCircle(center: sample, radiusMeters: configuration.clearRadiusMeters)
            for key in circleKeys {
                if _progress.exploredCells[key] == nil {
                    let newCell = ExploredCell(
                        key: key,
                        firstExploredAt: timestamp,
                        visitCount: 1,
                        lastVisitedAt: timestamp
                    )
                    _progress.exploredCells[key] = newCell
                    let cellArea = WebMercatorProjection.cellAreaSquareMeters(for: key)
                    _progress.exploredAreaSquareMeters += cellArea
                    addedArea += cellArea
                    newlyCleared.append(key)
                    updatedCells.append(newCell)
                } else {
                    visitedExistingKeysThisStep.insert(key)
                }
            }
        }

        // Increment visitCount only when leaving & returning to a tile, or after revisitCooldownSeconds,
        // excluding tiles newly created during this step so first-visit tiles stay at visitCount == 1.
        let newlyClearedSet = Set(newlyCleared)
        for key in visitedExistingKeysThisStep where !newlyClearedSet.contains(key) {
            if var existing = _progress.exploredCells[key] {
                let leftAndReturned = !_activeFootprintTiles.contains(key)
                let cooldownElapsed = timestamp.timeIntervalSince(existing.lastVisitedAt) >= configuration.revisitCooldownSeconds
                if leftAndReturned || cooldownElapsed {
                    existing.visitCount += 1
                    existing.lastVisitedAt = timestamp
                    _progress.exploredCells[key] = existing
                    updatedCells.append(existing)
                }
            }
        }
        _activeFootprintTiles = Set(tileKeysInCircle(center: coordinate, radiusMeters: configuration.clearRadiusMeters))
        _journeyNewlyClearedCount += newlyCleared.count

        // Check landmark unlocks and progressive revisits across every interpolated sample point via spatial index.
        // Double guard: distance <= min(landmark.unlockRadiusMeters, maxLandmarkUnlockRadiusMeters)
        // AND the landmark's center fog tile must already be cleared in `_progress.exploredCells`.
        var unlockedNow: [HistoricalLandmark] = []
        var issuedCertificates: [Certificate] = []
        var hitLandmarkMap: [String: (landmark: HistoricalLandmark, hitPoint: GeoCoordinate)] = [:]
        var hitOrder: [String] = []
        let maxUnlockRadius = configuration.maxLandmarkUnlockRadiusMeters

        for sample in samplePoints {
            for landmark in landmarkIndex.landmarksContaining(sample, maxRadiusMeters: maxUnlockRadius)
            where hitLandmarkMap[landmark.id] == nil {
                let landmarkTileKey = WebMercatorProjection.tileKey(for: landmark.coordinate, zoom: configuration.zoomLevel)
                guard _progress.exploredCells[landmarkTileKey] != nil else { continue }
                hitLandmarkMap[landmark.id] = (landmark, sample)
                hitOrder.append(landmark.id)
            }
        }

        for landmarkID in hitOrder {
            guard let (landmark, hitPoint) = hitLandmarkMap[landmarkID] else { continue }
            if _progress.unlockedLandmarks[landmark.id] == nil {
                _progress.unlockedLandmarks[landmark.id] = UnlockedLandmarkRecord(
                    landmarkID: landmark.id,
                    unlockedAt: timestamp,
                    unlockedCoordinate: hitPoint
                )
                _progress.landmarkVisitCounts[landmark.id] = 1
                _progress.landmarkLastVisitedAt[landmark.id] = timestamp
                unlockedNow.append(landmark)

                let cert = AchievementEvaluator.issueLandmarkCertificate(
                    for: landmark,
                    into: &_progress,
                    at: landmark.coordinate,
                    timestamp: timestamp
                )
                issuedCertificates.append(cert)
            } else {
                let leftAndReturned = !_activeLandmarkIDs.contains(landmark.id)
                let lastVisited = _progress.landmarkLastVisitedAt[landmark.id] ?? .distantPast
                let landmarkCooldownElapsed = timestamp.timeIntervalSince(lastVisited) >= configuration.landmarkRevisitCooldownSeconds
                if leftAndReturned && landmarkCooldownElapsed {
                    _progress.landmarkVisitCounts[landmark.id] = max(1, _progress.landmarkVisitCount(for: landmark.id)) + 1
                    _progress.landmarkLastVisitedAt[landmark.id] = timestamp
                }
            }
        }
        _activeLandmarkIDs = Set(
            landmarkIndex
                .landmarksContaining(coordinate, maxRadiusMeters: maxUnlockRadius)
                .filter { _progress.exploredCells[WebMercatorProjection.tileKey(for: $0.coordinate, zoom: configuration.zoomLevel)] != nil }
                .map(\.id)
        )

        if _formalProgressBeforeSandbox == nil {
            if let resolved = CountryResolver.shared.resolve(coordinate) {
                let dayKey = PlaceVisitRecord.dayKey(for: timestamp, timeZone: .current)
                upsertPlaceLocked(
                    id: PlaceVisitRecord.countryID(isoCode: resolved.isoCode),
                    level: .country,
                    name: resolved.localizedName,
                    isoCode: resolved.isoCode,
                    parentID: nil,
                    coordinate: coordinate,
                    timestamp: timestamp,
                    dayKey: dayKey,
                    timeZone: .current
                )
            }
            let coarseTileKey = CoarsePlaceGrid.tileKey(for: coordinate)
            if !_progress.resolvedGeocodeTiles.contains(coarseTileKey) &&
                _progress.pendingGeocodeTiles[coarseTileKey] == nil {
                _progress.pendingGeocodeTiles[coarseTileKey] = CoarsePlaceGrid.centerCoordinate(for: coarseTileKey) ?? coordinate
            }
        }

        // Check Taiwan place-name origin seals along samplePoints
        var newlyDiscoveredOrigins: [PlaceNameOrigin] = []
        for origin in placeOrigins where _progress.discoveredPlaceOrigins[origin.id] == nil {
            if samplePoints.contains(where: { $0.distance(to: origin.coordinate) <= origin.radiusMeters }) {
                _progress.discoveredPlaceOrigins[origin.id] = timestamp
                newlyDiscoveredOrigins.append(origin)
            }
        }

        let medalEval = AchievementEvaluator.evaluateMedals(
            into: &_progress,
            landmarks: landmarks,
            medals: medals,
            triggerCoordinate: coordinate,
            timestamp: timestamp
        )
        issuedCertificates.append(contentsOf: medalEval.certificates)

        _progress.lastUpdatedAt = timestamp

        return FogRevealResult(
            newlyClearedCells: newlyCleared,
            updatedCells: updatedCells,
            addedDistanceMeters: addedDistance,
            addedAreaSquareMeters: addedArea,
            newlyUnlockedLandmarks: unlockedNow,
            newlyEarnedMedals: medalEval.medals,
            newlyIssuedCertificates: issuedCertificates,
            newlyDiscoveredPlaceOrigins: newlyDiscoveredOrigins,
            autoArchivedJourney: autoArchivedJourney
        )
    }

    /// Batch-processes a sequence of coordinates and aggregates all discoveries.
    @discardableResult
    public func processPath(
        _ coordinates: [GeoCoordinate],
        startTime: Date = Date(),
        stepInterval: TimeInterval = 1.0
    ) -> FogRevealResult {
        var allCleared: [FogTileKey] = []
        var updatedCellMap: [FogTileKey: ExploredCell] = [:]
        var totalDistance: Double = 0
        var totalArea: Double = 0
        var allLandmarks: [HistoricalLandmark] = []
        var allMedals: [Medal] = []
        var allCertificates: [Certificate] = []
        var allPlaceOrigins: [PlaceNameOrigin] = []

        for (index, coord) in coordinates.enumerated() {
            let timestamp = startTime.addingTimeInterval(TimeInterval(index) * stepInterval)
            let stepResult = processLocation(coord, timestamp: timestamp)
            allCleared.append(contentsOf: stepResult.newlyClearedCells)
            for cell in stepResult.updatedCells {
                updatedCellMap[cell.key] = cell
            }
            totalDistance += stepResult.addedDistanceMeters
            totalArea += stepResult.addedAreaSquareMeters
            allLandmarks.append(contentsOf: stepResult.newlyUnlockedLandmarks)
            allMedals.append(contentsOf: stepResult.newlyEarnedMedals)
            allCertificates.append(contentsOf: stepResult.newlyIssuedCertificates)
            allPlaceOrigins.append(contentsOf: stepResult.newlyDiscoveredPlaceOrigins)
        }

        return FogRevealResult(
            newlyClearedCells: allCleared,
            updatedCells: Array(updatedCellMap.values),
            addedDistanceMeters: totalDistance,
            addedAreaSquareMeters: totalArea,
            newlyUnlockedLandmarks: allLandmarks,
            newlyEarnedMedals: allMedals,
            newlyIssuedCertificates: allCertificates,
            newlyDiscoveredPlaceOrigins: allPlaceOrigins
        )
    }

    private func upsertPlaceLocked(
        id: String,
        level: PlaceLevel,
        name: String,
        isoCode: String,
        parentID: String?,
        coordinate: GeoCoordinate,
        timestamp: Date,
        dayKey: String,
        timeZone: TimeZone
    ) {
        if var existing = _progress.visitedPlaces[id] {
            existing.recordVisit(at: timestamp, coordinate: coordinate, timeZone: timeZone)
            _progress.visitedPlaces[id] = existing
        } else {
            _progress.visitedPlaces[id] = PlaceVisitRecord(
                id: id,
                level: level,
                countryCode: isoCode,
                name: name,
                parentID: parentID,
                firstVisitedAt: timestamp,
                lastVisitedAt: timestamp,
                visitDays: 1,
                visitDayKeys: [dayKey],
                sampleCoordinate: coordinate
            )
        }
    }

    private func canonicalCountryName(for isoCode: String) -> String {
        CountryResolver.localizedCountryName(for: isoCode)
    }
}
