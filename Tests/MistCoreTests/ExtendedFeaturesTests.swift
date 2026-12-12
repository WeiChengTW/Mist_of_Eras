import Foundation
import Testing
@testable import MistCore

@Suite("Visit Depth, IO, Backup, Wishlist, and Regional Stats")
struct ExtendedFeaturesTests {

    @Test("Visit depth stays 1 when stationary, increments on leave+return or after cooldown, and unlocks revisit medals")
    func visitDepthAndRevisitCooldown() {
        let engine = FogOfWarEngine()
        let baseTime = Date(timeIntervalSince1970: 1_765_000_000)
        let p1 = GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        let p2 = p1.moved(byMeters: 160, bearingDegrees: 90)
        let p1Key = WebMercatorProjection.tileKey(for: p1, zoom: engine.configuration.zoomLevel)

        _ = engine.processLocation(p1, timestamp: baseTime)
        #expect(engine.visitCount(for: p1Key) == 1)
        #expect(engine.visitDepth(for: p1Key) == .firstVisit)

        // Standing still with 1s intervals must NOT inflate visitCount
        for sec in 1...10 {
            _ = engine.processLocation(p1, timestamp: baseTime.addingTimeInterval(TimeInterval(sec)))
        }
        #expect(engine.visitCount(for: p1Key) == 1)

        // After 60s cooldown elapsed, visitCount increments
        _ = engine.processLocation(p1, timestamp: baseTime.addingTimeInterval(65))
        #expect(engine.visitCount(for: p1Key) == 2)
        #expect(engine.visitDepth(for: p1Key) == .familiar)

        // Walk back and forth 6 more times between p1 and p2 (leaving p1's footprint each trip) -> reaches 8+ (legendaryRegular)
        var t = baseTime.addingTimeInterval(70)
        for _ in 0..<6 {
            _ = engine.processLocation(p2, timestamp: t)
            t = t.addingTimeInterval(20)
            _ = engine.processLocation(p1, timestamp: t)
            t = t.addingTimeInterval(20)
        }

        #expect(engine.visitCount(for: p1Key) >= 8)
        #expect(engine.visitDepth(for: p1Key) == .legendaryRegular)
        #expect(engine.progress.earnedMedals["medal-familiar-paths"] != nil)
        #expect(engine.progress.earnedMedals["medal-revisit-master"] != nil)
    }

    @Test("Sample Taipei GPX import clears fog, splits segments without fake lines, unlocks landmarks, and exports round-trip")
    func gpxImportAndExportRoundTrip() throws {
        let engine = FogOfWarEngine()
        let report = try GPXCodec.importGPX(GPXCodec.sampleTaipeiTourGPX, into: engine)

        #expect(report.importedPointCount == 9)
        #expect(report.segmentCount == 2)
        #expect(report.newlyClearedCellCount > 50)
        #expect(report.addedAreaSquareMeters > 10_000)

        let expectedIDs: Set<String> = [
            "taipei-north-gate",
            "futai-street-mansion",
            "dadaocheng-dihua",
            "presidential-office",
            "taipei-little-south-gate"
        ]
        let unlockedIDs = Set(report.newlyUnlockedLandmarks.map(\.id))
        #expect(expectedIDs.isSubset(of: unlockedIDs))
        #expect(!report.newlyEarnedMedals.isEmpty)
        #expect(report.newlyIssuedCertificates.count >= 5)

        // Verify the 2 segments did NOT connect Dadaocheng -> Presidential Office with a fake line
        let segmentBreakPoints = engine.progress.routeHistory.filter(\.startsNewSegment)
        #expect(segmentBreakPoints.count == 2)

        // Export to GPX and re-parse in a fresh engine
        let exportedGPX = GPXCodec.exportGPX(from: engine.progress)
        let parsedDoc = try GPXCodec.parse(exportedGPX)
        #expect(parsedDoc.segments.count == 2)
        #expect(parsedDoc.totalPointCount == 9)

        // Post-import live point 1.5km away must NOT interpolate or add fake distance from GPX end
        let distantLivePoint = LandmarkCatalog.landmark(id: "chiang-kai-shek-memorial")!.coordinate
        let lastGPXCoord = engine.progress.routeHistory.last!.coordinate
        #expect(lastGPXCoord.distance(to: distantLivePoint) > 1_200)

        let postImportResult = engine.processLocation(distantLivePoint)
        #expect(postImportResult.addedDistanceMeters == 0)
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)
        let midpoint = lastGPXCoord.interpolated(to: distantLivePoint, fraction: 0.5)
        let midpointKey = WebMercatorProjection.tileKey(for: midpoint, zoom: engine.configuration.zoomLevel)
        #expect(!engine.isTileExplored(midpointKey))
    }

    @Test("GPX parser tolerates case-insensitive tags, rtept, wpt, and missing timestamps")
    func gpxTolerantParsing() throws {
        let gpx = """
        <?xml version="1.0" encoding="UTF-8"?>
        <GPX version="1.1">
          <RTE>
            <RTEPT LAT="25.04765" LON="121.51115" />
            <RTEPT LAT="25.04680" LON="121.51035" />
          </RTE>
          <WPT lat="22.99748" lon="120.20255"><time>2026-10-10T03:00:00+08:00</time></WPT>
        </GPX>
        """
        let engine = FogOfWarEngine()
        let report = try GPXCodec.importGPX(gpx, into: engine)
        #expect(report.importedPointCount == 3)
        #expect(report.segmentCount == 2)
        #expect(engine.isLandmarkUnlocked("taipei-north-gate"))
        #expect(engine.isLandmarkUnlocked("futai-street-mansion"))
        #expect(engine.isLandmarkUnlocked("chihkan-tower"))
    }

    @Test("CSV track importer parses flexible headers and separates segments")
    func csvTrackImporter() throws {
        let csv = """
        latitude,lng,timestamp,segment
        25.04765,121.51115,2026-10-10T01:00:00Z,walk_a
        25.04680,121.51035,2026-10-10T01:02:00Z,walk_a
        bad_lat,121.50000,2026-10-10T01:03:00Z,walk_a
        23.00155,120.16065,2026-10-10T04:00:00Z,walk_b
        """
        let engine = FogOfWarEngine()
        let report = try CSVTrackImporter.importCSV(csv, into: engine)
        #expect(report.importedPointCount == 3)
        #expect(report.segmentCount == 2)
        #expect(report.warnings.count == 1)
        #expect(engine.isLandmarkUnlocked("taipei-north-gate"))
        #expect(engine.isLandmarkUnlocked("anping-fort"))
    }

    @Test("BackupManager verifies checksum and supports overwrite and safe merge restore")
    func backupManagerRestoreModes() throws {
        let fixedDate = Date(timeIntervalSince1970: 1_765_400_000)

        let engineA = FogOfWarEngine()
        engineA.setExplorerName("甲探索者")
        engineA.setWishlist(true, landmarkID: "kyoto-kiyomizu")
        engineA.processLocation(LandmarkCatalog.landmark(id: "taipei-north-gate")!.coordinate, timestamp: fixedDate)

        let backupData = try BackupManager.exportData(from: engineA.progress, exportedAt: fixedDate)
        let decoded = try BackupManager.decodeArchive(from: backupData)
        #expect(decoded.schemaVersion == BackupArchive.currentSchemaVersion)
        #expect(decoded.summary.unlockedLandmarkCount == 1)

        // Tamper checksum -> must fail
        var jsonString = String(data: backupData, encoding: .utf8)!
        jsonString = jsonString.replacingOccurrences(of: decoded.summary.checksum, with: "0000000000000000")
        let tamperedData = Data(jsonString.utf8)
        #expect(throws: BackupError.checksumMismatch) {
            _ = try BackupManager.decodeArchive(from: tamperedData)
        }

        // Engine B has different landmark + wishlist
        let engineB = FogOfWarEngine()
        engineB.setExplorerName("乙探索者")
        engineB.setWishlist(true, landmarkID: "roman-colosseum")
        engineB.processLocation(LandmarkCatalog.landmark(id: "chihkan-tower")!.coordinate, timestamp: fixedDate.addingTimeInterval(10))

        // Safe merge retains BOTH sets of cells, landmarks, certificates, and wishlist items
        let mergeResult = try BackupManager.restore(from: backupData, into: engineB, mode: .mergeSafely)
        #expect(mergeResult.resultingLandmarkCount == 2)
        #expect(engineB.isLandmarkUnlocked("taipei-north-gate"))
        #expect(engineB.isLandmarkUnlocked("chihkan-tower"))
        #expect(engineB.isWishlisted("kyoto-kiyomizu"))
        #expect(engineB.isWishlisted("roman-colosseum"))

        // Overwrite replaces Engine B with Backup A
        let overwriteResult = try BackupManager.restore(from: backupData, into: engineB, mode: .overwrite)
        #expect(overwriteResult.resultingLandmarkCount == 1)
        #expect(engineB.isLandmarkUnlocked("taipei-north-gate"))
        #expect(!engineB.isLandmarkUnlocked("chihkan-tower"))
        #expect(!engineB.isWishlisted("roman-colosseum"))
        #expect(engineB.isWishlisted("kyoto-kiyomizu"))
    }

    @Test("Wishlist toggle, power profiles, region exploration summary, and medal sorting")
    func wishlistPowerRegionAndMedalSorting() {
        let engine = FogOfWarEngine()
        #expect(engine.toggleWishlist(landmarkID: "machu-picchu") == true)
        #expect(engine.isWishlisted("machu-picchu") == true)
        #expect(engine.toggleWishlist(landmarkID: "machu-picchu") == false)
        #expect(engine.isWishlisted("machu-picchu") == false)

        engine.setPowerProfile(.batterySaver)
        #expect(engine.powerProfile == .batterySaver)
        #expect(engine.configuration.interpolationStepMeters == TrackingPowerProfile.batterySaver.interpolationStepMeters)

        // Explore North Gate (Taiwan / Asia) and Colosseum (Italy / Europe)
        engine.processLocation(LandmarkCatalog.landmark(id: "taipei-north-gate")!.coordinate)
        engine.markTrackBreak()
        engine.processLocation(LandmarkCatalog.landmark(id: "roman-colosseum")!.coordinate)

        let report = RegionExplorationSummary.summarize(progress: engine.progress)
        #expect(report.global.unlockedLandmarkCount == 2)
        #expect(report.global.exploredCellCount > 0)

        let taiwan = report.countries.first { $0.name == "臺灣" }
        let italy = report.countries.first { $0.name == "義大利" }
        #expect(taiwan != nil && taiwan!.unlockedLandmarkCount == 1 && taiwan!.exploredCellCount > 0)
        #expect(italy != nil && italy!.unlockedLandmarkCount == 1 && italy!.exploredCellCount > 0)

        let asia = report.continents.first { $0.name == "亞洲" }
        let europe = report.continents.first { $0.name == "歐洲" }
        #expect(asia != nil && asia!.unlockedLandmarkCount == 1)
        #expect(europe != nil && europe!.unlockedLandmarkCount == 1)

        // Medal sorting & upcoming medals
        let byCompletion = AchievementEvaluator.sortedMedalItems(by: .completionDescending, progress: engine.progress)
        #expect(byCompletion.count == MedalCatalog.all.count)
        for idx in 0..<(byCompletion.count - 1) {
            #expect(byCompletion[idx].progressFraction >= byCompletion[idx + 1].progressFraction - 1e-6)
        }

        let upcoming = AchievementEvaluator.topUpcomingMedals(progress: engine.progress, limit: 2)
        #expect(upcoming.count == 2)
        #expect(upcoming.allSatisfy { !$0.isUnlocked })
    }
}
