import Foundation
import Testing
@testable import MistCore

@Suite("Virtual Joystick & Speed Presets")
struct VirtualJoystickTests {

    @Test("VirtualSpeedPreset covers 4, 9, 20, 60, and 120 km/h safely below 70 m/s guard")
    func testSpeedPresets() {
        #expect(VirtualSpeedPreset.walk.kilometersPerHour == 4.0)
        #expect(VirtualSpeedPreset.jog.kilometersPerHour == 9.0)
        #expect(VirtualSpeedPreset.bike.kilometersPerHour == 20.0)
        #expect(VirtualSpeedPreset.drive.kilometersPerHour == 60.0)
        #expect(VirtualSpeedPreset.express.kilometersPerHour == 120.0)

        for preset in VirtualSpeedPreset.allCases {
            #expect(!preset.displayName.isEmpty)
            #expect(preset.metersPerSecond < FogOfWarEngine.maxPlausibleSpeedMetersPerSecond)
        }
    }

    @Test("Joystick deadzone and zero throttle stay stationary without emitting ticks")
    func testJoystickDeadzoneAndRelease() {
        let origin = GeoCoordinate(latitude: 25.0478, longitude: 121.5110)
        let player = VirtualPlayerEngine()
        player.startJoystickRoam(from: origin, speedKilometersPerHour: 9.0)

        #expect(player.isJoystickControlled)
        #expect(player.joystickThrottle == 0.0)
        #expect(player.snapshot.targetSpeedKilometersPerHour == 9.0)
        #expect(player.tick(deltaTime: 1.0) == nil)

        // Sub-deadzone (< 0.08) snaps to 0 and returns nil
        player.setJoystickInput(headingDegrees: 90.0, throttle: 0.05)
        #expect(player.joystickThrottle == 0.0)
        #expect(player.tick(deltaTime: 1.0) == nil)

        // Active push moves, then release to 0 stops emitting ticks
        player.setJoystickInput(headingDegrees: 90.0, throttle: 1.0)
        let moved = player.tick(deltaTime: 1.0)
        #expect(moved != nil)

        player.setJoystickInput(headingDegrees: 90.0, throttle: 0.0)
        #expect(player.joystickThrottle == 0.0)
        #expect(player.tick(deltaTime: 1.0) == nil)
    }

    @Test("Joystick advances accurately east and north and scales 4 to 120 km/h without teleport rejection")
    func testJoystickDirectionalMotionAndSpeedScaling() {
        let origin = GeoCoordinate(latitude: 25.0400, longitude: 121.5100)
        let player = VirtualPlayerEngine()
        let engine = FogOfWarEngine()
        let t0 = Date(timeIntervalSince1970: 1_770_000_000)

        player.startJoystickRoam(from: origin, speedKilometersPerHour: VirtualSpeedPreset.walk.kilometersPerHour) // 4 km/h
        player.setJoystickInput(headingDegrees: 90.0, throttle: 1.0) // Due East

        let stepEast = player.step(deltaTime: 10.0, into: engine, timestamp: t0)!
        #expect(stepEast.addedDistanceMeters == 0) // First point in engine
        let pAfterEast = player.snapshot.currentCoordinate
        let expectedEastDist = (4.0 / 3.6) * 10.0 // ~11.11 m
        #expect(abs(origin.distance(to: pAfterEast) - expectedEastDist) < 0.25)
        #expect(abs(origin.bearing(to: pAfterEast) - 90.0) < 0.5)

        // Switch to 60 km/h driving speed due North at full throttle
        player.setTargetSpeedKilometersPerHour(VirtualSpeedPreset.drive.kilometersPerHour)
        player.setJoystickInput(headingDegrees: 0.0, throttle: 1.0)
        let snap60 = player.snapshot
        #expect(abs(snap60.targetSpeedKilometersPerHour - 60.0) < 0.01)
        #expect(abs(snap60.effectiveMetersPerSecond - (60.0 / 3.6)) < 0.01)

        let stepNorth = player.step(deltaTime: 6.0, into: engine, timestamp: t0.addingTimeInterval(16.0))!
        let expectedNorthDist = (60.0 / 3.6) * 6.0 // 100.0 m
        #expect(abs(stepNorth.addedDistanceMeters - expectedNorthDist) < 0.5)
        let pAfterNorth = player.snapshot.currentCoordinate
        #expect(abs(pAfterEast.bearing(to: pAfterNorth) - 0.0) < 0.5 || abs(pAfterEast.bearing(to: pAfterNorth) - 360.0) < 0.5)

        // Switch to 120 km/h express speed at half throttle (16.67 m/s) -> must NOT trigger 70 m/s teleport guard
        player.setTargetSpeedKilometersPerHour(VirtualSpeedPreset.express.kilometersPerHour)
        player.setJoystickInput(headingDegrees: 180.0, throttle: 0.5)
        let stepSouth = player.step(deltaTime: 6.0, into: engine, timestamp: t0.addingTimeInterval(22.0))!
        #expect(abs(stepSouth.addedDistanceMeters - 100.0) < 0.5)
        #expect(engine.progress.routeHistory.count == 3)
    }
}
