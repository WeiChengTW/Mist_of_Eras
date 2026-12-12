import Foundation
import Testing
@testable import MistCore

@Suite("M7 Five-Tier Seals, Great-Circle Flights & Regional/Global Daily History")
struct M7SealsFlightsHistoryTests {

    @Test("Five-tier SealGrade classifies landmarks and propagates into issued Certificates backward-compatibly")
    func testFiveTierSealGrades() throws {
        let colosseum = LandmarkCatalog.landmark(id: "roman-colosseum")!
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!
        let redHouse = LandmarkCatalog.landmark(id: "taipei-red-house")!
        let winery = LandmarkCatalog.all.first { ($0.category ?? "") == "歷史建築" }!

        #expect(colosseum.sealGrade == .worldHeritage)
        #expect(northGate.sealGrade == .nationalMonument)
        #expect(redHouse.sealGrade == .municipalMonument)
        #expect(winery.sealGrade == .historicBuilding)
        #expect(SealGrade.passportStamp.displayName == "旅人戳記")

        // Issued landmark certificate carries landmark.sealGrade; medal certificate carries .passportStamp
        let engine = FogOfWarEngine()
        let result = engine.processLocation(northGate.coordinate)
        let landmarkCert = result.newlyIssuedCertificates.first { $0.landmarkID == northGate.id }
        #expect(landmarkCert?.sealGrade == .nationalMonument)
        let medalCert = result.newlyIssuedCertificates.first { $0.medalID != nil }
        #expect(medalCert?.sealGrade == .passportStamp)

        // Legacy certificate JSON without sealGrade decodes safely
        let legacyCertJSON = """
        {
          "id": "00000000-0000-0000-0000-000000000010",
          "certificateNumber": "MOE-2026-0001",
          "kind": "landmarkDiscovery",
          "explorerName": "旅人",
          "title": "認證",
          "subjectName": "北門",
          "issuedAt": 0,
          "coordinate": { "latitude": 25.0478, "longitude": 121.5110 },
          "historicalCommentary": "評語",
          "sealStyle": "cinnabarClassic"
        }
        """
        let decodedLegacy = try JSONDecoder().decode(Certificate.self, from: Data(legacyCertJSON.utf8))
        #expect(decodedLegacy.sealGrade == nil)
    }

    @Test("Great-circle SLERP splits trans-Pacific flights cleanly across the antimeridian")
    func testGreatCircleAntimeridianSplit() {
        #expect(AirportCatalog.all.count >= 36)
        #expect(AirportCatalog.airport(code: "tpe")?.countryCode == "TW")
        #expect(AirportCatalog.search("東京").count >= 2)

        let tpe = AirportCatalog.airport(code: "TPE")!
        let lax = AirportCatalog.airport(code: "LAX")!
        let flight = FlightRecord(from: tpe, to: lax)

        #expect(flight.greatCircleDistanceMeters > 10_000_000)
        #expect(flight.routeLabel == "TPE ✈ LAX")

        let segments = flight.greatCircleSegments(steps: 64)
        #expect(segments.count == 2)
        for seg in segments {
            #expect(seg.count >= 2)
            for idx in 1..<seg.count {
                #expect(abs(seg[idx].longitude - seg[idx - 1].longitude) <= 180.0 + 1e-6)
            }
        }
    }

    @Test("addFlight illuminates passport countries/cities without clearing fog or adding walking distance")
    func testAddFlightPassportWithoutFogOrWalkingInflation() throws {
        let engine = FogOfWarEngine()
        let imported = try FlightCSVImporter.importFlights(from: FlightCSVImporter.sampleFlightsCSV)
        #expect(imported.count == 3)

        let added = engine.addFlights(imported)
        #expect(added == 3)

        let progress = engine.progress
        #expect(progress.flights.count == 3)
        #expect(progress.totalFlightDistanceMeters > 10_000_000)

        // Strictly zero ground fog clearing or walking distance inflation
        #expect(progress.exploredCellCount == 0)
        #expect(progress.exploredAreaSquareMeters == 0)
        #expect(progress.totalDistanceMeters == 0)
        #expect(progress.routeHistory.isEmpty)

        // Departure & arrival countries and airport cities are illuminated in visitedPlaces
        let countryISOs = Set(progress.visitedCountries.map(\.countryCode))
        #expect(countryISOs == Set(["TW", "JP", "FR", "IT"]))
        let cityNames = Set(progress.visitedCities.map(\.name))
        #expect(cityNames.contains("桃園市"))
        #expect(cityNames.contains("東京"))
        #expect(cityNames.contains("巴黎"))
        #expect(cityNames.contains("羅馬"))

        // Coordinate CSV mode skips NaN rows
        let coordCSV = """
        from_lat,from_lon,to_lat,to_lon,date,departure,arrival
        25.0797,121.2342,35.7720,140.3929,2026-05-01,TPE,NRT
        nan,121.0,35.0,140.0,2026-05-02,BAD,BAD
        """
        let coordFlights = try FlightCSVImporter.importFlights(from: coordCSV)
        #expect(coordFlights.count == 1)

        // Backup merge deduplicates flights; deleteFlight removes by ID
        let targetEngine = FogOfWarEngine()
        let data = try BackupManager.exportData(from: progress)
        _ = try BackupManager.restore(from: data, into: targetEngine, mode: .mergeSafely)
        #expect(targetEngine.progress.flights.count == 3)

        let firstID = targetEngine.progress.flights[0].id
        #expect(targetEngine.deleteFlight(id: firstID) == true)
        #expect(targetEngine.progress.flights.count == 2)
    }

    @Test("RecapBuilder includes period flights separately from walking distance")
    func testRecapBuilderFlightStats() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31))!
        let interval = DateInterval(start: start, end: end)

        let flights = try FlightCSVImporter.importFlights(from: FlightCSVImporter.sampleFlightsCSV)
        let progress = ExplorerProgress(flights: flights)

        let summary = RecapBuilder.build(
            journeys: [],
            progress: progress,
            interval: interval,
            calendar: calendar
        )
        #expect(summary.totalDistanceMeters == 0)
        #expect(summary.flightCount == 3)
        #expect(summary.totalFlightDistanceMeters > 10_000_000)
        #expect(summary.flightRouteLabels == ["TPE ✈ NRT", "NRT ✈ CDG", "CDG ✈ FCO"])
    }

    @Test("HistoricalEventCatalog matches local TW/JP/IT regions, falls back cleanly, and supports global toggle")
    func testRegionalAndGlobalDailyHistory() {
        #expect(HistoricalEventCatalog.all.count >= 36)
        let allIDs = Set(LandmarkCatalog.all.map(\.id))
        for event in HistoricalEventCatalog.all {
            if let lid = event.relatedLandmarkID {
                #expect(allIDs.contains(lid))
            }
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let sept14 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 14, hour: 12))!
        let sept19 = calendar.date(from: DateComponents(year: 2026, month: 9, day: 19, hour: 12))!

        // Local TW -> Taiwan events
        let twMatch = HistoricalEventCatalog.match(
            for: sept19,
            scope: .local,
            currentCountryCode: "TW",
            calendar: calendar
        )
        #expect(twMatch.event.countryCode == "TW")
        #expect(twMatch.isExactDayMatch == true)
        #expect(!twMatch.didFallbackToGlobal)

        // Local JP -> Japan events (Sept 14 Kiyomizu-dera)
        let jpMatch = HistoricalEventCatalog.match(
            for: sept14,
            scope: .local,
            currentCountryCode: "JP",
            calendar: calendar
        )
        #expect(jpMatch.event.countryCode == "JP")
        #expect(jpMatch.isExactDayMatch == true)
        #expect(!jpMatch.didFallbackToGlobal)

        // Local IT -> Italy events
        let itMatch = HistoricalEventCatalog.match(
            for: sept14,
            scope: .local,
            currentCountryCode: "IT",
            calendar: calendar
        )
        #expect(itMatch.event.countryCode == "IT")
        #expect(!itMatch.didFallbackToGlobal)

        // Country with no curated events & empty visitedCountries -> falls back cleanly to global
        let fallbackMatch = HistoricalEventCatalog.match(
            for: sept14,
            scope: .local,
            currentCountryCode: "IS",
            visitedCountryCodes: [],
            calendar: calendar
        )
        #expect(fallbackMatch.didFallbackToGlobal == true)

        // Explicit .global scope finds exact-day global match
        let globalMatch = HistoricalEventCatalog.match(
            for: sept14,
            scope: .global,
            currentCountryCode: "TW",
            calendar: calendar
        )
        #expect(globalMatch.event.countryCode == "JP")
        #expect(globalMatch.isExactDayMatch == true)
        #expect(!globalMatch.didFallbackToGlobal)
    }
}
