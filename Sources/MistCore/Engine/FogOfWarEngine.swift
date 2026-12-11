import Foundation

/// Parameters controlling fog grid resolution, clearing radius, path interpolation, and revisit cooldown.
public struct FogConfiguration: Sendable, Codable, Hashable {
    public let zoomLevel: Int
    public let clearRadiusMeters: Double
    public let interpolationStepMeters: Double
    public let maxTrackJumpMeters: Double
    public let referenceAreaSquareMeters: Double
    public let revisitCooldownSeconds: TimeInterval

    public static let `default` = FogConfiguration(
        zoomLevel: WebMercatorProjection.defaultZoom,
        clearRadiusMeters: 45.0,
        interpolationStepMeters: 10.0,
        maxTrackJumpMeters: 5_000.0,
        referenceAreaSquareMeters: ExplorerProgress.defaultReferenceAreaSquareMeters,
        revisitCooldownSeconds: 60.0
    )

    public init(
        zoomLevel: Int = WebMercatorProjection.defaultZoom,
        clearRadiusMeters: Double = 45.0,
        interpolationStepMeters: Double = 10.0,
        maxTrackJumpMeters: Double = 5_000.0,
        referenceAreaSquareMeters: Double = ExplorerProgress.defaultReferenceAreaSquareMeters,
        revisitCooldownSeconds: TimeInterval = 60.0
    ) {
        self.zoomLevel = min(23, max(14, zoomLevel))
        self.clearRadiusMeters = max(5.0, clearRadiusMeters)
        self.interpolationStepMeters = max(2.0, interpolationStepMeters)
        self.maxTrackJumpMeters = max(100.0, maxTrackJumpMeters)
        self.referenceAreaSquareMeters = max(1.0, referenceAreaSquareMeters)
        self.revisitCooldownSeconds = max(0.0, revisitCooldownSeconds)
    }
}

/// Core thread-safe fog-of-war exploration engine.
///
/// Tracks explored Web Mercator grid cells, interpolates paths so fast movement never leaves gaps,
/// deduplicates explored ground area, tracks visit depth, unlocks landmarks within radius, and triggers medals/certificates.
public final class FogOfWarEngine: @unchecked Sendable {
    private let lock = NSLock()
    private var _progress: ExplorerProgress
    private var _pendingTrackBreak: Bool = false
    private var _activeFootprintTiles: Set<FogTileKey> = []
    private var _powerProfile: TrackingPowerProfile = .balanced
    public let landmarks: [HistoricalLandmark]
    public let medals: [Medal]
    public private(set) var configuration: FogConfiguration

    public init(
        progress: ExplorerProgress = ExplorerProgress(),
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all,
        medals: [Medal] = MedalCatalog.all,
        configuration: FogConfiguration = .default
    ) {
        var normalized = progress
        normalized.referenceAreaSquareMeters = configuration.referenceAreaSquareMeters
        self._progress = normalized
        self.landmarks = landmarks
        self.medals = medals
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
            revisitCooldownSeconds: configuration.revisitCooldownSeconds
        )
        lock.unlock()
    }

    /// Marks a track discontinuity so the next `processLocation` clears fog only at the new point
    /// without interpolating a straight line from the previous point or adding travel distance.
    public func markTrackBreak() {
        lock.lock()
        _pendingTrackBreak = true
        _activeFootprintTiles.removeAll(keepingCapacity: true)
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
        _pendingTrackBreak = false
        _activeFootprintTiles.removeAll(keepingCapacity: true)
        lock.unlock()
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
        accuracy: Double? = nil
    ) -> FogRevealResult {
        lock.lock()
        defer { lock.unlock() }

        let isManualBreak = _pendingTrackBreak
        _pendingTrackBreak = false

        let previousCoordinate = _progress.routeHistory.last?.coordinate
        let samplePoints: [GeoCoordinate]
        var addedDistance: Double = 0
        let startsNewSegment: Bool

        if !isManualBreak, let prev = previousCoordinate {
            let segmentDistance = prev.distance(to: coordinate)
            if segmentDistance > 0 && segmentDistance <= configuration.maxTrackJumpMeters {
                addedDistance = segmentDistance
                samplePoints = interpolatedPoints(from: prev, to: coordinate)
                startsNewSegment = false
            } else if segmentDistance == 0 {
                samplePoints = [coordinate]
                startsNewSegment = false
            } else {
                // First point after a long teleport (e.g. switching cities/routes):
                // clear fog at destination without inventing travel distance.
                samplePoints = [coordinate]
                startsNewSegment = true
            }
        } else {
            samplePoints = [coordinate]
            startsNewSegment = true
        }

        _progress.routeHistory.append(
            RoutePoint(
                coordinate: coordinate,
                timestamp: timestamp,
                horizontalAccuracy: accuracy,
                startsNewSegment: startsNewSegment
            )
        )
        // Compact older breadcrumbs if long sessions exceed 5,000 points, preserving start, segment breaks, and latest points.
        if _progress.routeHistory.count > 5_000 {
            let splitIndex = _progress.routeHistory.count / 2
            var compacted: [RoutePoint] = []
            compacted.reserveCapacity(splitIndex / 2 + (_progress.routeHistory.count - splitIndex))
            for idx in 0..<splitIndex where idx == 0 || idx.isMultiple(of: 2) || _progress.routeHistory[idx].startsNewSegment {
                compacted.append(_progress.routeHistory[idx])
            }
            compacted.append(contentsOf: _progress.routeHistory[splitIndex...])
            _progress.routeHistory = compacted
        }
        _progress.totalDistanceMeters += addedDistance
        _progress.currentSessionDistanceMeters += addedDistance

        var newlyCleared: [FogTileKey] = []
        var addedArea: Double = 0
        var visitedExistingKeysThisStep = Set<FogTileKey>()

        for sample in samplePoints {
            let circleKeys = tileKeysInCircle(center: sample, radiusMeters: configuration.clearRadiusMeters)
            for key in circleKeys {
                if _progress.exploredCells[key] == nil {
                    _progress.exploredCells[key] = ExploredCell(
                        key: key,
                        firstExploredAt: timestamp,
                        visitCount: 1,
                        lastVisitedAt: timestamp
                    )
                    let cellArea = WebMercatorProjection.cellAreaSquareMeters(for: key)
                    _progress.exploredAreaSquareMeters += cellArea
                    addedArea += cellArea
                    newlyCleared.append(key)
                } else {
                    visitedExistingKeysThisStep.insert(key)
                }
            }
        }

        // Increment visitCount only when leaving & returning to a tile, or after revisitCooldownSeconds.
        for key in visitedExistingKeysThisStep {
            if var existing = _progress.exploredCells[key] {
                let leftAndReturned = !_activeFootprintTiles.contains(key)
                let cooldownElapsed = timestamp.timeIntervalSince(existing.lastVisitedAt) >= configuration.revisitCooldownSeconds
                if leftAndReturned || cooldownElapsed {
                    existing.visitCount += 1
                    existing.lastVisitedAt = timestamp
                    _progress.exploredCells[key] = existing
                }
            }
        }
        _activeFootprintTiles = Set(tileKeysInCircle(center: coordinate, radiusMeters: configuration.clearRadiusMeters))

        // Check landmark unlocks across every interpolated sample point along the path.
        var unlockedNow: [HistoricalLandmark] = []
        var issuedCertificates: [Certificate] = []

        for landmark in landmarks where _progress.unlockedLandmarks[landmark.id] == nil {
            if let hitPoint = samplePoints.first(where: { $0.distance(to: landmark.coordinate) <= landmark.unlockRadiusMeters }) {
                _progress.unlockedLandmarks[landmark.id] = UnlockedLandmarkRecord(
                    landmarkID: landmark.id,
                    unlockedAt: timestamp,
                    unlockedCoordinate: hitPoint
                )
                unlockedNow.append(landmark)

                let cert = AchievementEvaluator.issueLandmarkCertificate(
                    for: landmark,
                    into: &_progress,
                    at: landmark.coordinate,
                    timestamp: timestamp
                )
                issuedCertificates.append(cert)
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
            addedDistanceMeters: addedDistance,
            addedAreaSquareMeters: addedArea,
            newlyUnlockedLandmarks: unlockedNow,
            newlyEarnedMedals: medalEval.medals,
            newlyIssuedCertificates: issuedCertificates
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
        var totalDistance: Double = 0
        var totalArea: Double = 0
        var allLandmarks: [HistoricalLandmark] = []
        var allMedals: [Medal] = []
        var allCertificates: [Certificate] = []

        for (index, coord) in coordinates.enumerated() {
            let timestamp = startTime.addingTimeInterval(TimeInterval(index) * stepInterval)
            let stepResult = processLocation(coord, timestamp: timestamp)
            allCleared.append(contentsOf: stepResult.newlyClearedCells)
            totalDistance += stepResult.addedDistanceMeters
            totalArea += stepResult.addedAreaSquareMeters
            allLandmarks.append(contentsOf: stepResult.newlyUnlockedLandmarks)
            allMedals.append(contentsOf: stepResult.newlyEarnedMedals)
            allCertificates.append(contentsOf: stepResult.newlyIssuedCertificates)
        }

        return FogRevealResult(
            newlyClearedCells: allCleared,
            addedDistanceMeters: totalDistance,
            addedAreaSquareMeters: totalArea,
            newlyUnlockedLandmarks: allLandmarks,
            newlyEarnedMedals: allMedals,
            newlyIssuedCertificates: allCertificates
        )
    }
}
