import Foundation

/// A curated historical walking or jogging route for the virtual player simulation.
public struct VirtualRoute: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let description: String
    public let region: String
    public let waypoints: [GeoCoordinate]
    /// Optional elevation (meters above sea level) per waypoint.
    public let waypointAltitudesMeters: [Double]?
    public let estimatedDurationMinutes: Int
    public let isLoop: Bool

    public init(
        id: String,
        name: String,
        subtitle: String,
        description: String,
        region: String,
        waypoints: [GeoCoordinate],
        waypointAltitudesMeters: [Double]? = nil,
        estimatedDurationMinutes: Int,
        isLoop: Bool = false
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.description = description
        self.region = region
        self.waypoints = waypoints
        self.waypointAltitudesMeters = waypointAltitudesMeters
        self.estimatedDurationMinutes = estimatedDurationMinutes
        self.isLoop = isLoop
    }

    /// Total polyline distance along all waypoints in meters.
    public var totalDistanceMeters: Double {
        guard waypoints.count >= 2 else { return 0 }
        var total = 0.0
        for index in 0..<(waypoints.count - 1) {
            total += waypoints[index].distance(to: waypoints[index + 1])
        }
        return total
    }
}

/// Built-in curated routes passing directly through Taiwan's historical landmarks.
public enum VirtualRouteCatalog {
    /// ~4.1 km route connecting 6 Taipei heritage landmarks for rapid multi-unlock demos.
    public static let taipeiHeritageExpress = VirtualRoute(
        id: "taipei-heritage-express",
        name: "臺北府城古蹟巡禮",
        subtitle: "北門 → 撫臺街洋樓 → 總統府 → 小南門 → 剝皮寮 → 自由廣場",
        description: "沿著清代臺北城垣與日治博愛特區街道前進，一次串聯六座跨時代經典古蹟。",
        region: "臺北市",
        waypoints: [
            GeoCoordinate(latitude: 25.04835, longitude: 121.51145), // 北門廣場北側起點
            GeoCoordinate(latitude: 25.04765, longitude: 121.51115), // 臺北府城北門（承恩門）
            GeoCoordinate(latitude: 25.04715, longitude: 121.51065), // 延平南路轉折
            GeoCoordinate(latitude: 25.04680, longitude: 121.51035), // 撫臺街洋樓
            GeoCoordinate(latitude: 25.04450, longitude: 121.51110), // 中華路 / 開封街段
            GeoCoordinate(latitude: 25.04210, longitude: 121.51165), // 重慶南路一段
            GeoCoordinate(latitude: 25.04005, longitude: 121.51195), // 總統府（原臺灣總督府）
            GeoCoordinate(latitude: 25.03790, longitude: 121.51020), // 凱道轉博愛路
            GeoCoordinate(latitude: 25.03575, longitude: 121.50820), // 臺北府城小南門（重熙門）
            GeoCoordinate(latitude: 25.03630, longitude: 121.50510), // 廣州街西行
            GeoCoordinate(latitude: 25.03685, longitude: 121.50215), // 剝皮寮歷史街區
            GeoCoordinate(latitude: 25.03560, longitude: 121.50650), // 返程經廣州街 / 愛國西路
            GeoCoordinate(latitude: 25.03480, longitude: 121.51420), // 愛國西路東行
            GeoCoordinate(latitude: 25.03465, longitude: 121.52180)  // 中正紀念堂暨自由廣場
        ],
        waypointAltitudesMeters: [11.2, 12.6, 13.0, 12.1, 10.5, 11.8, 14.4, 12.9, 13.5, 10.8, 9.4, 11.0, 13.2, 16.5],
        estimatedDurationMinutes: 45,
        isLoop: false
    )

    /// ~1.3 km stroll from North Gate up into historic Dadaocheng & Dihua Street.
    public static let dadaochengWalk = VirtualRoute(
        id: "taipei-dadaocheng-walk",
        name: "北門大稻埕老街漫步",
        subtitle: "北門承恩門 → 塔城街 → 迪化街歷史街區",
        description: "從清代城門走入百年茶葉與南北貨商街，感受十九世紀臺灣開港通商風華。",
        region: "臺北市",
        waypoints: [
            GeoCoordinate(latitude: 25.04765, longitude: 121.51115), // 北門承恩門
            GeoCoordinate(latitude: 25.04990, longitude: 121.51040), // 塔城街北行
            GeoCoordinate(latitude: 25.05250, longitude: 121.50995), // 南京西路圓環旁
            GeoCoordinate(latitude: 25.05420, longitude: 121.50980), // 迪化街南段
            GeoCoordinate(latitude: 25.05580, longitude: 121.50970), // 大稻埕迪化街歷史街區
            GeoCoordinate(latitude: 25.05730, longitude: 121.50945)  // 歸綏街口延續探索
        ],
        waypointAltitudesMeters: [12.6, 11.4, 10.2, 9.8, 10.9, 12.3],
        estimatedDurationMinutes: 18,
        isLoop: false
    )

    /// ~4.5 km historic corridor linking Chihkan Tower and Anping Fort in Tainan.
    public static let tainanAncientCapital = VirtualRoute(
        id: "tainan-ancient-capital",
        name: "府城雙堡古道縱走",
        subtitle: "赤崁樓（普羅民遮城）→ 安平古堡（熱蘭遮城）",
        description: "沿著昔日臺江內海古海岸線向西奔跑，從普羅民遮城跨越至熱蘭遮城。",
        region: "臺南市",
        waypoints: [
            GeoCoordinate(latitude: 22.99748, longitude: 120.20255), // 臺南赤崁樓
            GeoCoordinate(latitude: 22.99850, longitude: 120.19300), // 民族路西行
            GeoCoordinate(latitude: 22.99960, longitude: 120.18150), // 運河沿岸
            GeoCoordinate(latitude: 23.00050, longitude: 120.17000), // 安平路
            GeoCoordinate(latitude: 23.00155, longitude: 120.16065)  // 安平古堡
        ],
        waypointAltitudesMeters: [9.5, 7.2, 5.4, 6.8, 14.2],
        estimatedDurationMinutes: 50,
        isLoop: false
    )

    public static let all: [VirtualRoute] = [
        taipeiHeritageExpress,
        dadaochengWalk,
        tainanAncientCapital
    ]

    public static func route(id: String) -> VirtualRoute? {
        all.first { $0.id == id }
    }
}
