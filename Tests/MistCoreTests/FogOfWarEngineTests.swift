import Foundation
import Testing
@testable import MistCore

@Suite("FogOfWarEngine and Achievements")
struct FogOfWarEngineTests {
    @Test("Path interpolation leaves no fog gaps across rapid movement")
    func pathInterpolationNoGaps() {
        let engine = FogOfWarEngine()
        let start = GeoCoordinate(latitude: 25.04800, longitude: 121.51100)
        let end = start.moved(byMeters: 250, bearingDegrees: 90) // 250 m east in 60s
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        let first = engine.processLocation(start, timestamp: t0)
        let second = engine.processLocation(end, timestamp: t0.addingTimeInterval(60))

        #expect(first.newlyClearedCells.count > 0)
        #expect(second.newlyClearedCells.count > 0)
        #expect(abs(second.addedDistanceMeters - 250.0) < 1.0)

        // Verify midpoint tile along the segment was cleared even though only start and end were submitted.
        let midpoint = start.interpolated(to: end, fraction: 0.5)
        let midpointKey = WebMercatorProjection.tileKey(for: midpoint, zoom: engine.configuration.zoomLevel)
        #expect(engine.isTileExplored(midpointKey))
    }

    @Test("Retracing explored path never double-counts explored area")
    func duplicateWalkDoesNotDuplicateArea() {
        let engine = FogOfWarEngine()
        let p1 = GeoCoordinate(latitude: 25.04000, longitude: 121.51000)
        let p2 = p1.moved(byMeters: 120, bearingDegrees: 0)
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        _ = engine.processLocation(p1, timestamp: t0)
        _ = engine.processLocation(p2, timestamp: t0.addingTimeInterval(30))
        let areaAfterFirstPass = engine.progress.exploredAreaSquareMeters
        let cellsAfterFirstPass = engine.progress.exploredCellCount

        // Walk back and forth over exact same segment.
        let backResult = engine.processLocation(p1, timestamp: t0.addingTimeInterval(60))
        let forthResult = engine.processLocation(p2, timestamp: t0.addingTimeInterval(90))

        #expect(backResult.newlyClearedCells.isEmpty)
        #expect(backResult.addedAreaSquareMeters == 0)
        #expect(forthResult.newlyClearedCells.isEmpty)
        #expect(forthResult.addedAreaSquareMeters == 0)
        #expect(engine.progress.exploredAreaSquareMeters == areaAfterFirstPass)
        #expect(engine.progress.exploredCellCount == cellsAfterFirstPass)
        #expect(engine.progress.totalDistanceMeters > 300) // Distance still accumulates accurately
    }

    @Test("Entering landmark radius unlocks landmark and issues certificate once without duplication")
    func landmarkUnlockAndCertificateUniqueness() {
        let engine = FogOfWarEngine()
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!

        // Start 150m north (outside 70m radius)
        let outside = northGate.coordinate.moved(byMeters: 150, bearingDegrees: 0)
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)
        let outsideResult = engine.processLocation(outside, timestamp: t0)
        #expect(outsideResult.newlyUnlockedLandmarks.isEmpty)
        #expect(!engine.isLandmarkUnlocked(northGate.id))

        // Step inside 20m away from landmark
        let inside = northGate.coordinate.moved(byMeters: 20, bearingDegrees: 0)
        let unlockResult = engine.processLocation(inside, timestamp: t0.addingTimeInterval(60))
        #expect(unlockResult.newlyUnlockedLandmarks.map(\.id) == [northGate.id])
        #expect(engine.isLandmarkUnlocked(northGate.id))

        let landmarkCerts = engine.progress.certificates.filter { $0.landmarkID == northGate.id }
        #expect(landmarkCerts.count == 1)
        #expect(landmarkCerts[0].certificateNumber.hasPrefix("MOE-"))

        // Leave and re-enter radius -> must NOT re-unlock or issue duplicate certificate
        _ = engine.processLocation(outside, timestamp: t0.addingTimeInterval(120))
        let reenterResult = engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(180))
        #expect(reenterResult.newlyUnlockedLandmarks.isEmpty)
        #expect(engine.progress.certificates.filter { $0.landmarkID == northGate.id }.count == 1)
    }

    @Test("Era and region medals unlock when all required landmarks are discovered")
    func eraAndRegionMedalTriggers() {
        let engine = FogOfWarEngine()
        let mingQingLandmarks = LandmarkCatalog.landmarks(in: .mingQing)
        #expect(mingQingLandmarks.count >= 4)

        for landmark in mingQingLandmarks {
            engine.markTrackBreak()
            engine.processLocation(landmark.coordinate)
        }

        #expect(engine.progress.earnedMedals["medal-ming-qing-master"] != nil)
        #expect(engine.progress.earnedMedals["medal-first-landmark"] != nil)
        #expect(engine.progress.earnedMedals["medal-three-landmarks"] != nil)

        // Unlock remaining Taipei landmarks to trigger Taipei Guardian medal
        let taipeiRemaining = LandmarkCatalog.all.filter {
            $0.region.hasPrefix("臺北市") && !engine.isLandmarkUnlocked($0.id)
        }
        for landmark in taipeiRemaining {
            engine.markTrackBreak()
            engine.processLocation(landmark.coordinate)
        }
        #expect(engine.progress.earnedMedals["medal-taipei-guardian"] != nil)
    }

    @Test("Tile circle search wraps cleanly across the 180-degree antimeridian")
    func antimeridianWrapSafety() {
        let engine = FogOfWarEngine()
        let nearDateLine = GeoCoordinate(latitude: 0.0, longitude: 179.9999)
        let keys = engine.tileKeysInCircle(center: nearDateLine, radiusMeters: 45.0)
        #expect(!keys.isEmpty)
        #expect(keys.count < 100)

        let gridSize = 1 << engine.configuration.zoomLevel
        let hasEastEdge = keys.contains { $0.x == gridSize - 1 }
        let hasWestEdge = keys.contains { $0.x == 0 }
        #expect(hasEastEdge && hasWestEdge)
    }

    @Test("markTrackBreak prevents interpolation, distance inflation, and intermediate landmark unlocks on teleport")
    func markTrackBreakPreventsTeleportArtifacts() {
        let engine = FogOfWarEngine()
        let cksMemorial = LandmarkCatalog.landmark(id: "chiang-kai-shek-memorial")!
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let presidentialOffice = LandmarkCatalog.landmark(id: "presidential-office")!

        let t0 = Date(timeIntervalSince1970: 1_770_000_000)
        // Start at CKS Memorial (~1.8km from North Gate, with Presidential Office near the line between them)
        let r1 = engine.processLocation(cksMemorial.coordinate, timestamp: t0)
        #expect(r1.newlyUnlockedLandmarks.map(\.id) == [cksMemorial.id])
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)

        let distanceBeforeBreak = engine.progress.totalDistanceMeters
        engine.markTrackBreak()

        let r2 = engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(30))
        #expect(r2.addedDistanceMeters == 0)
        #expect(engine.progress.totalDistanceMeters == distanceBeforeBreak)
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)
        #expect(engine.isLandmarkUnlocked(northGate.id))
        #expect(!engine.isLandmarkUnlocked(presidentialOffice.id))

        // Midpoint along the 1.8km straight line should still be covered by fog!
        let midpoint = cksMemorial.coordinate.interpolated(to: northGate.coordinate, fraction: 0.5)
        let midpointKey = WebMercatorProjection.tileKey(for: midpoint, zoom: engine.configuration.zoomLevel)
        #expect(!engine.isTileExplored(midpointKey))

        // Subsequent normal step continues continuously with startsNewSegment == false
        let nextStep = northGate.coordinate.moved(byMeters: 25, bearingDegrees: 0)
        let r3 = engine.processLocation(nextStep, timestamp: t0.addingTimeInterval(45))
        #expect(r3.addedDistanceMeters > 20)
        #expect(engine.progress.routeHistory.last?.startsNewSegment == false)
    }

    @Test("Tight 35m unlock cap and explored-cell guard prevent unlocking landmarks across the street under fog")
    func tightLandmarkUnlockRadiusRequiresClearedFog() {
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")! // raw unlockRadiusMeters = 70
        let engine = FogOfWarEngine(landmarks: [northGate])
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        // 1. 70m away (across the street, outside 35m cap and 45m fog clear radius) -> MUST NOT unlock
        let acrossStreet = northGate.coordinate.moved(byMeters: 70, bearingDegrees: 90)
        let farResult = engine.processLocation(acrossStreet, timestamp: t0)
        #expect(farResult.newlyUnlockedLandmarks.isEmpty)
        #expect(!engine.isLandmarkUnlocked(northGate.id))

        // 2. 30m away (inside 35m cap and 45m fog clear radius) -> fog covers landmark tile and unlocks
        let nearby = northGate.coordinate.moved(byMeters: 30, bearingDegrees: 90)
        let nearResult = engine.processLocation(nearby, timestamp: t0.addingTimeInterval(30))
        #expect(nearResult.newlyUnlockedLandmarks.contains(where: { $0.id == northGate.id }))
        #expect(engine.isLandmarkUnlocked(northGate.id))

        // 3. Even if distance <= 35m, if clearRadiusMeters is smaller (20m) so fog cell at landmark is NOT cleared,
        // the double-guard prevents unlocking until fog actually reaches the landmark tile.
        let tightFogEngine = FogOfWarEngine(
            landmarks: [northGate],
            configuration: FogConfiguration(clearRadiusMeters: 20.0, maxLandmarkUnlockRadiusMeters: 35.0)
        )
        let at30mWith20mFog = northGate.coordinate.moved(byMeters: 30, bearingDegrees: 180)
        let blockedByFog = tightFogEngine.processLocation(at30mWith20mFog, timestamp: t0)
        #expect(blockedByFog.newlyUnlockedLandmarks.isEmpty)
        #expect(!tightFogEngine.isLandmarkUnlocked(northGate.id))

        // 4. JourneyAnalyzer also enforces the 35m threshold
        let farJourney = JourneyAnalyzer.buildJourneyRecord(
            source: .liveGPS,
            routePoints: [RoutePoint(coordinate: acrossStreet, timestamp: t0)],
            newlyClearedCellCount: 5,
            landmarks: [northGate]
        )
        #expect(!farJourney.visitedLandmarkIDs.contains(northGate.id))
        let nearJourney = JourneyAnalyzer.buildJourneyRecord(
            source: .liveGPS,
            routePoints: [RoutePoint(coordinate: nearby, timestamp: t0)],
            newlyClearedCellCount: 5,
            landmarks: [northGate]
        )
        #expect(nearJourney.visitedLandmarkIDs.contains(northGate.id))
    }
}
