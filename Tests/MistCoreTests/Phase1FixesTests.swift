import Foundation
import Testing
@testable import MistCore

@Suite("Phase 1: Data-Loss and Core Correctness Fixes")
struct Phase1FixesTests {

    @Test("a) Exploring new location after erase invalidates erase undo so undo cannot eat new progress")
    func eraseThenExploreInvalidatesUndo() {
        let engine = FogOfWarEngine()
        let p1 = GeoCoordinate(latitude: 25.04000, longitude: 121.51000)
        let p2 = p1.moved(byMeters: 200, bearingDegrees: 90)
        let p3 = p2.moved(byMeters: 200, bearingDegrees: 90)
        let t0 = Date(timeIntervalSince1970: 1_766_000_000)

        engine.processLocation(p1, timestamp: t0)
        engine.processLocation(p2, timestamp: t0.addingTimeInterval(20))
        engine.eraseFog(around: p2, radiusMeters: 70)
        #expect(engine.canUndoErase == true)

        // New exploration after erase must clear the undo stack.
        let r3 = engine.processLocation(p3, timestamp: t0.addingTimeInterval(40))
        #expect(!r3.newlyClearedCells.isEmpty)
        #expect(engine.canUndoErase == false)
        #expect(engine.undoLastErase() == false)

        let p3Key = WebMercatorProjection.tileKey(for: p3, zoom: engine.configuration.zoomLevel)
        #expect(engine.isTileExplored(p3Key))
    }

    @Test("b) Drag erase stroke with multiple eraseFog calls pushes only one undo snapshot")
    func dragEraseStrokeProducesSingleUndo() {
        let engine = FogOfWarEngine()
        let start = GeoCoordinate(latitude: 25.04500, longitude: 121.51000)
        let mid = start.moved(byMeters: 120, bearingDegrees: 90)
        let end = mid.moved(byMeters: 120, bearingDegrees: 90)
        let t0 = Date(timeIntervalSince1970: 1_766_010_000)

        engine.processLocation(start, timestamp: t0)
        engine.processLocation(mid, timestamp: t0.addingTimeInterval(15))
        engine.processLocation(end, timestamp: t0.addingTimeInterval(30))

        let originalCellCount = engine.progress.exploredCellCount
        let originalArea = engine.progress.exploredAreaSquareMeters

        engine.beginEraseStroke()
        engine.eraseFog(around: start, radiusMeters: 65)
        engine.eraseFog(around: mid, radiusMeters: 65)
        engine.eraseFog(around: end, radiusMeters: 65)
        engine.endEraseStroke()

        #expect(engine.progress.exploredCellCount < originalCellCount)
        #expect(engine.canUndoErase == true)

        // A single undo restores ALL three drag erase calls in the stroke.
        #expect(engine.undoLastErase() == true)
        #expect(engine.progress.exploredCellCount == originalCellCount)
        #expect(abs(engine.progress.exploredAreaSquareMeters - originalArea) < 0.01)
        #expect(engine.canUndoErase == false)
    }

    @Test("c) Newly explored cells along an interpolated walk always start with visitCount == 1")
    func firstWalkCellsHaveVisitCountOne() {
        let engine = FogOfWarEngine()
        let p1 = GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        let p2 = p1.moved(byMeters: 120, bearingDegrees: 90)
        let t0 = Date(timeIntervalSince1970: 1_766_020_000)

        engine.processLocation(p1, timestamp: t0)
        engine.processLocation(p2, timestamp: t0.addingTimeInterval(30))

        let cells = engine.allExploredCells()
        #expect(!cells.isEmpty)
        #expect(cells.allSatisfy { $0.visitCount == 1 })
    }

    @Test("d) Implausible GPS jump (> 70 m/s) neither clears fog nor adds distance, while 10x virtual speed works")
    func implausibleSpeedJumpIsRejected() {
        let engine = FogOfWarEngine()
        let origin = GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        let t0 = Date(timeIntervalSince1970: 1_766_030_000)

        engine.processLocation(origin, timestamp: t0)
        let cellsBefore = engine.progress.exploredCellCount
        let distBefore = engine.progress.totalDistanceMeters

        // Jump 800 m in 2 seconds -> 400 m/s (> 70 m/s) -> must be rejected completely
        let glitchPoint = origin.moved(byMeters: 800, bearingDegrees: 90)
        let glitchResult = engine.processLocation(glitchPoint, timestamp: t0.addingTimeInterval(2.0))

        #expect(glitchResult.newlyClearedCells.isEmpty)
        #expect(glitchResult.addedDistanceMeters == 0)
        #expect(engine.progress.exploredCellCount == cellsBefore)
        #expect(engine.progress.totalDistanceMeters == distBefore)
        let glitchKey = WebMercatorProjection.tileKey(for: glitchPoint, zoom: engine.configuration.zoomLevel)
        #expect(!engine.isTileExplored(glitchKey))

        // Plausible 10x virtual speed (~15 m/s: 30 m in 2 seconds) succeeds normally
        let validPoint = origin.moved(byMeters: 30, bearingDegrees: 90)
        let validResult = engine.processLocation(validPoint, timestamp: t0.addingTimeInterval(4.0))
        #expect(validResult.addedDistanceMeters > 25)
    }

    @Test("e) CSV importer filters NaN and infinity values so ExplorerProgress remains JSON-encodable")
    func csvFiltersNonFiniteNumbersForSafeJSONEncoding() throws {
        let csv = """
        latitude,longitude,timestamp,accuracy,altitude,speed
        25.04765,121.51115,2026-10-10T01:00:00Z,NaN,inf,-inf
        NaN,121.51035,2026-10-10T01:01:00Z,5.0,12.0,1.5
        25.04680,inf,2026-10-10T01:02:00Z,5.0,12.0,1.5
        25.04680,121.51035,2026-10-10T01:03:00Z,6.5,14.2,1.8
        """
        let engine = FogOfWarEngine()
        let report = try CSVTrackImporter.importCSV(csv, into: engine)

        #expect(report.importedPointCount == 2)
        #expect(report.warnings.count == 2)

        let firstPoint = engine.progress.routeHistory[0]
        #expect(firstPoint.horizontalAccuracy == nil)
        #expect(firstPoint.altitudeMeters == nil)
        #expect(firstPoint.speedMetersPerSecond == nil)

        // Must encode cleanly without throwing invalidValue on NaN/Infinity
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(engine.progress)
        #expect(!data.isEmpty)
    }
}
