import Foundation
import Testing
@testable import MistCore

@Suite("Milestone 2: Elevation, Eraser/Undo, Notes, OpenData, Timeline, Journeys, BinaryStore")
struct Milestone2Tests {

    @Test("Elevation gain and live speed accumulate accurately via processLocation and VirtualPlayerEngine")
    func elevationAndSpeedTracking() {
        let engine = FogOfWarEngine()
        let base = GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        let p2 = base.moved(byMeters: 50, bearingDegrees: 90)
        let p3 = p2.moved(byMeters: 50, bearingDegrees: 90)
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        engine.processLocation(base, timestamp: t0, altitudeMeters: 10.0, speedMetersPerSecond: 1.5)
        engine.processLocation(p2, timestamp: t0.addingTimeInterval(30), altitudeMeters: 18.5, speedMetersPerSecond: 2.2) // +8.5m climb
        engine.processLocation(p3, timestamp: t0.addingTimeInterval(60), altitudeMeters: 15.0, speedMetersPerSecond: 2.0) // descent, no gain added

        #expect(abs(engine.progress.totalElevationGainMeters - 8.5) < 0.01)
        #expect(engine.progress.routeHistory.last?.altitudeMeters == 15.0)
        #expect(engine.progress.routeHistory.last?.speedMetersPerSecond == 2.0)

        // VirtualPlayerEngine supplies altitude and speed
        let vpEngine = FogOfWarEngine()
        let player = VirtualPlayerEngine(initialRoute: VirtualRouteCatalog.taipeiHeritageExpress, speedMultiplier: 5.0)
        player.play()
        _ = player.step(deltaTime: 2.0, into: vpEngine)
        #expect(player.snapshot.currentSpeedMetersPerSecond > 5.0)
        #expect(player.snapshot.currentAltitudeMeters > 0)
        #expect(vpEngine.progress.routeHistory.last?.altitudeMeters != nil)
        #expect(vpEngine.progress.routeHistory.last?.speedMetersPerSecond != nil)
    }

    @Test("GPS drift eraser removes cells and points, splits segments, recalculates stats, and supports Undo")
    func fogEraserAndUndo() {
        let engine = FogOfWarEngine()
        let start = GeoCoordinate(latitude: 25.04000, longitude: 121.51000)
        let drift = start.moved(byMeters: 300, bearingDegrees: 90)
        let resume = drift.moved(byMeters: 300, bearingDegrees: 90)
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        engine.processLocation(start, timestamp: t0, altitudeMeters: 10)
        engine.processLocation(drift, timestamp: t0.addingTimeInterval(60), altitudeMeters: 25)
        engine.processLocation(resume, timestamp: t0.addingTimeInterval(120), altitudeMeters: 20)

        let originalArea = engine.progress.exploredAreaSquareMeters
        let originalDist = engine.progress.totalDistanceMeters
        let originalGain = engine.progress.totalElevationGainMeters
        #expect(engine.progress.routeHistory.count == 3)
        #expect(!engine.canUndoErase)

        // Empty erase outside explored area should be a no-op and not push undo
        let farAway = start.moved(byMeters: 2_000, bearingDegrees: 180)
        let noop = engine.eraseFog(around: farAway, radiusMeters: 60)
        #expect(noop.erasedCellCount == 0)
        #expect(!engine.canUndoErase)

        // Erase the drifted middle point
        let eraseResult = engine.eraseFog(around: drift, radiusMeters: 80)
        #expect(eraseResult.erasedCellCount > 0)
        #expect(eraseResult.erasedRoutePointCount == 1)
        #expect(eraseResult.canUndo)
        #expect(engine.progress.exploredAreaSquareMeters < originalArea)
        #expect(engine.progress.totalDistanceMeters < originalDist)
        #expect(engine.progress.totalElevationGainMeters < originalGain)
        #expect(engine.progress.routeHistory.count == 2)
        // Surviving point after gap MUST have startsNewSegment == true
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)

        // Undo restores exact prior progress
        #expect(engine.undoLastErase() == true)
        #expect(abs(engine.progress.exploredAreaSquareMeters - originalArea) < 0.01)
        #expect(abs(engine.progress.totalDistanceMeters - originalDist) < 0.01)
        #expect(engine.progress.routeHistory.count == 3)
        #expect(!engine.canUndoErase)
    }

    @Test("Revisit hotspots, era filters, and LandmarkNote CRUD + backup merge work properly")
    func hotspotsEraAndLandmarkNotes() throws {
        let engine = FogOfWarEngine()
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let away = northGate.coordinate.moved(byMeters: 250, bearingDegrees: 180)

        let t0 = Date(timeIntervalSince1970: 1_765_500_000)
        engine.processLocation(northGate.coordinate, timestamp: t0)
        engine.processLocation(away, timestamp: t0.addingTimeInterval(600))
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(5 * 3600))
        engine.processLocation(away, timestamp: t0.addingTimeInterval(5 * 3600 + 600))
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(10 * 3600))

        let hotspots = engine.topRevisitedHotspots(limit: 5)
        #expect(!hotspots.isEmpty)
        #expect(hotspots.contains(where: { $0.landmarkID == northGate.id && $0.totalVisitCount >= 3 }))

        // Era filtering & ordering
        #expect(HistoricalEra.prehistoricAndAncient.chronologicalOrder < HistoricalEra.mingQing.chronologicalOrder)
        #expect(HistoricalEra.allCases.allSatisfy { !$0.eraGuideSummary.isEmpty })
        #expect(engine.landmarks(in: nil).count == LandmarkCatalog.all.count)
        #expect(engine.landmarks(in: .dutchAndSpanish).allSatisfy { $0.era == .dutchAndSpanish })

        // LandmarkNote CRUD & Backup merge (newer wins)
        engine.saveNote(for: northGate.id, content: "舊筆記", mood: "📷 記錄", updatedAt: t0)
        #expect(engine.note(for: northGate.id)?.content == "舊筆記")

        let backupA = try BackupManager.exportData(from: engine.progress, exportedAt: t0)

        engine.saveNote(for: northGate.id, content: "更新後的北門心得", mood: "✨ 感動", updatedAt: t0.addingTimeInterval(100))
        let engineOld = FogOfWarEngine()
        engineOld.saveNote(for: northGate.id, content: "較舊心得", mood: "☕️", updatedAt: t0.addingTimeInterval(10))

        let newerData = try BackupManager.exportData(from: engine.progress, exportedAt: t0.addingTimeInterval(100))
        _ = try BackupManager.restore(from: newerData, into: engineOld, mode: .mergeSafely)
        #expect(engineOld.note(for: northGate.id)?.content == "更新後的北門心得")

        // Merging older backup over newer must NOT overwrite newer note
        _ = try BackupManager.restore(from: backupA, into: engineOld, mode: .mergeSafely)
        #expect(engineOld.note(for: northGate.id)?.content == "更新後的北門心得")

        engineOld.deleteNote(for: northGate.id)
        #expect(engineOld.note(for: northGate.id) == nil)
    }

    @Test("Progressive landmark unlock stage advances 1 -> 2 -> 3+ without stationary inflation")
    func progressiveLandmarkUnlockStage() {
        let engine = FogOfWarEngine()
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let outside = northGate.coordinate.moved(byMeters: 200, bearingDegrees: 0)
        let t0 = Date(timeIntervalSince1970: 1_765_600_000)

        #expect(engine.unlockStage(forLandmark: northGate.id) == .locked)
        #expect(LandmarkUnlockStage.locked.unlocksFullContent == false)
        #expect(LandmarkUnlockStage.locked.sealTitle == "未解鎖")

        // 1st visit -> .summaryOnly ("初訪印記" / full story unlocked immediately)
        engine.processLocation(northGate.coordinate, timestamp: t0)
        #expect(engine.unlockStage(forLandmark: northGate.id) == .summaryOnly)
        #expect(LandmarkUnlockStage.summaryOnly.displayName == "初訪印記")
        #expect(LandmarkUnlockStage.summaryOnly.sealTitle == "初訪")
        #expect(LandmarkUnlockStage.summaryOnly.unlocksFullContent == true)
        #expect(engine.visitCount(forLandmark: northGate.id) == 1)

        // Stationary ticks inside radius within 10 min must NOT increment
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(300))
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(600))
        #expect(engine.visitCount(forLandmark: northGate.id) == 1)

        // Leave & return within 4h cooldown must NOT increment; leaving & returning after >= 4h -> 2nd visit (.storyUnlocked)
        engine.processLocation(outside, timestamp: t0.addingTimeInterval(700))
        engine.processLocation(northGate.coordinate, timestamp: t0.addingTimeInterval(800))
        #expect(engine.visitCount(forLandmark: northGate.id) == 1)

        let t2 = t0.addingTimeInterval(5 * 3600)
        engine.processLocation(outside, timestamp: t2.addingTimeInterval(-300))
        engine.processLocation(northGate.coordinate, timestamp: t2)
        #expect(engine.visitCount(forLandmark: northGate.id) == 2)
        #expect(engine.unlockStage(forLandmark: northGate.id) == .storyUnlocked)
        #expect(LandmarkUnlockStage.storyUnlocked.displayName == "熟客印記")
        #expect(LandmarkUnlockStage.storyUnlocked.sealTitle == "熟客")
        #expect(LandmarkUnlockStage.storyUnlocked.unlocksFullContent == true)

        // Leave & wait >= 4h cooldown -> 3rd visit (.mastered / "古蹟守護者")
        let t3 = t2.addingTimeInterval(5 * 3600)
        engine.processLocation(outside, timestamp: t3.addingTimeInterval(-300))
        engine.processLocation(northGate.coordinate, timestamp: t3)
        #expect(engine.visitCount(forLandmark: northGate.id) == 3)
        #expect(engine.unlockStage(forLandmark: northGate.id) == .mastered)
        #expect(LandmarkUnlockStage.mastered.displayName == "古蹟守護者")
        #expect(LandmarkUnlockStage.mastered.sealTitle == "守護者")
        #expect(LandmarkUnlockStage.mastered.unlocksFullContent == true)
    }

    @Test("OpenDataLandmarkImporter parses MOC open-data JSON and standard arrays")
    func openDataLandmarkImporter() throws {
        let mocJSON = """
        {
          "records": [
            {
              "caseId": "moc-101",
              "caseName": "新竹市役所",
              "assetsClassifyName": "市定古蹟",
              "belongCity": "新竹市",
              "belongAddress": "新竹市東區中央路116號",
              "buildingCreateYear": "1925年",
              "latitude": "24.8058",
              "longitude": "120.9693"
            },
            {
              "caseId": "moc-bad",
              "caseName": "無座標資料"
            }
          ]
        }
        """
        let imported = try OpenDataLandmarkImporter.importLandmarks(from: mocJSON)
        #expect(imported.count == 1)
        #expect(imported[0].id == "moc-101")
        #expect(imported[0].contentTier == .standard)
        #expect(imported[0].city == "新竹市")
        #expect(imported[0].era == .japaneseEra)
        #expect(imported[0].yearBuiltNumeric == 1925)
        #expect(imported[0].sourceAttribution == "文化部國家文化資產網開放資料")
    }

    @Test("Era coverage, city stats, timeline summary, and JourneyAnalyzer auto-annotations")
    func eraCoverageTimelineAndJourneyAnalyzer() throws {
        let engine = FogOfWarEngine()
        let report = try GPXCodec.importGPX(GPXCodec.sampleTaipeiTourGPX, into: engine)

        #expect(report.journeyRecord != nil)
        let journey = report.journeyRecord!
        #expect(journey.source == .gpxImport)
        #expect(journey.visitedLandmarkIDs.count >= 5)
        #expect((journey.eraCounts[.mingQing] ?? 0) >= 2)
        #expect(!journey.autoSummary.isEmpty)

        // Era coverage & city stats
        let eraReport = RegionExplorationSummary.summarizeEraCoverage(progress: engine.progress)
        let mingQing = eraReport.items.first { $0.era == .mingQing }!
        #expect(mingQing.visitedCount >= 2 && mingQing.totalCount >= mingQing.visitedCount)

        let regionReport = RegionExplorationSummary.summarize(progress: engine.progress)
        let taipeiCity = regionReport.cities.first { $0.name == "臺北市" }
        #expect(taipeiCity != nil && taipeiCity!.unlockedLandmarkCount >= 5)

        // Personal historical timeline (also add Athens Acropolis BCE -447)
        engine.markTrackBreak()
        engine.processLocation(LandmarkCatalog.landmark(id: "athens-acropolis")!.coordinate)
        let timeline = HistoricalTimelineSummary.build(from: engine.progress)
        #expect(timeline.earliestYear == -447)
        #expect((timeline.latestYear ?? 0) >= 1919)
        #expect(timeline.spanYears >= 2366)
        #expect(timeline.spanDescription.contains("西元前 447 年"))

        // Live journey finalization
        engine.beginJourney()
        let tainanTower = LandmarkCatalog.landmark(id: "chihkan-tower")!
        engine.markTrackBreak()
        engine.processLocation(tainanTower.coordinate, altitudeMeters: 12)
        let liveJourney = engine.finalizeCurrentJourney(title: "府城快閃", source: .liveGPS)
        #expect(liveJourney != nil)
        #expect(liveJourney?.title == "府城快閃")
        #expect(liveJourney?.visitedLandmarkIDs.contains(tainanTower.id) == true)
        #expect(engine.finalizeCurrentJourney() == nil)
    }

    @Test("FogBinaryStore LZFSE compression shrinks footprint and round-trips losslessly")
    func fogBinaryStoreRoundTrip() throws {
        let engine = FogOfWarEngine()
        let player = VirtualPlayerEngine(initialRoute: VirtualRouteCatalog.taipeiHeritageExpress, speedMultiplier: 10.0)
        player.play()
        for _ in 0..<250 where player.snapshot.state == .playing {
            _ = player.step(deltaTime: 1.0, into: engine)
        }

        let cells = engine.progress.exploredCells
        #expect(cells.count > 100)

        let binaryData = try FogBinaryStore.encode(cells)
        let jsonEncoder = JSONEncoder()
        jsonEncoder.dateEncodingStrategy = .iso8601
        let jsonData = try jsonEncoder.encode(Array(cells.values))

        // LZFSE binary must be dramatically smaller than JSON
        #expect(binaryData.count < jsonData.count / 4)

        let decoded = try FogBinaryStore.decode(binaryData)
        #expect(decoded.count == cells.count)
        for (key, cell) in cells {
            let restored = decoded[key]
            #expect(restored != nil)
            #expect(restored?.visitCount == cell.visitCount)
            #expect(abs((restored?.firstExploredAt.timeIntervalSince1970 ?? 0) - cell.firstExploredAt.timeIntervalSince1970) < 1e-6)
        }
    }
}
