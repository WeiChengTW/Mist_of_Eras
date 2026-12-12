import Foundation
import Testing
@testable import MistCore

@Suite("M6 Historical Era Layers, Place Origins, Figures, Daily Events, World Timeline & Heritage Day")
struct M6HeritageFeaturesTests {

    @Test("C3: Featured heritage landmarks include multi-period eraLayers while remaining backward-compatible")
    func testEraLayersAndBackwardCompatibility() throws {
        let featuredWithLayers = [
            "chihkan-tower",
            "taipei-north-gate",
            "fort-san-domingo",
            "anping-fort",
            "presidential-office",
            "bopiliao-historic-block"
        ]
        for id in featuredWithLayers {
            let landmark = LandmarkCatalog.landmark(id: id)
            #expect(landmark != nil)
            #expect((landmark?.eraLayers?.count ?? 0) >= 3)
        }

        // Legacy JSON without eraLayers still decodes with eraLayers == nil
        let legacyJSON = """
        {
          "id": "legacy-site",
          "name": "舊版古蹟",
          "subtitle": "測試",
          "era": "mingQing",
          "coordinate": { "latitude": 25.04, "longitude": 121.51 },
          "unlockRadiusMeters": 80,
          "region": "臺北市",
          "yearBuilt": "1884年",
          "summary": "摘要",
          "certificateTitle": "認證",
          "badgeIconName": "building.columns"
        }
        """
        let decoded = try JSONDecoder().decode(HistoricalLandmark.self, from: Data(legacyJSON.utf8))
        #expect(decoded.eraLayers == nil)
        #expect(decoded.contributors.isEmpty)

        // 後台署名：解碼後可再編碼回來
        let credited = try JSONDecoder().decode(
            HistoricalLandmark.self,
            from: Data(legacyJSON.replacingOccurrences(of: "\"summary\"", with: "\"contributors\": [\"小明\", \"Amy\"], \"summary\"").utf8)
        )
        #expect(credited.contributors == ["小明", "Amy"])
        let roundTrip = try JSONDecoder().decode(HistoricalLandmark.self, from: JSONEncoder().encode(credited))
        #expect(roundTrip.contributors == ["小明", "Amy"])
    }

    @Test("C4: PlaceNameOriginCatalog discovers place-name origins once and merges across backups")
    func testPlaceNameOriginDiscoveryAndBackupMerge() throws {
        #expect(PlaceNameOriginCatalog.all.count >= 12)
        let bangka = PlaceNameOriginCatalog.origin(id: "origin-bangka")!
        let dadaocheng = PlaceNameOriginCatalog.origin(id: "origin-dadaocheng")!

        let engine = FogOfWarEngine()
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        let first = engine.processLocation(bangka.coordinate, timestamp: t0)
        #expect(first.newlyDiscoveredPlaceOrigins.contains(where: { $0.id == bangka.id }))
        #expect(engine.progress.discoveredPlaceOrigins[bangka.id] != nil)

        // Revisiting same area must not emit duplicate discovery
        let repeatWalk = engine.processLocation(bangka.coordinate.moved(byMeters: 20, bearingDegrees: 90), timestamp: t0.addingTimeInterval(30))
        #expect(!repeatWalk.newlyDiscoveredPlaceOrigins.contains(where: { $0.id == bangka.id }))

        // Backup merge keeps union of discoveredPlaceOrigins
        let otherEngine = FogOfWarEngine()
        _ = otherEngine.processLocation(dadaocheng.coordinate, timestamp: t0.addingTimeInterval(120))
        let backupData = try BackupManager.exportData(from: otherEngine.progress, exportedAt: t0.addingTimeInterval(130))
        _ = try BackupManager.restore(from: backupData, into: engine, mode: .mergeSafely)

        #expect(engine.progress.discoveredPlaceOrigins[bangka.id] != nil)
        #expect(engine.progress.discoveredPlaceOrigins[dadaocheng.id] != nil)
    }

    @Test("C6: HistoricalFigureCatalog links only valid catalog landmark IDs and tracks figure progress")
    func testHistoricalFiguresAndProgress() {
        let allIDs = Set(LandmarkCatalog.all.map(\.id))
        let figures = HistoricalFigureCatalog.all
        #expect(figures.count >= 4)

        for figure in figures {
            #expect(!figure.relatedLandmarkIDs.isEmpty)
            for id in figure.relatedLandmarkIDs {
                #expect(allIDs.contains(id))
            }
        }

        let engine = FogOfWarEngine()
        let zheng = figures.first(where: { $0.id == "figure-zheng-chenggong" })!
        #expect(zheng.progress(in: engine.progress).unlockedCount == 0)

        // Unlock first two landmarks associated with Zheng Chenggong
        for id in zheng.relatedLandmarkIDs.prefix(2) {
            let landmark = LandmarkCatalog.landmark(id: id)!
            engine.markTrackBreak()
            engine.processLocation(landmark.coordinate)
        }
        let midProgress = zheng.progress(in: engine.progress)
        #expect(midProgress.unlockedCount == 2)
        #expect(!midProgress.isCompleted)
        #expect(midProgress.completionFraction > 0 && midProgress.completionFraction < 1.0)
    }

    @Test("C7: HistoricalEventCatalog covers all 12 months and distinguishes exact-day vs fallback matches")
    func testDailyHistoricalEvents() {
        let allIDs = Set(LandmarkCatalog.all.map(\.id))
        let coveredMonths = Set(HistoricalEventCatalog.all.map(\.month))
        #expect(coveredMonths == Set(1...12))

        for event in HistoricalEventCatalog.all {
            if let landmarkID = event.relatedLandmarkID {
                #expect(allIDs.contains(landmarkID))
            }
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current

        // Exact match on Sept 19 (National Heritage Day)
        let sept19 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 19, hour: 10))!
        let exact = HistoricalEventCatalog.event(for: sept19, calendar: calendar)
        #expect(exact.isExactDayMatch == true)
        #expect(exact.event.month == 9 && exact.event.day == 19)

        // Fallback match on a non-event date
        let jan3 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 3, hour: 10))!
        let fallback = HistoricalEventCatalog.event(for: jan3, calendar: calendar)
        #expect(fallback.isExactDayMatch == false)
    }

    @Test("C8: HistoricalTimelineSummary enriches timeline nodes with contemporaneous worldParallel")
    func testWorldChronicleTimelineParallels() {
        let engine = FogOfWarEngine()
        for id in ["anping-fort", "taipei-north-gate", "presidential-office", "athens-acropolis"] {
            let landmark = LandmarkCatalog.landmark(id: id)!
            engine.markTrackBreak()
            engine.processLocation(landmark.coordinate)
        }

        let summary = HistoricalTimelineSummary.build(from: engine.progress)
        #expect(summary.nodes.count >= 4)
        for node in summary.nodes {
            #expect(!(node.worldParallel ?? "").isEmpty)
        }
        let northGateNode = summary.nodes.first { $0.landmark.id == "taipei-north-gate" }
        #expect(northGateNode?.worldParallel?.contains("自由女神") == true)
    }

    @Test("C9: National Heritage Day medal triggers exclusively when unlocking or visiting a landmark during 9/15-9/25")
    func testNationalHeritageDayMedalWindow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current

        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let emptyStreet = GeoCoordinate(latitude: 24.5000, longitude: 121.0000)

        let sept14 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 14, hour: 12))!
        let sept19 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 19, hour: 12))!
        let sept20 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 20, hour: 12))!
        let sept26 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 26, hour: 12))!

        // 1. Outside window (9/14 & 9/26) must NOT earn medal
        let outsideEngine = FogOfWarEngine()
        outsideEngine.processLocation(northGate.coordinate, timestamp: sept14)
        #expect(outsideEngine.progress.earnedMedals["medal-national-heritage-day"] == nil)

        outsideEngine.markTrackBreak()
        outsideEngine.processLocation(LandmarkCatalog.landmark(id: "chihkan-tower")!.coordinate, timestamp: sept26)
        #expect(outsideEngine.progress.earnedMedals["medal-national-heritage-day"] == nil)

        // 2. Empty street inside window (9/19) with NO landmark unlocked/visited must NOT earn medal
        let emptyEngine = FogOfWarEngine()
        emptyEngine.processLocation(emptyStreet, timestamp: sept19)
        #expect(emptyEngine.progress.earnedMedals["medal-national-heritage-day"] == nil)

        // 3. Unlocking a landmark on 9/19 DOES earn medal
        let unlockEngine = FogOfWarEngine()
        let result = unlockEngine.processLocation(northGate.coordinate, timestamp: sept19)
        #expect(unlockEngine.progress.earnedMedals["medal-national-heritage-day"] != nil)
        #expect(result.newlyEarnedMedals.contains(where: { $0.id == "medal-national-heritage-day" }))

        // 4. Revisiting a previously unlocked landmark on 9/20 also earns medal
        outsideEngine.markTrackBreak()
        let revisitResult = outsideEngine.processLocation(northGate.coordinate, timestamp: sept20)
        #expect(outsideEngine.progress.earnedMedals["medal-national-heritage-day"] != nil)
        #expect(revisitResult.newlyEarnedMedals.contains(where: { $0.id == "medal-national-heritage-day" }))
    }
}
