import Foundation
import Testing
@testable import MistCore

@Suite("M1 Country/City Footprints & D Recap Data Layer")
struct M1AndRecapTests {

    @Test("CountryResolver resolves Taipei, Kinmen, Matsu, Istanbul, Seoul, Nairobi, Paris and returns nil for open ocean")
    func testCountryResolverCoverage() {
        let resolver = CountryResolver.shared
        #expect(resolver.totalCountryCount >= 180)
        #expect(resolver.allShapes.contains(where: { $0.isoCode == "TW" }))

        let samples: [(GeoCoordinate, String)] = [
            (GeoCoordinate(latitude: 25.0478, longitude: 121.5110), "TW"), // Taipei North Gate
            (GeoCoordinate(latitude: 24.4493, longitude: 118.3767), "TW"), // Kinmen
            (GeoCoordinate(latitude: 26.1505, longitude: 119.9289), "TW"), // Matsu
            (GeoCoordinate(latitude: 23.5711, longitude: 119.5793), "TW"), // Penghu
            (GeoCoordinate(latitude: 41.0082, longitude: 28.9784), "TR"),  // Istanbul
            (GeoCoordinate(latitude: 37.5665, longitude: 126.9780), "KR"), // Seoul
            (GeoCoordinate(latitude: -1.2921, longitude: 36.8219), "KE"),  // Nairobi
            (GeoCoordinate(latitude: 48.8566, longitude: 2.3522), "FR"),   // Paris
            (GeoCoordinate(latitude: 22.3193, longitude: 114.1694), "HK"), // Hong Kong
            (GeoCoordinate(latitude: 1.3521, longitude: 103.8198), "SG")   // Singapore
        ]

        for (coord, expectedISO) in samples {
            let resolved = resolver.resolve(coord)
            #expect(resolved?.isoCode == expectedISO)
            let name = resolved?.localizedName ?? ""
            #expect(!name.isEmpty)
        }

        // Mid-Pacific ocean should not resolve to any country
        #expect(resolver.resolve(GeoCoordinate(latitude: 0.0, longitude: -160.0)) == nil)
    }

    @Test("Backward-compatible ExplorerProgress decode and backfillVisitedCountries populate countries and coarse tiles")
    func testBackwardCompatibleDecodeAndBackfill() throws {
        // Legacy JSON missing visitedPlaces, resolvedGeocodeTiles, pendingGeocodeTiles
        let legacyJSON = """
        {
          "explorerName": "舊版旅人",
          "exploredCells": [],
          "routeHistory": [
            {
              "id": "00000000-0000-0000-0000-000000000001",
              "coordinate": { "latitude": 25.0478, "longitude": 121.5110 },
              "timestamp": 0,
              "horizontalAccuracy": 5,
              "startsNewSegment": true
            },
            {
              "id": "00000000-0000-0000-0000-000000000002",
              "coordinate": { "latitude": 35.6762, "longitude": 139.6503 },
              "timestamp": 86400,
              "horizontalAccuracy": 5,
              "startsNewSegment": true
            }
          ],
          "totalDistanceMeters": 1000,
          "exploredAreaSquareMeters": 400,
          "referenceAreaSquareMeters": 10000000,
          "unlockedLandmarks": {},
          "earnedMedals": {},
          "certificates": [],
          "nextCertificateSequence": 1,
          "currentSessionDistanceMeters": 0,
          "lastUpdatedAt": 86400
        }
        """

        let decoder = JSONDecoder()
        let decoded = try decoder.decode(ExplorerProgress.self, from: Data(legacyJSON.utf8))
        #expect(decoded.explorerName == "舊版旅人")
        #expect(decoded.visitedPlaces.isEmpty)
        #expect(decoded.pendingGeocodeTiles.isEmpty)
        #expect(decoded.resolvedGeocodeTiles.isEmpty)

        let engine = FogOfWarEngine(progress: decoded)
        let added = engine.backfillVisitedCountries(timeZone: TimeZone(secondsFromGMT: 8 * 3600)!)
        #expect(added == 2)

        let snapshot = engine.progress
        #expect(snapshot.visitedCountryCount == 2)
        let isoSet = Set(snapshot.visitedCountries.map(\.countryCode))
        #expect(isoSet == Set(["TW", "JP"]))
        #expect(snapshot.pendingGeocodeTiles.count == 2)
    }

    @Test("recordResolvedCity tracks multi-day visits and triggers footprint medals")
    func testCityVisitsAndFootprintMedals() {
        let engine = FogOfWarEngine()
        let taipeiTZ = TimeZone(identifier: "Asia/Taipei")!
        let taipeiCoord = GeoCoordinate(latitude: 25.0478, longitude: 121.5110)

        // Same day twice -> visitDays stays 1
        let day1a = Date(timeIntervalSince1970: 1_770_000_000)
        let day1b = day1a.addingTimeInterval(3600)
        engine.recordResolvedCity(
            tileKey: CoarsePlaceGrid.tileKey(for: taipeiCoord),
            countryCode: "TW",
            adminArea: "臺北市",
            city: "臺北市",
            coordinate: taipeiCoord,
            visitedAt: day1a,
            timeZone: taipeiTZ
        )
        engine.recordResolvedCity(
            tileKey: "manual-taipei-2",
            countryCode: "TW",
            adminArea: "臺北市",
            city: "臺北市",
            coordinate: taipeiCoord,
            visitedAt: day1b,
            timeZone: taipeiTZ
        )

        #expect(engine.progress.visitedPlaces[PlaceVisitRecord.cityID(isoCode: "TW", name: "臺北市")]?.visitDays == 1)

        // Accumulate 30 distinct calendar days in Taipei -> unlocks 30-day city medal
        for offset in 1..<30 {
            let dayDate = day1a.addingTimeInterval(TimeInterval(offset) * 86_400)
            engine.recordResolvedCity(
                tileKey: "manual-taipei-day-\(offset)",
                countryCode: "TW",
                adminArea: "臺北市",
                city: "臺北市",
                coordinate: taipeiCoord,
                visitedAt: dayDate,
                timeZone: taipeiTZ
            )
        }

        var snapshot = engine.progress
        #expect(snapshot.maxSingleCityVisitDays == 30)
        #expect(snapshot.earnedMedals["medal-city-30-days"] != nil)

        // Add remaining 21 Taiwan cities to reach all 22 Taiwan cities + 5 cities + 5 countries
        for (idx, cityName) in ExplorerProgress.taiwan22Cities.dropFirst().enumerated() {
            engine.recordResolvedCity(
                tileKey: "tw-city-\(idx)",
                countryCode: "TW",
                adminArea: cityName,
                city: cityName,
                coordinate: taipeiCoord,
                visitedAt: day1a.addingTimeInterval(TimeInterval(idx + 1) * 60),
                timeZone: taipeiTZ
            )
        }
        snapshot = engine.progress
        #expect(snapshot.taiwanVisitedCityCount == 22)
        #expect(snapshot.earnedMedals["medal-cities-5"] != nil)
        #expect(snapshot.earnedMedals["medal-cities-15"] != nil)
        #expect(snapshot.earnedMedals["medal-taiwan-22-cities"] != nil)

        // Add 4 foreign countries -> total 5 countries unlocks medal-countries-5
        let foreignCoords: [(String, String, GeoCoordinate)] = [
            ("JP", "東京都", GeoCoordinate(latitude: 35.6762, longitude: 139.6503)),
            ("KR", "首爾特別市", GeoCoordinate(latitude: 37.5665, longitude: 126.9780)),
            ("SG", "新加坡", GeoCoordinate(latitude: 1.3521, longitude: 103.8198)),
            ("FR", "巴黎", GeoCoordinate(latitude: 48.8566, longitude: 2.3522))
        ]
        for (iso, cityName, coord) in foreignCoords {
            engine.recordResolvedCity(
                tileKey: "foreign-\(iso)",
                countryCode: iso,
                adminArea: cityName,
                city: cityName,
                coordinate: coord,
                visitedAt: day1a,
                timeZone: taipeiTZ
            )
        }
        snapshot = engine.progress
        #expect(snapshot.visitedCountryCount == 5)
        #expect(snapshot.earnedMedals["medal-countries-5"] != nil)
    }

    @Test("Virtual sandbox isolates fog, landmarks, and visitedPlaces from formal progress")
    func testVirtualSandboxIsolation() {
        let engine = FogOfWarEngine()
        let taipei = GeoCoordinate(latitude: 25.0478, longitude: 121.5110)
        engine.processLocation(taipei, timestamp: Date(timeIntervalSince1970: 1_770_000_000))
        let formalBefore = engine.progress
        #expect(formalBefore.visitedCountryCount == 1)

        engine.enterVirtualSandbox()
        #expect(engine.isInVirtualSandbox)
        #expect(engine.progress.exploredCellCount == 0)

        // Walk in Paris & Rome inside sandbox
        engine.processLocation(GeoCoordinate(latitude: 48.8566, longitude: 2.3522), timestamp: Date(timeIntervalSince1970: 1_770_000_100))
        engine.processLocation(GeoCoordinate(latitude: 41.8902, longitude: 12.4922), timestamp: Date(timeIntervalSince1970: 1_770_000_200))
        // City resolution called while in sandbox should not pollute formal progress
        let sandboxMedals = engine.recordResolvedCity(
            tileKey: "sandbox-tile",
            countryCode: "FR",
            adminArea: "Paris",
            city: "Paris",
            coordinate: GeoCoordinate(latitude: 48.8566, longitude: 2.3522)
        )
        #expect(sandboxMedals.isEmpty)
        #expect(engine.progress.exploredCellCount > 0)

        let exited = engine.exitVirtualSandbox()
        #expect(exited)
        #expect(!engine.isInVirtualSandbox)

        let formalAfter = engine.progress
        #expect(formalAfter.exploredCellCount == formalBefore.exploredCellCount)
        #expect(formalAfter.visitedCountryCount == 1)
        #expect(formalAfter.visitedCountries.first?.countryCode == "TW")
        #expect(formalAfter.unlockedLandmarks.count == formalBefore.unlockedLandmarks.count)
    }

    @Test("BackupManager exports, restores, and merges visitedPlaces and journeys")
    func testBackupVisitedPlacesAndJourneysMerge() throws {
        var p1 = ExplorerProgress(explorerName: "旅人甲")
        let d1 = Date(timeIntervalSince1970: 1_770_000_000)
        p1.visitedPlaces[PlaceVisitRecord.countryID(isoCode: "TW")] = PlaceVisitRecord(
            id: PlaceVisitRecord.countryID(isoCode: "TW"),
            level: .country,
            countryCode: "TW",
            name: "台灣",
            firstVisitedAt: d1,
            lastVisitedAt: d1,
            visitDays: 1,
            visitDayKeys: ["2026-02-02"],
            sampleCoordinate: GeoCoordinate(latitude: 25.04, longitude: 121.51)
        )
        p1.pendingGeocodeTiles["tile-a"] = GeoCoordinate(latitude: 25.04, longitude: 121.51)

        let j1 = JourneyRecord(
            title: "台北晨走",
            startedAt: d1,
            endedAt: d1.addingTimeInterval(600),
            source: .liveGPS,
            distanceMeters: 850,
            elevationGainMeters: 12,
            newlyClearedCellCount: 25,
            visitedLandmarkIDs: [],
            eraCounts: [:],
            autoSummary: "台北晨走",
            routePoints: [],
            timeZoneIdentifier: "Asia/Taipei",
            activeDurationSeconds: 600
        )

        var p2 = ExplorerProgress(explorerName: "旅人甲")
        let d2 = d1.addingTimeInterval(86_400)
        p2.visitedPlaces[PlaceVisitRecord.countryID(isoCode: "TW")] = PlaceVisitRecord(
            id: PlaceVisitRecord.countryID(isoCode: "TW"),
            level: .country,
            countryCode: "TW",
            name: "台灣",
            firstVisitedAt: d2,
            lastVisitedAt: d2,
            visitDays: 1,
            visitDayKeys: ["2026-02-03"],
            sampleCoordinate: GeoCoordinate(latitude: 25.04, longitude: 121.51)
        )
        p2.resolvedGeocodeTiles.insert("tile-a")
        p2.pendingGeocodeTiles["tile-b"] = GeoCoordinate(latitude: 35.68, longitude: 139.65)

        let j2 = JourneyRecord(
            title: "東京散步",
            startedAt: d2,
            endedAt: d2.addingTimeInterval(900),
            source: .gpxImport,
            distanceMeters: 1200,
            elevationGainMeters: 20,
            newlyClearedCellCount: 40,
            visitedLandmarkIDs: [],
            eraCounts: [:],
            autoSummary: "東京散步",
            routePoints: [],
            timeZoneIdentifier: "Asia/Tokyo",
            activeDurationSeconds: 900
        )

        let data = try BackupManager.exportData(from: p2, journeys: [j2], exportedAt: d2)
        let archive = try BackupManager.decodeArchive(from: data)
        #expect(archive.summary.journeyCount == 1)

        let restoreEngine = FogOfWarEngine(progress: p1)
        let restored = try BackupManager.restore(from: data, into: restoreEngine, mode: .mergeSafely, existingJourneys: [j1])
        let merged = restoreEngine.progress
        #expect(merged.visitedPlaces[PlaceVisitRecord.countryID(isoCode: "TW")]?.visitDays == 2)
        #expect(merged.resolvedGeocodeTiles.contains("tile-a"))
        #expect(merged.pendingGeocodeTiles["tile-a"] == nil)
        #expect(merged.pendingGeocodeTiles["tile-b"] != nil)
        #expect(restored.resultingJourneys.count == 2)
    }

    @Test("RecapBuilder excludes virtual walks, honors journey timezones, and evaluates eligibility")
    func testRecapBuilderAggregation() {
        var calendar = Calendar(identifier: .gregorian)
        let taipeiTZ = TimeZone(identifier: "Asia/Taipei")!
        let nyTZ = TimeZone(identifier: "America/New_York")!
        calendar.timeZone = taipeiTZ

        // Q1 2026 interval
        let q1Start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let q1End = calendar.date(from: DateComponents(year: 2026, month: 4, day: 1))!
        let interval = DateInterval(start: q1Start, end: q1End)

        // Two journeys in Taipei morning (08:00 CST -> slot 1: 06-11) + one in NY evening (20:00 EST -> slot 3: 18-23)
        // Plus one virtualWalk that must be ignored + one Q2 journey outside interval
        var nyCal = Calendar(identifier: .gregorian)
        nyCal.timeZone = nyTZ

        let j1Date = calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 8))! // Monday in Taipei
        let j2Date = calendar.date(from: DateComponents(year: 2026, month: 2, day: 18, hour: 9))! // Wednesday in Taipei
        let j3Date = nyCal.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 20))!   // Friday evening in NY
        let virtualDate = calendar.date(from: DateComponents(year: 2026, month: 2, day: 1, hour: 14))!
        let q2Date = calendar.date(from: DateComponents(year: 2026, month: 4, day: 5, hour: 10))!

        func makeJourney(title: String, start: Date, source: JourneySource, distance: Double, elev: Double, tz: String) -> JourneyRecord {
            JourneyRecord(
                title: title,
                startedAt: start,
                endedAt: start.addingTimeInterval(1800),
                source: source,
                distanceMeters: distance,
                elevationGainMeters: elev,
                newlyClearedCellCount: 10,
                visitedLandmarkIDs: [],
                eraCounts: [.mingQing: 1],
                autoSummary: title,
                routePoints: [],
                timeZoneIdentifier: tz,
                activeDurationSeconds: 1800
            )
        }

        let journeys: [JourneyRecord] = [
            makeJourney(title: "J1", start: j1Date, source: .liveGPS, distance: 3_000, elev: 50, tz: "Asia/Taipei"),
            makeJourney(title: "J2", start: j2Date, source: .gpxImport, distance: 5_000, elev: 120, tz: "Asia/Taipei"),
            makeJourney(title: "J3", start: j3Date, source: .liveGPS, distance: 2_500, elev: 30, tz: "America/New_York"),
            makeJourney(title: "Virtual", start: virtualDate, source: .virtualWalk, distance: 99_000, elev: 999, tz: "Asia/Taipei"),
            makeJourney(title: "Q2", start: q2Date, source: .liveGPS, distance: 10_000, elev: 100, tz: "Asia/Taipei")
        ]

        var progress = ExplorerProgress(explorerName: "展覧旅人")
        let keyInPeriod = FogTileKey(zoom: 21, x: 1_756_000, y: 900_000)
        progress.exploredCells[keyInPeriod] = ExploredCell(key: keyInPeriod, firstExploredAt: j1Date)
        progress.visitedPlaces[PlaceVisitRecord.countryID(isoCode: "TW")] = PlaceVisitRecord(
            id: PlaceVisitRecord.countryID(isoCode: "TW"),
            level: .country,
            countryCode: "TW",
            name: "台灣",
            firstVisitedAt: j1Date,
            sampleCoordinate: GeoCoordinate(latitude: 25.04, longitude: 121.51)
        )
        progress.landmarkNotes["taipei-north-gate"] = LandmarkNote(landmarkID: "taipei-north-gate", content: "城門夕照", updatedAt: j2Date)

        // < 3 real journeys -> ineligible
        let ineligibleSummary = RecapBuilder.build(
            journeys: Array(journeys.prefix(2)) + [journeys[3]],
            progress: progress,
            interval: interval,
            calendar: calendar
        )
        #expect(!ineligibleSummary.isEligible)
        #expect(ineligibleSummary.journeyCount == 2)

        // 3 real journeys -> eligible, virtualWalk excluded
        let summary = RecapBuilder.build(
            journeys: journeys,
            progress: progress,
            interval: interval,
            calendar: calendar
        )
        #expect(summary.isEligible)
        #expect(summary.journeyCount == 3)
        #expect(abs(summary.totalDistanceMeters - 10_500) < 0.001)
        #expect(abs(summary.totalElevationGainMeters - 200) < 0.001)
        #expect(summary.newlyClearedCellCount == 1)
        #expect(summary.newCountries.count == 1)
        #expect(summary.featuredNotes.count == 1)
        #expect(!summary.distanceComparisonText.isEmpty)

        // Verify local-timezone weekday × 4-hour slot matrix:
        // j1: Mon (row 1), slot 1 (06-11)
        // j2: Wed (row 3), slot 1 (06-11)
        // j3: Fri (row 5), slot 3 (18-23 in America/New_York)
        #expect(summary.weekdayTimeMatrix.count == 7)
        #expect(summary.weekdayTimeMatrix[1][1] == 1)
        #expect(summary.weekdayTimeMatrix[3][1] == 1)
        #expect(summary.weekdayTimeMatrix[5][3] == 1)
    }

    @Test("Long journey compaction protects active journey start and JourneyAnalyzer.applyErasure recalculates segments")
    func testCompactionGuardAndJourneyErasure() {
        let engine = FogOfWarEngine()
        let baseDate = Date(timeIntervalSince1970: 1_770_000_000)

        // Preload 4,500 older points before active journey
        for i in 0..<4_500 {
            let coord = GeoCoordinate(latitude: 25.0000 + Double(i) * 0.00001, longitude: 121.5000)
            engine.processLocation(coord, timestamp: baseDate.addingTimeInterval(Double(i)))
        }

        engine.beginJourney()
        let journeyStartCoord = GeoCoordinate(latitude: 25.0600, longitude: 121.5100)
        for j in 0..<600 {
            let coord = GeoCoordinate(latitude: journeyStartCoord.latitude + Double(j) * 0.00001, longitude: journeyStartCoord.longitude)
            engine.processLocation(coord, timestamp: baseDate.addingTimeInterval(5_000 + Double(j)))
        }

        let journey = engine.finalizeCurrentJourney(source: .liveGPS)
        #expect(journey != nil)
        #expect(journey?.routePoints.count == 600)
        #expect(abs((journey?.routePoints.first?.coordinate.latitude ?? 0) - journeyStartCoord.latitude) < 1e-6)

        // Erase middle points from the finalized journey
        let midCoord = journey!.routePoints[300].coordinate
        let erased = JourneyAnalyzer.applyErasure(around: midCoord, radiusMeters: 40, to: [journey!])
        #expect(erased.count == 1)
        #expect(erased[0].routePoints.count < 600)
        #expect(erased[0].distanceMeters < journey!.distanceMeters)
        #expect(erased[0].routePoints.contains(where: { $0.startsNewSegment && $0.id != erased[0].routePoints.first?.id }))
    }
}
