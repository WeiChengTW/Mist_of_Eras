import Foundation
import Testing
@testable import MistCore

@Suite("Phase 2: Incremental Fog Sync and Single-Source Persistence")
struct Phase2PerfTests {

    @Test("FogRevealResult.updatedCells includes newly cleared cells and revisit-upgraded cells")
    func incrementalUpdatedCells() {
        let engine = FogOfWarEngine()
        let p1 = GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        let p2 = p1.moved(byMeters: 160, bearingDegrees: 90)
        let t0 = Date(timeIntervalSince1970: 1_766_100_000)

        let r1 = engine.processLocation(p1, timestamp: t0)
        #expect(r1.updatedCells.count == r1.newlyClearedCells.count)
        #expect(r1.updatedCells.allSatisfy { $0.visitCount == 1 })

        // Walk away so p1 is outside active footprint
        _ = engine.processLocation(p2, timestamp: t0.addingTimeInterval(20))

        // Return to p1 -> newlyClearedCells should be empty, but updatedCells must contain visitCount == 2 upgrades
        let r3 = engine.processLocation(p1, timestamp: t0.addingTimeInterval(40))
        let p1Key = WebMercatorProjection.tileKey(for: p1, zoom: engine.configuration.zoomLevel)
        let upgradedP1 = r3.updatedCells.first { $0.key == p1Key }
        #expect(upgradedP1 != nil)
        #expect(upgradedP1?.visitCount == 2)
    }

    @Test("ProgressPersistence writes compact JSON and single-source loadMerged migrates legacy cells")
    func compactJSONAndSingleSourceMigration() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MistPhase2Tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jsonURL = tempDir.appendingPathComponent("explorer_progress.json")
        let binURL = tempDir.appendingPathComponent("fog_cells.bin")

        let persistence = ProgressPersistence(fileURL: jsonURL)
        let binaryStore = FogBinaryStore(fileURL: binURL)

        let engine = FogOfWarEngine()
        let t0 = Date(timeIntervalSince1970: 1_766_200_000)
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let away = northGate.coordinate.moved(byMeters: 180, bearingDegrees: 90)
        engine.processLocation(northGate.coordinate, timestamp: t0)
        engine.processLocation(away, timestamp: t0.addingTimeInterval(25))

        let snapshot = engine.progress
        #expect(snapshot.exploredCellCount > 20)

        // 1. Legacy JSON save (stripExploredCells: false) produces compact non-prettyPrinted JSON
        try persistence.save(snapshot, stripExploredCells: false)
        let legacyText = try String(contentsOf: jsonURL, encoding: .utf8)
        #expect(!legacyText.contains("\n")) // Compact single-line JSON

        // Put a partial binary store with a higher visitCount on one cell to test safe merge during migration
        let ngKey = WebMercatorProjection.tileKey(for: northGate.coordinate, zoom: engine.configuration.zoomLevel)
        var olderBinarySubset: [FogTileKey: ExploredCell] = [:]
        if var ngCell = snapshot.exploredCells[ngKey] {
            ngCell.visitCount = 4
            olderBinarySubset[ngKey] = ngCell
        }
        try binaryStore.save(olderBinarySubset)

        // 2. loadMerged detects legacy cells in JSON, merges with binaryStore, and flags didMigrateLegacyCells == true
        let firstLoad = try persistence.loadMerged(with: binaryStore)
        #expect(firstLoad.didMigrateLegacyCells == true)
        #expect(firstLoad.progress?.exploredCellCount == snapshot.exploredCellCount)
        #expect(firstLoad.progress?.exploredCells[ngKey]?.visitCount == 4)

        // 3. Migrate to single-source: strip cells from JSON and store in binaryStore
        let migratedProgress = firstLoad.progress!
        try persistence.save(migratedProgress, stripExploredCells: true)
        try binaryStore.save(migratedProgress.exploredCells)

        let strippedJSON = try String(contentsOf: jsonURL, encoding: .utf8)
        #expect(strippedJSON.contains("\"exploredCells\":[]"))

        // 4. Subsequent loadMerged restores all cells from binaryStore with didMigrateLegacyCells == false
        let secondLoad = try persistence.loadMerged(with: binaryStore)
        #expect(secondLoad.didMigrateLegacyCells == false)
        #expect(secondLoad.progress?.exploredCellCount == snapshot.exploredCellCount)
        #expect(secondLoad.progress?.exploredCells[ngKey]?.visitCount == 4)
        #expect(secondLoad.progress?.unlockedLandmarks == snapshot.unlockedLandmarks)

        // 5. Full backup export still includes all exploredCells
        let backupData = try BackupManager.exportData(from: secondLoad.progress!, exportedAt: t0)
        let decodedBackup = try BackupManager.decodeArchive(from: backupData)
        #expect(decodedBackup.progress.exploredCellCount == snapshot.exploredCellCount)
    }
}
