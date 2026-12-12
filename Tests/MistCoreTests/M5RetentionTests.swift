import Foundation
import Testing
@testable import MistCore

@Suite("M5 Themed Routes, Nearest Locked Landmarks & Widget Snapshot")
struct M5RetentionTests {

    @Test("VirtualRouteCatalog contains 5 themed routes with valid featured landmark IDs and tracks route progress")
    func testThemedRoutesAndProgress() {
        let routes = VirtualRouteCatalog.all
        #expect(routes.count == 5)
        #expect(Set(routes.map(\.id)).count == 5)

        let allIDs = Set(LandmarkCatalog.all.map(\.id))
        for route in routes {
            #expect(!route.themeTag.isEmpty)
            #expect(!route.difficultyLabel.isEmpty)
            #expect(route.estimatedMinutes > 0)
            #expect(!route.featuredLandmarkIDs.isEmpty)
            for landmarkID in route.featuredLandmarkIDs {
                #expect(allIDs.contains(landmarkID))
            }
        }

        // Walk the new Wanhua Bangka themed route and verify progress reaches 100%
        let engine = FogOfWarEngine()
        let route = VirtualRouteCatalog.wanhuaBangkaWalk
        let initialProgress = route.progress(in: engine.progress)
        #expect(initialProgress.unlockedCount == 0)
        #expect(!initialProgress.isCompleted)
        #expect(initialProgress.remainingLandmarkIDs == route.featuredLandmarkIDs)

        let player = VirtualPlayerEngine(initialRoute: route, speedMultiplier: 10.0)
        player.play()
        for _ in 0..<250 where player.snapshot.state == .playing {
            _ = player.step(deltaTime: 1.0, into: engine)
        }

        let completedProgress = route.progress(in: engine.progress)
        #expect(completedProgress.unlockedCount == route.featuredLandmarkIDs.count)
        #expect(completedProgress.completionFraction == 1.0)
        #expect(completedProgress.isCompleted)
        #expect(completedProgress.remainingLandmarkIDs.isEmpty)
    }

    @Test("nearestLockedLandmarks returns sorted locked matches with accurate 8-point cardinal directions")
    func testNearestLockedLandmarksAndDirections() {
        // Verify all 8 compass sectors
        let expectedDirections: [(Double, String)] = [
            (0.0, "北"),
            (359.0, "北"),
            (45.0, "東北"),
            (90.0, "東"),
            (135.0, "東南"),
            (180.0, "南"),
            (225.0, "西南"),
            (270.0, "西"),
            (315.0, "西北")
        ]
        for (deg, expected) in expectedDirections {
            #expect(NearestLandmarkMatch.cardinalDirection(for: deg) == expected)
        }

        let engine = FogOfWarEngine()
        let origin = GeoCoordinate(latitude: 25.0478, longitude: 121.5170) // Taipei Main Station
        let nearest3 = engine.nearestLockedLandmarks(from: origin, limit: 3, maxRadiusMeters: 5_000)
        #expect(nearest3.count == 3)
        #expect(nearest3[0].distanceMeters <= nearest3[1].distanceMeters)
        #expect(nearest3[1].distanceMeters <= nearest3[2].distanceMeters)

        // Unlock the nearest one and confirm it disappears from nearestLockedLandmarks
        let firstTarget = nearest3[0].landmark
        engine.processLocation(firstTarget.coordinate)
        let afterUnlock = engine.nearestLockedLandmarks(from: origin, limit: 3, maxRadiusMeters: 5_000)
        #expect(!afterUnlock.contains(where: { $0.landmark.id == firstTarget.id }))
    }

    @Test("WidgetSnapshotStore builds, saves, and loads snapshot cleanly with fallback URL")
    func testWidgetSnapshotRoundTrip() throws {
        let engine = FogOfWarEngine()
        let origin = GeoCoordinate(latitude: 25.0478, longitude: 121.5110)
        engine.processLocation(origin, timestamp: Date(timeIntervalSince1970: 1_770_000_000))

        let snapshot = WidgetSnapshotStore.makeSnapshot(
            from: engine.progress,
            currentCoordinate: origin,
            updatedAt: Date(timeIntervalSince1970: 1_770_000_050)
        )
        #expect(snapshot.unlockedLandmarkCount >= 1)
        #expect(snapshot.totalLandmarkCount == LandmarkCatalog.all.count)
        #expect(snapshot.visitedCountryCount >= 1)
        #expect(snapshot.nearestLockedName != nil)
        #expect((snapshot.nearestLockedDistanceMeters ?? 0) > 0)

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mist-widget-test-\(UUID().uuidString)")
            .appendingPathComponent("widget_snapshot.json")
        defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

        try WidgetSnapshotStore.save(snapshot, to: tempURL)
        let loaded = WidgetSnapshotStore.load(from: tempURL)
        #expect(loaded == snapshot)

        // Fallback sharedFileURL never crashes even without App Group entitlement
        let fallbackURL = WidgetSnapshotStore.sharedFileURL()
        #expect(fallbackURL.lastPathComponent == WidgetSnapshotStore.defaultFileName)
    }
}
