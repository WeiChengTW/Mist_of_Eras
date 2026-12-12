import Foundation
import Testing
@testable import MistCore

@Suite("Google Maps Timeline Importer (JSON & KML)")
struct GoogleTimelineImporterTests {

    @Test("Format 1: 2024+ semanticSegments JSON clears ground fog, unlocks landmarks, splits FLYING to FlightRecord, and enforces post-import track break")
    func testSemanticSegmentsSampleImport() throws {
        let engine = FogOfWarEngine()
        let report = try GoogleTimelineImporter.importData(
            Data(GoogleTimelineImporter.sampleTimelineJSON.utf8),
            fileName: "Timeline.json",
            into: engine
        )

        #expect(report.detectedFormat == .semanticSegmentsJSON)
        #expect(report.importedGroundPoints == 7)
        #expect(report.groundSegmentCount == 2)
        #expect(report.importedFlights.count == 1)

        let flight = report.importedFlights[0]
        #expect(flight.departureCode == "TPE")
        #expect(flight.arrivalCode == "NRT")

        // Landmarks along Taipei ground segment unlocked within <= 35m
        let unlockedIDs = Set(report.newlyUnlockedLandmarks.map(\.id))
        #expect(unlockedIDs.contains("taipei-north-gate"))
        #expect(unlockedIDs.contains("futai-street-mansion"))

        // Walking distance must NOT include the ~2,100 km Taipei-Tokyo flight
        #expect(report.addedDistanceMeters > 100 && report.addedDistanceMeters < 5_000)
        #expect(engine.progress.totalDistanceMeters < 5_000)
        #expect(engine.progress.flights.count == 1)

        // Mid-ocean between Taipei & Tokyo must remain covered in fog
        let midOcean = GeoCoordinate(latitude: 28.5, longitude: 130.0)
        let midKey = WebMercatorProjection.tileKey(for: midOcean, zoom: engine.configuration.zoomLevel)
        #expect(!engine.isTileExplored(midKey))

        // Passport countries TW & JP illuminated
        let countryISOs = Set(engine.progress.visitedCountries.map(\.countryCode))
        #expect(countryISOs.contains("TW"))
        #expect(countryISOs.contains("JP"))

        // Journeys built with .googleTimeline source
        #expect(report.journeys.count == 2)
        #expect(report.journeys.allSatisfy { $0.source == .googleTimeline })

        // Post-import live GPS tick far away must NOT connect or add distance due to defer { markTrackBreak() }
        let postResult = engine.processLocation(GeoCoordinate(latitude: 22.99748, longitude: 120.20255))
        #expect(postResult.addedDistanceMeters == 0)
        #expect(engine.progress.routeHistory.last?.startsNewSegment == true)
    }

    @Test("Format 1b: semanticSegments supports geo:lat,lon, durationMinutesOffsetFromStartTime, and visit placeLocation")
    func testSemanticSegmentsVariants() throws {
        let json = """
        {
          "semanticSegments": [
            {
              "startTime": "2026-04-01T10:00:00+08:00",
              "endTime": "2026-04-01T10:10:00+08:00",
              "timelinePath": [
                { "point": "geo:25.04765,121.51115", "durationMinutesOffsetFromStartTime": "0" },
                { "point": "geo:25.04730,121.51080", "durationMinutesOffsetFromStartTime": "5" }
              ]
            },
            {
              "startTime": "2026-04-01T11:00:00+08:00",
              "endTime": "2026-04-01T11:30:00+08:00",
              "visit": {
                "topCandidate": {
                  "placeLocation": { "latLng": "25.03685°, 121.50215°" }
                }
              }
            }
          ]
        }
        """
        let engine = FogOfWarEngine()
        let report = try GoogleTimelineImporter.importData(Data(json.utf8), into: engine)
        #expect(report.detectedFormat == .semanticSegmentsJSON)
        #expect(report.importedGroundPoints == 3)
        #expect(engine.isLandmarkUnlocked("taipei-north-gate"))
        #expect(engine.isLandmarkUnlocked("bopiliao-historic-block"))
    }

    @Test("Format 2: Legacy Takeout Records.json filters accuracy > 500m and splits implicit high-speed flight hops")
    func testTakeoutRecordsJSON() throws {
        let json = """
        {
          "locations": [
            {
              "latitudeE7": 250476500,
              "longitudeE7": 1215111500,
              "accuracy": 18,
              "altitude": 12,
              "timestamp": "2026-05-01T08:00:00Z"
            },
            {
              "latitudeE7": 250468000,
              "longitudeE7": 1215103500,
              "accuracy": 25,
              "timestampMs": "1777622700000"
            },
            {
              "latitudeE7": 240000000,
              "longitudeE7": 1210000000,
              "accuracy": 950,
              "timestamp": "2026-05-01T08:10:00Z"
            },
            {
              "latitudeE7": 357720000,
              "longitudeE7": 1403929000,
              "accuracy": 35,
              "timestamp": "2026-05-01T11:30:00Z"
            }
          ]
        }
        """
        let engine = FogOfWarEngine()
        let report = try GoogleTimelineImporter.importData(Data(json.utf8), fileName: "Records.json", into: engine)
        #expect(report.detectedFormat == .takeoutRecordsJSON)
        #expect(report.importedGroundPoints == 3)
        #expect(report.importedFlights.count == 1)
        #expect(report.importedFlights[0].arrivalCode == "NRT")
        #expect(!report.warnings.isEmpty)
        #expect(engine.isLandmarkUnlocked("taipei-north-gate"))
        #expect(engine.progress.totalDistanceMeters < 5_000)
    }

    @Test("Format 3: Legacy Takeout Semantic Location History JSON parses placeVisit, activitySegment, and FLYING")
    func testSemanticLocationHistoryJSON() throws {
        let json = """
        {
          "timelineObjects": [
            {
              "placeVisit": {
                "location": { "latitudeE7": 250476500, "longitudeE7": 1215111500 },
                "duration": { "startTimestamp": "2026-06-01T09:00:00Z", "endTimestamp": "2026-06-01T09:30:00Z" }
              }
            },
            {
              "activitySegment": {
                "activityType": "WALKING",
                "startLocation": { "latitudeE7": 250476500, "longitudeE7": 1215111500 },
                "endLocation": { "latitudeE7": 250468000, "longitudeE7": 1215103500 },
                "duration": { "startTimestamp": "2026-06-01T09:30:00Z", "endTimestamp": "2026-06-01T09:35:00Z" },
                "waypointPath": {
                  "waypoints": [
                    { "latE7": 250476500, "lngE7": 1215111500 },
                    { "latE7": 250468000, "lngE7": 1215103500 }
                  ]
                }
              }
            },
            {
              "activitySegment": {
                "activityType": "FLYING",
                "startLocation": { "latitudeE7": 250797000, "longitudeE7": 1212342000 },
                "endLocation": { "latitudeE7": 223080000, "longitudeE7": 1139185000 },
                "duration": { "startTimestamp": "2026-06-01T14:00:00Z", "endTimestamp": "2026-06-01T15:50:00Z" }
              }
            }
          ]
        }
        """
        let engine = FogOfWarEngine()
        let report = try GoogleTimelineImporter.importData(Data(json.utf8), fileName: "2026_JUNE.json", into: engine)
        #expect(report.detectedFormat == .semanticHistoryJSON)
        #expect(report.importedGroundPoints == 3)
        #expect(report.importedFlights.count == 1)
        #expect(report.importedFlights[0].departureCode == "TPE")
        #expect(report.importedFlights[0].arrivalCode == "HKG")
        #expect(engine.isLandmarkUnlocked("taipei-north-gate"))
        #expect(engine.isLandmarkUnlocked("futai-street-mansion"))
    }

    @Test("Format 4: Google Timeline KML parses gx:Track, LineString, and Point coordinates cleanly")
    func testKMLImport() throws {
        let kml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <kml xmlns="http://www.opengis.net/kml/2.2" xmlns:gx="http://www.google.com/kml/ext/2.2">
          <Document>
            <Placemark>
              <name>Taipei Walk</name>
              <gx:Track>
                <when>2026-07-01T10:00:00Z</when>
                <gx:coord>121.51115 25.04765 12.0</gx:coord>
                <when>2026-07-01T10:03:00Z</when>
                <gx:coord>121.51035 25.04680 11.5</gx:coord>
              </gx:Track>
            </Placemark>
            <Placemark>
              <name>FLYING</name>
              <TimeSpan><begin>2026-07-01T12:00:00Z</begin></TimeSpan>
              <LineString>
                <coordinates>121.2342,25.0797,0 140.3929,35.7720,0</coordinates>
              </LineString>
            </Placemark>
            <Placemark>
              <name>Bopiliao Visit</name>
              <TimeStamp><when>2026-07-02T09:00:00Z</when></TimeStamp>
              <Point>
                <coordinates>121.50215,25.03685,10</coordinates>
              </Point>
            </Placemark>
          </Document>
        </kml>
        """
        let engine = FogOfWarEngine()
        let report = try GoogleTimelineImporter.importData(Data(kml.utf8), fileName: "history.kml", into: engine)
        #expect(report.detectedFormat == .kml)
        #expect(report.importedGroundPoints == 3)
        #expect(report.importedFlights.count == 1)
        #expect(report.importedFlights[0].departureCode == "TPE")
        #expect(report.importedFlights[0].arrivalCode == "NRT")
        #expect(engine.isLandmarkUnlocked("taipei-north-gate"))
        #expect(engine.isLandmarkUnlocked("bopiliao-historic-block"))
    }
}
