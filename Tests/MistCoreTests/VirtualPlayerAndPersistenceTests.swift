import Foundation
import Testing
@testable import MistCore

@Suite("VirtualPlayerEngine and Persistence")
struct VirtualPlayerAndPersistenceTests {
    @Test("Taipei heritage virtual route clears fog and unlocks all 6 route landmarks")
    func virtualPlayerTaipeiHeritageRoute() {
        let fogEngine = FogOfWarEngine()
        let virtualPlayer = VirtualPlayerEngine(
            initialRoute: VirtualRouteCatalog.taipeiHeritageExpress,
            baseMetersPerSecond: 1.5,
            speedMultiplier: 10.0
        )

        virtualPlayer.play()
        var iterations = 0
        while virtualPlayer.snapshot.state == .playing && iterations < 1_000 {
            _ = virtualPlayer.step(deltaTime: 1.0, into: fogEngine)
            iterations += 1
        }

        #expect(virtualPlayer.snapshot.state == .completed)
        #expect(virtualPlayer.snapshot.routeProgress == 1.0)
        #expect(fogEngine.progress.exploredCellCount > 150)
        #expect(fogEngine.progress.totalDistanceMeters > 3_500)
        #expect(fogEngine.progress.exploredPercentage > 0)

        let expectedLandmarkIDs = [
            "taipei-north-gate",
            "futai-street-mansion",
            "presidential-office",
            "taipei-little-south-gate",
            "bopiliao-historic-block",
            "chiang-kai-shek-memorial"
        ]
        for id in expectedLandmarkIDs {
            #expect(fogEngine.isLandmarkUnlocked(id), "Expected landmark \(id) to unlock along route")
        }

        // Expect milestone medals and landmark + medal certificates
        #expect(fogEngine.progress.earnedMedals["medal-first-mist-cleared"] != nil)
        #expect(fogEngine.progress.earnedMedals["medal-first-landmark"] != nil)
        #expect(fogEngine.progress.earnedMedals["medal-three-landmarks"] != nil)
        #expect(fogEngine.progress.earnedMedals["medal-one-kilometer-stride"] != nil)
        #expect(fogEngine.progress.earnedMedals["medal-single-expedition-1500"] != nil)
        #expect(fogEngine.progress.certificates.count >= expectedLandmarkIDs.count)
    }

    @Test("Dadaocheng and Tainan routes unlock their respective landmarks")
    func dadaochengAndTainanRoutes() {
        let fog1 = FogOfWarEngine()
        let player1 = VirtualPlayerEngine(initialRoute: VirtualRouteCatalog.dadaochengWalk, speedMultiplier: 10.0)
        player1.play()
        for _ in 0..<400 where player1.snapshot.state == .playing {
            _ = player1.step(deltaTime: 1.0, into: fog1)
        }
        #expect(fog1.isLandmarkUnlocked("taipei-north-gate"))
        #expect(fog1.isLandmarkUnlocked("dadaocheng-dihua"))

        let fog2 = FogOfWarEngine()
        let player2 = VirtualPlayerEngine(initialRoute: VirtualRouteCatalog.tainanAncientCapital, speedMultiplier: 15.0)
        player2.play()
        for _ in 0..<800 where player2.snapshot.state == .playing {
            _ = player2.step(deltaTime: 1.0, into: fog2)
        }
        #expect(fog2.isLandmarkUnlocked("chihkan-tower"))
        #expect(fog2.isLandmarkUnlocked("anping-fort"))
    }

    @Test("Pause, resume, speed multiplier, and free-roam mode behave predictably")
    func playbackControlsAndFreeRoam() {
        let player = VirtualPlayerEngine(initialRoute: VirtualRouteCatalog.dadaochengWalk, baseMetersPerSecond: 2.0, speedMultiplier: 1.0)
        #expect(player.tick(deltaTime: 1.0) == nil) // Idle does not move

        player.play()
        let c1 = player.tick(deltaTime: 1.0)
        #expect(c1 != nil)
        let d1 = player.snapshot.distanceWalkedOnRoute
        #expect(abs(d1 - 2.0) < 0.01)

        player.pause()
        #expect(player.tick(deltaTime: 2.0) == nil)
        #expect(player.snapshot.state == .paused)

        player.speedMultiplier = 5.0
        player.resume()
        let c2 = player.tick(deltaTime: 1.0)
        #expect(c2 != nil)
        #expect(abs((player.snapshot.distanceWalkedOnRoute - d1) - 10.0) < 0.01)

        // Free roam mode
        let start = GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        player.startFreeRoam(from: start, headingDegrees: 90.0)
        let f1 = player.tick(deltaTime: 3.0)
        #expect(f1 != nil)
        #expect(start.distance(to: f1!) > 20.0)
    }

    @Test("JSON persistence round-trip preserves all progress data")
    func jsonPersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MistCoreTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("progress.json")
        let persistence = ProgressPersistence(fileURL: fileURL)

        #expect(try persistence.load() == nil)

        let engine = FogOfWarEngine()
        engine.setExplorerName("李探險家")
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let futai = LandmarkCatalog.landmark(id: "futai-street-mansion")!
        let fixedStart = Date(timeIntervalSince1970: 1_765_432_100)
        engine.processPath([
            northGate.coordinate.moved(byMeters: 30, bearingDegrees: 0),
            northGate.coordinate,
            futai.coordinate
        ], startTime: fixedStart, stepInterval: 2.0)

        let savedSnapshot = engine.progress
        try persistence.save(savedSnapshot)

        let loaded = try persistence.load()
        #expect(loaded != nil)
        #expect(loaded?.explorerName == "李探險家")
        #expect(loaded?.exploredCellCount == savedSnapshot.exploredCellCount)
        #expect(loaded?.exploredAreaSquareMeters == savedSnapshot.exploredAreaSquareMeters)
        #expect(loaded?.totalDistanceMeters == savedSnapshot.totalDistanceMeters)
        #expect(loaded?.unlockedLandmarks == savedSnapshot.unlockedLandmarks)
        #expect(loaded?.earnedMedals == savedSnapshot.earnedMedals)
        #expect(loaded?.certificates == savedSnapshot.certificates)
        #expect(loaded?.nextCertificateSequence == savedSnapshot.nextCertificateSequence)

        try persistence.delete()
        #expect(try persistence.load() == nil)
    }
}
