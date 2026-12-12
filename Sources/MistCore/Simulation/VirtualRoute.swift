import Foundation

/// Completion breakdown for a themed walking route against an `ExplorerProgress` snapshot.
public struct ThemedRouteProgress: Sendable, Codable, Hashable, Identifiable {
    public var id: String { routeID }
    public let routeID: String
    public let unlockedCount: Int
    public let totalCount: Int
    public let completionFraction: Double
    public let isCompleted: Bool
    public let remainingLandmarkIDs: [String]

    public init(
        routeID: String,
        unlockedCount: Int,
        totalCount: Int,
        completionFraction: Double,
        isCompleted: Bool,
        remainingLandmarkIDs: [String]
    ) {
        self.routeID = routeID
        self.unlockedCount = unlockedCount
        self.totalCount = totalCount
        self.completionFraction = completionFraction
        self.isCompleted = isCompleted
        self.remainingLandmarkIDs = remainingLandmarkIDs
    }
}

/// A curated historical walking or jogging route for virtual simulation and real-world themed guidance.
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
    public let themeTag: String
    public let difficultyLabel: String
    public let featuredLandmarkIDs: [String]

    /// Alias matching UI / retention naming while preserving `estimatedDurationMinutes`.
    public var estimatedMinutes: Int { estimatedDurationMinutes }

    public init(
        id: String,
        name: String,
        subtitle: String,
        description: String,
        region: String,
        waypoints: [GeoCoordinate],
        waypointAltitudesMeters: [Double]? = nil,
        estimatedDurationMinutes: Int,
        isLoop: Bool = false,
        themeTag: String = "歷史散步",
        difficultyLabel: String = "輕鬆散步",
        featuredLandmarkIDs: [String] = []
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
        self.themeTag = themeTag
        self.difficultyLabel = difficultyLabel
        self.featuredLandmarkIDs = featuredLandmarkIDs
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case subtitle
        case description
        case region
        case waypoints
        case waypointAltitudesMeters
        case estimatedDurationMinutes
        case isLoop
        case themeTag
        case difficultyLabel
        case featuredLandmarkIDs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.subtitle = try container.decode(String.self, forKey: .subtitle)
        self.description = try container.decode(String.self, forKey: .description)
        self.region = try container.decode(String.self, forKey: .region)
        self.waypoints = try container.decode([GeoCoordinate].self, forKey: .waypoints)
        self.waypointAltitudesMeters = try container.decodeIfPresent([Double].self, forKey: .waypointAltitudesMeters)
        self.estimatedDurationMinutes = try container.decode(Int.self, forKey: .estimatedDurationMinutes)
        self.isLoop = try container.decodeIfPresent(Bool.self, forKey: .isLoop) ?? false
        self.themeTag = try container.decodeIfPresent(String.self, forKey: .themeTag) ?? "歷史散步"
        self.difficultyLabel = try container.decodeIfPresent(String.self, forKey: .difficultyLabel) ?? "輕鬆散步"
        self.featuredLandmarkIDs = try container.decodeIfPresent([String].self, forKey: .featuredLandmarkIDs) ?? []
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

    /// Evaluates how many featured landmarks along this themed route have been unlocked in `progress`.
    public func progress(in progress: ExplorerProgress) -> ThemedRouteProgress {
        let remaining = featuredLandmarkIDs.filter { progress.unlockedLandmarks[$0] == nil }
        let total = featuredLandmarkIDs.count
        let unlocked = max(0, total - remaining.count)
        let fraction = total > 0 ? Double(unlocked) / Double(total) : 0.0
        return ThemedRouteProgress(
            routeID: id,
            unlockedCount: unlocked,
            totalCount: total,
            completionFraction: fraction,
            isCompleted: total > 0 && remaining.isEmpty,
            remainingLandmarkIDs: remaining
        )
    }

    public func localizedName(for lang: AppLanguage) -> String { L10n.tr(name, lang: lang) }
    public func localizedSubtitle(for lang: AppLanguage) -> String { L10n.tr(subtitle, lang: lang) }
    public func localizedDescription(for lang: AppLanguage) -> String { L10n.tr(description, lang: lang) }
    public func localizedRegion(for lang: AppLanguage) -> String { L10n.tr(region, lang: lang) }
    public func localizedThemeTag(for lang: AppLanguage) -> String { L10n.tr(themeTag, lang: lang) }
    public func localizedDifficultyLabel(for lang: AppLanguage) -> String { L10n.tr(difficultyLabel, lang: lang) }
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
        isLoop: false,
        themeTag: "城垣與博愛特區",
        difficultyLabel: "中等健行",
        featuredLandmarkIDs: [
            "taipei-north-gate",
            "futai-street-mansion",
            "presidential-office",
            "taipei-little-south-gate",
            "bopiliao-historic-block",
            "chiang-kai-shek-memorial"
        ]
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
        isLoop: false,
        themeTag: "大稻埕茶商街屋",
        difficultyLabel: "輕鬆散步",
        featuredLandmarkIDs: [
            "taipei-north-gate",
            "dadaocheng-dihua"
        ]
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
        isLoop: false,
        themeTag: "大航海臺江雙堡",
        difficultyLabel: "長途縱走",
        featuredLandmarkIDs: [
            "chihkan-tower",
            "anping-fort"
        ]
    )

    /// ~1.6 km riverside heritage walk in Tamsui linking temples, missionary halls, and Fort San Domingo.
    public static let tamsuiRiversideWalk = VirtualRoute(
        id: "tamsui-riverside-walk",
        name: "淡水河岸洋樓夕照",
        subtitle: "福佑宮 → 淡水禮拜堂 → 小白宮 → 牛津學堂 → 紅毛城 → 海關碼頭",
        description: "沿淡水河岸與真理街坡道漫遊滬尾百年港埠，一次走訪清領廟宇、十九世紀傳教洋樓與紅毛城要塞。",
        region: "新北市",
        waypoints: [
            GeoCoordinate(latitude: 25.17012, longitude: 121.43984), // 淡水福佑宮
            GeoCoordinate(latitude: 25.17188, longitude: 121.43841), // 淡水禮拜堂
            GeoCoordinate(latitude: 25.17406, longitude: 121.43619), // 前清淡水關稅務司官邸（小白宮）
            GeoCoordinate(latitude: 25.17594, longitude: 121.43437), // 理學堂大書院（牛津學堂）
            GeoCoordinate(latitude: 25.17545, longitude: 121.43295), // 淡水紅毛城
            GeoCoordinate(latitude: 25.17467, longitude: 121.43185)  // 淡水海關碼頭
        ],
        waypointAltitudesMeters: [4.2, 11.5, 24.0, 29.5, 27.0, 3.8],
        estimatedDurationMinutes: 35,
        isLoop: false,
        themeTag: "河港洋樓與砲臺",
        difficultyLabel: "海岸散步",
        featuredLandmarkIDs: [
            "boch-19850819000041", // 淡水福佑宮
            "boch-19980829000004", // 淡水禮拜堂
            "boch-19970625000001", // 前清淡水關稅務司官邸
            "boch-19850819000045", // 理學堂大書院
            "fort-san-domingo",    // 淡水紅毛城
            "boch-20000627000002"  // 淡水海關碼頭
        ]
    )

    /// ~1.2 km historic temple & market stroll in Bangka (Wanhua), Taipei.
    public static let wanhuaBangkaWalk = VirtualRoute(
        id: "wanhua-bangka-walk",
        name: "萬華艋舺百年寺街",
        subtitle: "剝皮寮 → 新富市場 → 地藏庵 → 龍山寺 → 青山宮 → 清水巖",
        description: "穿梭清代「一府二鹿三艋舺」的古老街廓，串聯傳統街屋、昭和公設市場與三大百年名剎。",
        region: "臺北市",
        waypoints: [
            GeoCoordinate(latitude: 25.03685, longitude: 121.50215), // 剝皮寮歷史街區
            GeoCoordinate(latitude: 25.03602, longitude: 121.50190), // 新富市場
            GeoCoordinate(latitude: 25.03694, longitude: 121.50068), // 艋舺地藏庵
            GeoCoordinate(latitude: 25.03720, longitude: 121.49990), // 艋舺龍山寺
            GeoCoordinate(latitude: 25.04000, longitude: 121.49954), // 艋舺青山宮
            GeoCoordinate(latitude: 25.04032, longitude: 121.50214)  // 艋舺清水巖
        ],
        waypointAltitudesMeters: [9.4, 9.2, 9.6, 9.8, 10.1, 10.4],
        estimatedDurationMinutes: 25,
        isLoop: true,
        themeTag: "艋舺廟宇與古街",
        difficultyLabel: "輕鬆散步",
        featuredLandmarkIDs: [
            "bopiliao-historic-block", // 剝皮寮歷史街區
            "boch-20060705000002",     // 新富市場
            "boch-19850819000018",     // 艋舺地藏庵
            "bangka-lungshan-temple",  // 艋舺龍山寺
            "boch-19850819000016",     // 艋舺青山宮
            "boch-19850819000015"      // 艋舺清水巖
        ]
    )

    public static let all: [VirtualRoute] = [
        taipeiHeritageExpress,
        dadaochengWalk,
        tamsuiRiversideWalk,
        wanhuaBangkaWalk,
        tainanAncientCapital
    ]

    public static func route(id: String) -> VirtualRoute? {
        all.first { $0.id == id }
    }
}
