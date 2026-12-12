import Foundation
import Testing
@testable import MistCore

@Suite("M2 Spatial Index, Scale Performance & BOCH v2 Importer")
struct M2CatalogScaleTests {

    @Test("Bundled LandmarkCatalog exceeds 1,000 sites, preserves 14 featured landmarks, and covers all 22 Taiwan cities")
    func testBundledCatalogScaleAndIntegrity() {
        let all = LandmarkCatalog.all
        #expect(all.count >= 1_000)

        let featured = all.filter { $0.contentTier == .featured }
        #expect(featured.count == 14)

        let uniqueIDs = Set(all.map(\.id))
        #expect(uniqueIDs.count == all.count)

        for landmark in all {
            #expect((-90.0...90.0).contains(landmark.coordinate.latitude))
            #expect((-180.0...180.0).contains(landmark.coordinate.longitude))
            #expect(!landmark.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!landmark.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        let taiwanCities = Set(all.filter { $0.country == "臺灣" }.map(\.city))
        for city in ExplorerProgress.taiwan22Cities {
            #expect(taiwanCities.contains(city))
        }
    }

    @Test("Taipei major urban hubs each have unlockable heritage landmarks within 1 km")
    func testTaipeiWalkabilityWithinOneKilometer() {
        let index = LandmarkSpatialIndex.catalog
        let taipeiHubs: [(String, GeoCoordinate)] = [
            ("台北車站", GeoCoordinate(latitude: 25.0478, longitude: 121.5170)),
            ("大安森林公園", GeoCoordinate(latitude: 25.0297, longitude: 121.5363)),
            ("松山文創園區", GeoCoordinate(latitude: 25.0439, longitude: 121.5606)),
            ("士林", GeoCoordinate(latitude: 25.0935, longitude: 121.5256)),
            ("萬華", GeoCoordinate(latitude: 25.0338, longitude: 121.4998)),
            ("中山", GeoCoordinate(latitude: 25.0527, longitude: 121.5204))
        ]

        for (_, coord) in taipeiHubs {
            let nearby = index.landmarks(withinMeters: 1_000.0, of: coord)
            #expect(!nearby.isEmpty)
        }
    }

    @Test("LandmarkSpatialIndex matches linear scan 100% across bundled 2,300+ landmarks and handles antimeridian")
    func testSpatialIndexEquivalenceAndScale() {
        var combined = LandmarkCatalog.all
        // Antimeridian test landmark at +179.9995
        combined.append(
            HistoricalLandmark(
                id: "antimeridian-edge",
                name: "換日線史蹟",
                subtitle: "邊界測試",
                era: .worldWonders,
                contentTier: .standard,
                coordinate: GeoCoordinate(latitude: 10.0, longitude: 179.9995),
                unlockRadiusMeters: 150.0,
                region: "太平洋",
                city: "太平洋",
                yearBuilt: "1900年",
                summary: "跨換日線驗證",
                certificateTitle: "邊界認證",
                badgeIconName: "globe"
            )
        )

        let index = LandmarkSpatialIndex(landmarks: combined)

        var probes: [GeoCoordinate] = [
            GeoCoordinate(latitude: 25.0478, longitude: 121.5110),
            GeoCoordinate(latitude: 22.9974, longitude: 120.2025),
            GeoCoordinate(latitude: 24.1368, longitude: 120.6850),
            GeoCoordinate(latitude: 10.0, longitude: -179.9996) // Across antimeridian (< 100m from +179.9995)
        ]
        for step in 0..<40 {
            probes.append(GeoCoordinate(latitude: 22.0 + Double(step) * 0.1, longitude: 120.1 + Double(step % 15) * 0.11))
        }

        for probe in probes {
            let linearIDs = Set(
                combined
                    .filter { probe.distance(to: $0.coordinate) <= $0.unlockRadiusMeters }
                    .map(\.id)
            )
            let indexedIDs = Set(index.landmarksContaining(probe).map(\.id))
            #expect(indexedIDs == linearIDs)
        }

        // Verify FogOfWarEngine & RegionExplorationSummary run smoothly at full 2,300+ catalog scale.
        let engine = FogOfWarEngine(landmarks: combined)
        let start = Date(timeIntervalSince1970: 1_770_000_000)
        for step in 0..<200 {
            let coord = GeoCoordinate(latitude: 25.0470 + Double(step) * 0.0001, longitude: 121.5105 + Double(step) * 0.0001)
            engine.processLocation(coord, timestamp: start.addingTimeInterval(Double(step) * 2.0))
        }
        let snapshot = engine.progress
        #expect(snapshot.exploredCellCount > 0)
        #expect(!snapshot.unlockedLandmarks.isEmpty)

        let regionReport = RegionExplorationSummary.summarize(progress: snapshot, landmarks: combined)
        #expect(regionReport.global.totalLandmarkCount == combined.count)
    }

    @Test("OpenDataLandmarkImporter parses real BOCH v2 addresses array, pastHistory years, and Taiwan bounds")
    func testBOCHv2ImporterFeatures() throws {
        let bochJSON = """
        [
          {
            "caseId": "19980430000001",
            "caseName": "嘉義仁武宮",
            "assetsClassifyName": "縣(市)定古蹟",
            "assetsTypes": [{ "code": "A2", "name": "寺廟" }],
            "addresses": [{ "itemNo": 1, "cityName": "嘉義市", "distName": "東區", "address": "北榮街54號" }],
            "pastHistory": "創建於1701年（清康熙40年），主祀保生大帝。",
            "registerReason": "具歷史文化價值。",
            "longitude": "120.4519",
            "latitude": "23.4805"
          },
          {
            "caseId": "20030214000001",
            "caseName": "原嘉義酒廠",
            "assetsTypes": [{ "code": "A16", "name": "產業" }],
            "addresses": [{ "itemNo": 1, "cityName": "嘉義市", "distName": "西區", "address": "中山路616號" }],
            "pastHistory": "<p>原為日治時期1916年（大正5年）創辦的大正製酒株式會社。</p>&nbsp;",
            "longitude": 120.4408,
            "latitude": 23.4791
          },
          {
            "caseId": "20030214000001",
            "caseName": "重複ID測試",
            "latitude": 23.4791,
            "longitude": 120.4408
          },
          {
            "caseId": "out-of-bounds",
            "caseName": "東京測試點",
            "latitude": 35.6762,
            "longitude": 139.6503
          }
        ]
        """

        let imported = try OpenDataLandmarkImporter.importLandmarks(from: bochJSON, taiwanBoundsOnly: true)
        #expect(imported.count == 2)

        let temple = imported[0]
        #expect(temple.id == "19980430000001")
        #expect(temple.city == "嘉義市")
        #expect(temple.region == "嘉義市東區")
        #expect(temple.address == "嘉義市東區北榮街54號")
        #expect(temple.category == "縣(市)定古蹟")
        #expect(temple.yearBuiltNumeric == 1701)
        #expect(temple.era == .mingQing)

        let winery = imported[1]
        #expect(winery.city == "嘉義市")
        #expect(winery.category == "歷史建築")
        #expect(winery.yearBuiltNumeric == 1916)
        #expect(winery.era == .japaneseEra)
        #expect(!winery.summary.contains("<p>"))
        #expect(!winery.summary.contains("&nbsp;"))
    }
}
