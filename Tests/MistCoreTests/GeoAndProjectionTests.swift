import Foundation
import Testing
@testable import MistCore

@Suite("GeoCoordinate and WebMercatorProjection")
struct GeoAndProjectionTests {
    @Test("Haversine distance between Taipei North Gate and Futai Mansion is accurate")
    func haversineAccuracy() {
        let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate")!.coordinate
        let futai = LandmarkCatalog.landmark(id: "futai-street-mansion")!.coordinate
        let distance = northGate.distance(to: futai)
        // Roughly 124 meters between North Gate and Futai Street Mansion
        #expect(distance > 100 && distance < 150)

        let zeroDistance = northGate.distance(to: northGate)
        #expect(zeroDistance == 0)
    }

    @Test("Web Mercator normalized round-trip matches original coordinate")
    func webMercatorRoundTrip() {
        let samples = [
            GeoCoordinate(latitude: 25.04765, longitude: 121.51115), // Taipei
            GeoCoordinate(latitude: 41.89021, longitude: 12.49223),  // Rome
            GeoCoordinate(latitude: -13.16314, longitude: -72.54496) // Machu Picchu
        ]

        for coord in samples {
            let norm = WebMercatorProjection.normalizedPoint(for: coord)
            #expect(norm.x >= 0 && norm.x < 1)
            #expect(norm.y >= 0 && norm.y < 1)

            let roundTripped = WebMercatorProjection.coordinate(fromNormalizedX: norm.x, y: norm.y)
            #expect(abs(roundTripped.latitude - coord.latitude) < 1e-9)
            #expect(abs(roundTripped.longitude - coord.longitude) < 1e-9)
        }
    }

    @Test("Default zoom 21 produces 15-25 meter grid cells in Taiwan")
    func gridResolutionInRange() {
        let taipeiSide = WebMercatorProjection.cellSideMeters(atLatitude: 25.04765, zoom: 21)
        #expect(taipeiSide >= 15.0 && taipeiSide <= 25.0)

        let centerCoord = GeoCoordinate(latitude: 25.04765, longitude: 121.51115)
        let key = WebMercatorProjection.tileKey(for: centerCoord, zoom: 21)
        #expect(key.boundingBox.contains(centerCoord))
    }

    @Test("All built-in landmarks and medals have valid unique metadata")
    func catalogIntegrity() {
        #expect(LandmarkCatalog.all.count >= 1_000)
        #expect(LandmarkCatalog.loadBundled().count == LandmarkCatalog.all.count)
        let landmarkIDs = Set(LandmarkCatalog.all.map(\.id))
        #expect(landmarkIDs.count == LandmarkCatalog.all.count)

        let featured = LandmarkCatalog.all.filter { $0.contentTier == .featured }
        #expect(featured.count >= 14)  // 內容後台會持續新增精選故事

        for landmark in LandmarkCatalog.all {
            #expect(!landmark.name.isEmpty)
            #expect(!landmark.summary.isEmpty)
            #expect(!landmark.fullStory.isEmpty)
            #expect(!landmark.city.isEmpty)
            #expect(landmark.unlockRadiusMeters >= 30)
            if landmark.contentTier == .featured {
                #expect(landmark.hasFullStory)
                #expect(!landmark.architecturalHighlights.isEmpty)
            }
        }

        let medalIDs = Set(MedalCatalog.all.map(\.id))
        #expect(medalIDs.count == MedalCatalog.all.count)
    }
}
