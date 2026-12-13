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

    @Test("Smart auto-split archives JourneyRecord on 30-min idle, midnight crossing (>=10m), and >5km teleport")
    func smartAutoSplitJourneys() throws {
        let engine = FogOfWarEngine()
        var localCal = Calendar.current
        localCal.timeZone = .current

        // Build 23:45 on a fixed local calendar day
        let day1Start = localCal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 23, minute: 45, second: 0))!
        let p0 = GeoCoordinate(latitude: 25.0475, longitude: 121.5110)
        let p1 = p0.moved(byMeters: 80, bearingDegrees: 90)
        let p2 = p1.moved(byMeters: 80, bearingDegrees: 90)

        let r0 = engine.processLocation(p0, timestamp: day1Start)
        let r1 = engine.processLocation(p1, timestamp: day1Start.addingTimeInterval(60))
        let r2 = engine.processLocation(p2, timestamp: day1Start.addingTimeInterval(120)) // 23:47
        #expect(r0.autoArchivedJourney == nil)
        #expect(r1.autoArchivedJourney == nil)
        #expect(r2.autoArchivedJourney == nil)

        // 1) 35-min idle gap on another day or same day: let's first test short 5-min midnight crossing (23:57 -> 00:02 = 5 min < 10 min) -> should NOT split
        let preMidnight = p2.moved(byMeters: 50, bearingDegrees: 90)
        let almostMidnight = localCal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 23, minute: 57, second: 0))!
        let rPre = engine.processLocation(preMidnight, timestamp: almostMidnight)
        #expect(rPre.autoArchivedJourney == nil)

        let justAfterMidnight = localCal.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 0, minute: 2, second: 0))!
        let postMidnightShort = preMidnight.moved(byMeters: 50, bearingDegrees: 90)
        let rShortCross = engine.processLocation(postMidnightShort, timestamp: justAfterMidnight)
        #expect(rShortCross.autoArchivedJourney == nil)

        // 2) Midnight crossing with >= 10-min gap (day 2 23:49, 23:50 -> day 3 00:05 = 15 min >= 10 min) -> MUST split
        let day2Night1 = localCal.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 23, minute: 49, second: 0))!
        let day2Night2 = localCal.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 23, minute: 50, second: 0))!
        let pNight1 = postMidnightShort.moved(byMeters: 40, bearingDegrees: 90)
        let pNight2 = pNight1.moved(byMeters: 40, bearingDegrees: 90)
        _ = engine.processLocation(pNight1, timestamp: day2Night1)
        _ = engine.processLocation(pNight2, timestamp: day2Night2)

        let day3Morning = localCal.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 0, minute: 5, second: 0))!
        let pDay3 = pNight2.moved(byMeters: 50, bearingDegrees: 90)
        let rMidnightSplit = engine.processLocation(pDay3, timestamp: day3Morning)
        #expect(rMidnightSplit.autoArchivedJourney != nil)
        #expect(rMidnightSplit.addedDistanceMeters == 0)
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)

        // 3) 30-min idle gap same day -> MUST split
        let pWalk1 = pDay3.moved(byMeters: 60, bearingDegrees: 90)
        let rWalk1 = engine.processLocation(pWalk1, timestamp: day3Morning.addingTimeInterval(60))
        #expect(rWalk1.autoArchivedJourney == nil)

        let pAfterIdle = pWalk1.moved(byMeters: 60, bearingDegrees: 90)
        let rIdleSplit = engine.processLocation(pAfterIdle, timestamp: day3Morning.addingTimeInterval(60 + 31 * 60))
        #expect(rIdleSplit.autoArchivedJourney != nil)
        #expect(rIdleSplit.addedDistanceMeters == 0)
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)

        // 4) > 5 km teleport -> MUST split and clear fog at destination without inventing distance
        let pWalk2 = pAfterIdle.moved(byMeters: 60, bearingDegrees: 90)
        let rWalk2 = engine.processLocation(pWalk2, timestamp: day3Morning.addingTimeInterval(60 + 32 * 60))
        #expect(rWalk2.autoArchivedJourney == nil)

        let farPoint = pWalk2.moved(byMeters: 6_500, bearingDegrees: 180)
        let rTeleportSplit = engine.processLocation(farPoint, timestamp: day3Morning.addingTimeInterval(60 + 33 * 60))
        #expect(rTeleportSplit.autoArchivedJourney != nil)
        #expect(rTeleportSplit.addedDistanceMeters == 0)
        #expect(!rTeleportSplit.newlyClearedCells.isEmpty)
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)
    }

    @Test("Landmark revisit strictly requires leaving radius AND waiting >= 4 hours")
    func strictLandmarkRevisitCooldown() {
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let engine = FogOfWarEngine(landmarks: [northGate])
        let outside = northGate.coordinate.moved(byMeters: 150, bearingDegrees: 0)
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        // 1st arrival -> unlock, visitCount == 1
        engine.processLocation(northGate.coordinate, timestamp: t0)
        #expect(engine.visitCount(forLandmark: northGate.id) == 1)

        // Stationary for 10 min -> MUST NOT increment
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(10 * 60))
        #expect(engine.visitCount(forLandmark: northGate.id) == 1)

        // Leave & return within 10 min (< 4h cooldown from t0) -> MUST NOT increment
        engine.processLocation(outside, timestamp: t0.addingTimeInterval(15 * 60))
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(20 * 60))
        #expect(engine.visitCount(forLandmark: northGate.id) == 1)

        // Stationary inside radius for 5 hours without leaving -> MUST NOT increment
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(5 * 3600))
        #expect(engine.visitCount(forLandmark: northGate.id) == 1)

        // Leave & return after >= 4 hours -> MUST increment to 2
        let tAfterCooldown = t0.addingTimeInterval(5 * 3600)
        engine.processLocation(outside, timestamp: tAfterCooldown.addingTimeInterval(5 * 60))
        engine.processLocation(northGate.coordinate, timestamp: tAfterCooldown.addingTimeInterval(10 * 60))
        #expect(engine.visitCount(forLandmark: northGate.id) == 2)
    }
}
