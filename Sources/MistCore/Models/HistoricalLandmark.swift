import Foundation

/// Distinguishes full museum-grade featured stories from concise open-data standard listings.
public enum LandmarkContentTier: String, Sendable, Codable, Hashable, CaseIterable {
    case featured
    case standard

    public var displayName: String {
        switch self {
        case .featured: return "典藏精選"
        case .standard: return "史蹟登錄"
        }
    }
}

/// A discoverable real-world historical site with rich editorial storytelling or verified open-data metadata.
public struct HistoricalLandmark: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let era: HistoricalEra
    public let contentTier: LandmarkContentTier
    public let coordinate: GeoCoordinate
    public let unlockRadiusMeters: Double
    public let region: String
    public let city: String
    public let country: String
    public let continent: String
    public let address: String?
    public let category: String?
    public let yearBuilt: String
    public let yearBuiltNumeric: Int?
    public let sourceAttribution: String?
    public let summary: String
    public let fullStoryText: String?
    public let architecturalHighlights: [String]
    public let funFactText: String?
    public let certificateTitle: String
    public let badgeIconName: String

    /// Backward-compatible non-optional story string (falls back to `summary` for `.standard` entries).
    public var fullStory: String {
        if let fullStoryText, !fullStoryText.isEmpty {
            return fullStoryText
        }
        return summary
    }

    /// Backward-compatible non-optional fun fact string (empty when omitted on `.standard` entries).
    public var funFact: String {
        funFactText ?? ""
    }

    public var hasFullStory: Bool {
        !(fullStoryText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasFunFact: Bool {
        !(funFactText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        id: String,
        name: String,
        subtitle: String,
        era: HistoricalEra,
        contentTier: LandmarkContentTier = .featured,
        coordinate: GeoCoordinate,
        unlockRadiusMeters: Double,
        region: String,
        city: String? = nil,
        country: String = "臺灣",
        continent: String = "亞洲",
        address: String? = nil,
        category: String? = nil,
        yearBuilt: String,
        yearBuiltNumeric: Int? = nil,
        sourceAttribution: String? = nil,
        summary: String,
        fullStory: String? = nil,
        architecturalHighlights: [String] = [],
        funFact: String? = nil,
        certificateTitle: String,
        badgeIconName: String
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.era = era
        self.contentTier = contentTier
        self.coordinate = coordinate
        self.unlockRadiusMeters = unlockRadiusMeters
        self.region = region
        self.city = city ?? Self.inferCity(from: region)
        self.country = country
        self.continent = continent
        self.address = address
        self.category = category
        self.yearBuilt = yearBuilt
        self.yearBuiltNumeric = yearBuiltNumeric
        self.sourceAttribution = sourceAttribution
        self.summary = summary
        self.fullStoryText = fullStory
        self.architecturalHighlights = architecturalHighlights
        self.funFactText = funFact
        self.certificateTitle = certificateTitle
        self.badgeIconName = badgeIconName
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case subtitle
        case era
        case contentTier
        case coordinate
        case unlockRadiusMeters
        case region
        case city
        case country
        case continent
        case address
        case category
        case yearBuilt
        case yearBuiltNumeric
        case sourceAttribution
        case summary
        case fullStory
        case architecturalHighlights
        case funFact
        case certificateTitle
        case badgeIconName
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.subtitle = try container.decode(String.self, forKey: .subtitle)
        self.era = try container.decode(HistoricalEra.self, forKey: .era)
        self.contentTier = try container.decodeIfPresent(LandmarkContentTier.self, forKey: .contentTier) ?? .featured
        self.coordinate = try container.decode(GeoCoordinate.self, forKey: .coordinate)
        self.unlockRadiusMeters = try container.decode(Double.self, forKey: .unlockRadiusMeters)
        let decodedRegion = try container.decode(String.self, forKey: .region)
        self.region = decodedRegion
        self.city = try container.decodeIfPresent(String.self, forKey: .city) ?? Self.inferCity(from: decodedRegion)
        self.country = try container.decodeIfPresent(String.self, forKey: .country) ?? "臺灣"
        self.continent = try container.decodeIfPresent(String.self, forKey: .continent) ?? "亞洲"
        self.address = try container.decodeIfPresent(String.self, forKey: .address)
        self.category = try container.decodeIfPresent(String.self, forKey: .category)
        self.yearBuilt = try container.decode(String.self, forKey: .yearBuilt)
        self.yearBuiltNumeric = try container.decodeIfPresent(Int.self, forKey: .yearBuiltNumeric)
        self.sourceAttribution = try container.decodeIfPresent(String.self, forKey: .sourceAttribution)
        self.summary = try container.decode(String.self, forKey: .summary)
        self.fullStoryText = try container.decodeIfPresent(String.self, forKey: .fullStory)
        self.architecturalHighlights = try container.decodeIfPresent([String].self, forKey: .architecturalHighlights) ?? []
        self.funFactText = try container.decodeIfPresent(String.self, forKey: .funFact)
        self.certificateTitle = try container.decode(String.self, forKey: .certificateTitle)
        self.badgeIconName = try container.decode(String.self, forKey: .badgeIconName)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(subtitle, forKey: .subtitle)
        try container.encode(era, forKey: .era)
        try container.encode(contentTier, forKey: .contentTier)
        try container.encode(coordinate, forKey: .coordinate)
        try container.encode(unlockRadiusMeters, forKey: .unlockRadiusMeters)
        try container.encode(region, forKey: .region)
        try container.encode(city, forKey: .city)
        try container.encode(country, forKey: .country)
        try container.encode(continent, forKey: .continent)
        try container.encodeIfPresent(address, forKey: .address)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encode(yearBuilt, forKey: .yearBuilt)
        try container.encodeIfPresent(yearBuiltNumeric, forKey: .yearBuiltNumeric)
        try container.encodeIfPresent(sourceAttribution, forKey: .sourceAttribution)
        try container.encode(summary, forKey: .summary)
        try container.encodeIfPresent(fullStoryText, forKey: .fullStory)
        try container.encode(architecturalHighlights, forKey: .architecturalHighlights)
        try container.encodeIfPresent(funFactText, forKey: .funFact)
        try container.encode(certificateTitle, forKey: .certificateTitle)
        try container.encode(badgeIconName, forKey: .badgeIconName)
    }

    private static func inferCity(from region: String) -> String {
        let prefixes = [
            "臺北市", "台北市", "新北市", "基隆市", "桃園市", "新竹市", "新竹縣",
            "苗栗縣", "臺中市", "台中市", "彰化縣", "南投縣", "雲林縣", "嘉義市",
            "嘉義縣", "臺南市", "台南市", "高雄市", "屏東縣", "宜蘭縣", "花蓮縣",
            "臺東縣", "台東縣", "澎湖縣", "金門縣", "連江縣"
        ]
        for prefix in prefixes where region.hasPrefix(prefix) {
            return prefix.replacingOccurrences(of: "台", with: "臺")
        }
        return region
    }
}

/// Curated catalog of built-in historical landmarks across Taiwan and the world.
public enum LandmarkCatalog {
    /// Loads the bundled `landmarks.json` database. Checks `bundle` (if provided), `Bundle.main`,
    /// and SwiftPM `Bundle.module`, falling back to `featuredFallback` if no JSON resource is bundled.
    public static func loadBundled(from bundle: Bundle? = nil) -> [HistoricalLandmark] {
        var candidates: [Bundle] = []
        if let bundle {
            candidates.append(bundle)
        }
        candidates.append(Bundle.main)
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif

        for candidate in candidates {
            if let url = candidate.url(forResource: "landmarks", withExtension: "json")
                ?? candidate.url(forResource: "landmarks", withExtension: "json", subdirectory: "Resources"),
               let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([HistoricalLandmark].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
        }
        return featuredFallback
    }

    /// Complete built-in landmark list loaded from `Resources/landmarks.json`.
    public static let all: [HistoricalLandmark] = loadBundled()

    public static func landmark(id: String) -> HistoricalLandmark? {
        all.first { $0.id == id }
    }

    public static func landmarks(in era: HistoricalEra) -> [HistoricalLandmark] {
        all.filter { $0.era == era }
    }

    /// Minimal built-in fallback preserving the 14 featured landmarks if bundle resources are unavailable.
    public static let featuredFallback: [HistoricalLandmark] = [
        HistoricalLandmark(
            id: "taipei-north-gate",
            name: "臺北府城北門（承恩門）",
            subtitle: "清代臺北府城唯一保留原貌的城門",
            era: .mingQing,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.04765, longitude: 121.51115),
            unlockRadiusMeters: 70,
            region: "臺北市中正區",
            city: "臺北市",
            address: "臺北市中正區忠孝西路一段與延平南路交口",
            category: "國定古蹟",
            yearBuilt: "1884年（清光緒十年）",
            yearBuiltNumeric: 1884,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "清代臺北府城五大城門之一，面朝大稻埕與北方，見證清末建城、日治拆城牆與當代高架橋拆除重現天日的歷史轉折。",
            fullStory: "臺北府城於清光緒十年（1884年）完工，共有五座城門，其中北門正式名稱為「承恩門」，取「承接天恩」之意，也是官員迎詔、商旅往返大稻埕與城內的必經門戶。日治時期實施市區改正拆除城牆與西門，北門因保存價值與位置格局得以留存；然而1970年代末期忠孝橋引道興建，使北門曾被水泥高架包圍近四十年。2016年忠孝橋引道拆除後，承恩門重見天日，成為臺北西區門戶計畫中最具象徵意義的歷史地標。",
            architecturalHighlights: [
                "閩南傳統單檐歇山式屋頂與雙層防禦碉堡式城樓結構",
                "臺北府城唯一完整保留清代原貌、未經日式改建的城門",
                "城牆採用來自大直與內湖的安山岩及唭哩岸石交丁砌築"
            ],
            funFact: "北門外原本還有一座方形「甕城」，城門上方曾嵌有「巖疆鎖鑰」橫額，如今甕城雖已拆除，橫額則移置於二二八和平公園保存。",
            certificateTitle: "承恩門古城踏查認證",
            badgeIconName: "building.columns.fill"
        ),
        HistoricalLandmark(
            id: "futai-street-mansion",
            name: "撫臺街洋樓",
            subtitle: "臺北城內少數倖存的日治初期石木混合洋樓",
            era: .japaneseEra,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.04680, longitude: 121.51035),
            unlockRadiusMeters: 60,
            region: "臺北市中正區",
            city: "臺北市",
            category: "直轄市定古蹟",
            yearBuilt: "1910年（明治四十三年）",
            yearBuiltNumeric: 1910,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "鄰近北門的歐風街屋洋樓，以厚實唭哩岸石一樓與馬薩式斜屋頂著稱，曾作為營造商社與新聞社據點。",
            fullStory: "撫臺街洋樓建於1910年，最初由日本著名的土木營造商「高石組」興建作為辦公室與商行，隨後亦曾為《台灣日日新報》相關印刷與酒類商會使用。戰後一度作為《人民導報》社址，之後改作警備總部宿舍而幸運逃過大規模都更拆除。整棟建築融合歐洲仿文藝復興語彙與臺灣在地石材工藝，與咫尺之遙的清代北門形成跨時代對話。",
            architecturalHighlights: [
                "一樓使用臺北城牆拆下的唭哩岸石打造拱廊騎樓",
                "二樓為木造結構配以急斜的法式馬薩式（Mansard）屋頂",
                "屋頂開有三個老虎窗與精巧牛眼窗，兼具採光與通風"
            ],
            funFact: "因為屋頂造型宛如日本武士頭盔，老臺北人與研究者常暱稱它為「戴頭盔的石頭屋」。",
            certificateTitle: "撫臺街洋樓建築巡禮認證",
            badgeIconName: "building.2.fill"
        ),
        HistoricalLandmark(
            id: "dadaocheng-dihua",
            name: "大稻埕迪化街歷史街區",
            subtitle: "十九世紀末臺灣茶葉與南北貨的黃金商貿動脈",
            era: .mingQing,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.05580, longitude: 121.50970),
            unlockRadiusMeters: 90,
            region: "臺北市大同區",
            city: "臺北市",
            category: "歷史風貌特定專用區",
            yearBuilt: "1851年（清咸豐元年）起發展",
            yearBuiltNumeric: 1851,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "淡水開港後躍升為北臺灣最繁華的商業街區，匯聚閩南街屋、巴洛克牌樓與百年中藥茶行。",
            fullStory: "1853年「頂下郊拚」後，同安人遷居大稻埕並興建街肆；1860年代淡水開港通商，烏龍茶與樟腦從大稻埕碼頭外銷歐美，造就「Formosa Tea」享譽國際的盛世。迪化街（昔稱南街、中街、中北街）保留了狹長型「三進」街屋格局——前店後宅、中間以天井採光通風。百年來歷經清代商行、日治紅磚巴洛克立面改建，至今仍是臺北最具活力的傳統年貨與文創歷史走廊。",
            architecturalHighlights: [
                "保存完整的閩南式店屋、洋樓式與仿巴洛克式立面山牆",
                "深長街屋內部保留第一進店面、天井與後方倉庫格局",
                "洗石子浮雕常見鳳梨、葡萄與花草等象徵吉祥富貴的紋飾"
            ],
            funFact: "迪化街最早的第一間街屋「林五湖本館」建於1851年，比臺北建府還早了三十多年。",
            certificateTitle: "大稻埕商脈行腳認證",
            badgeIconName: "storefront.fill"
        ),
        HistoricalLandmark(
            id: "presidential-office",
            name: "總統府（原臺灣總督府）",
            subtitle: "百年紅磚塔樓見證臺灣最高權力核心更迭",
            era: .japaneseEra,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.04005, longitude: 121.51195),
            unlockRadiusMeters: 95,
            region: "臺北市中正區",
            city: "臺北市",
            category: "國定古蹟",
            yearBuilt: "1919年（大正八年）",
            yearBuiltNumeric: 1919,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "由長野宇平治與森山松之助設計的辰野式紅磚巨構，高聳的六十公尺中央塔樓是臺北天際線百年的地標。",
            fullStory: "1906年總督府公開徵選建築設計圖，經評選後由長野宇平治的方案獲選，並由森山松之助主導細部修改與監造，歷時七年於1919年落成。建物平面呈「日」字形，兼顧採光通風與防震耐重，曾是當時全臺最高建築。二戰末期1945年臺北大空襲中正面與左翼受創嚴重，戰後修復並自1950年起作為中華民國總統府，繼續見證臺灣民主化與現代政治歷程。",
            architecturalHighlights: [
                "紅磚與白色水平飾帶交錯的「辰野金吾風格」典範",
                "平面呈對稱「日」字形，中央高塔達六十公尺",
                "外牆採用精製紅磚與花崗岩基座，柱頭與拱圈雕工繁複"
            ],
            funFact: "在1930年代以前，總督府中央塔樓幾乎沒有高樓能與之比肩，當年搭火車進入臺北盆地遠遠就能望見它。",
            certificateTitle: "博愛特區百年塔樓認證",
            badgeIconName: "building.columns.fill"
        ),
        HistoricalLandmark(
            id: "taipei-little-south-gate",
            name: "臺北府城小南門（重熙門）",
            subtitle: "唯一採用華北廊柱式樓閣的臺北古城門",
            era: .mingQing,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.03575, longitude: 121.50820),
            unlockRadiusMeters: 70,
            region: "臺北市中正區",
            city: "臺北市",
            category: "國定古蹟",
            yearBuilt: "1884年（清光緒十年）",
            yearBuiltNumeric: 1884,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "由板橋林本源家族捐資興建，原為方便城內與板橋、艋舺往來而設，建築形制與其他四門截然不同。",
            fullStory: "小南門正式名稱為「重熙門」，有「盛世興隆、光輝重重」之意。清末建城時，主要負責連結臺北城與西南側艋舺及板橋地區，相傳是由富商板橋林家主導捐建，以便家族與商隊出入城垣。不同於北門封閉厚實的碉堡式城樓，小南門原始設計即為優雅通透的廊柱式閣樓；1966年政府以「整頓市容」為由進行大規模改建，將屋頂改為北方宮殿式琉璃瓦樓閣，呈現獨特的歷史層疊樣貌。",
            architecturalHighlights: [
                "五座城門中唯一的雙層開放式廊柱樓閣造型",
                "城座保留清代條石砌築拱門與「重熙門」石額",
                "1966年改建後的黃色琉璃瓦歇山重檐屋頂"
            ],
            funFact: "因為城門偏小又面對板橋方向，當時民間曾將它稱為「林家便門」，是最富商賈傳奇色彩的城門。",
            certificateTitle: "重熙門古城踏印認證",
            badgeIconName: "door.french.open"
        ),
        HistoricalLandmark(
            id: "bopiliao-historic-block",
            name: "剝皮寮歷史街區",
            subtitle: "艋舺清代古道與紅磚亭仔腳的活態街廓",
            era: .mingQing,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.03685, longitude: 121.50215),
            unlockRadiusMeters: 80,
            region: "臺北市萬華區",
            city: "臺北市",
            category: "歷史建築",
            yearBuilt: "清乾隆年間成形",
            yearBuiltNumeric: 1790,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "緊鄰龍山寺與老松國小，完整保留清代巷弄尺度、閩南紅磚拱廊與日治牌樓厝，是臺北罕見的整體保存街區。",
            fullStory: "「剝皮寮」一詞起源眾說紛紜，較可信的說法與清代福州杉木運抵艋舺後在此「剝去樹皮」加工，或「北皮寮街」音轉有關。日治時期因都市計畫將此地劃為老松國小預定地而禁止改建，意外凍結了長達百年的城市開發，使清代的斜向古街、紅磚拱圈騎樓、土埆牆與日治時期的洗石子街屋得以完整留存至今。近年修復活化後，成為結合文化展演與電影取景的經典場域。",
            architecturalHighlights: [
                "清代「不見天」狹窄街巷空間與傳統木構店屋",
                "日治時期改建的紅磚圓拱騎樓（亭仔腳）連續立面",
                "完整保存早期醫館、茶室、旅社與活版印刷行空間痕跡"
            ],
            funFact: "由於長期被劃為學校預定地不能拆建，剝皮寮成為全臺少見「同時留有清代街道線型與日治立面」的時光膠囊。",
            certificateTitle: "艋舺剝皮寮古街認證",
            badgeIconName: "house.and.flag.fill"
        ),
        HistoricalLandmark(
            id: "chiang-kai-shek-memorial",
            name: "中正紀念堂暨自由廣場",
            subtitle: "藍瓦白牆的現代紀念性宮殿建築群",
            era: .modernHeritage,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.03465, longitude: 121.52180),
            unlockRadiusMeters: 100,
            region: "臺北市中正區",
            city: "臺北市",
            category: "國定古蹟",
            yearBuilt: "1980年落成",
            yearBuiltNumeric: 1980,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "融合中國傳統宮殿比例與現代鋼筋混凝土結構，與國家兩廳院共同構成臺灣民主集會與藝文地標。",
            fullStory: "由建築師楊卓成設計，1976年動工、1980年落成。主體建築以白大理石牆面搭配寶藍色八角形琉璃瓦攢尖頂，象徵「青天白日」，八十九級花崗岩階梯直通正堂。園區內同時矗立國家戲劇院與國家音樂廳，2007年牌樓更名為「自由廣場」後，這裡從單純的紀念空間轉化為市民散步、藝術演出與臺灣公民社會發聲的公共廣場。",
            architecturalHighlights: [
                "八角形攢尖頂象徵忠孝仁愛信義和平「八德」",
                "高七十公尺的巨型鋼筋混凝土跨距紀念殿堂",
                "五間六柱十一樓的宏偉白色大理石牌樓與對稱兩廳院"
            ],
            funFact: "主堂屋頂使用的藍色琉璃瓦超過二十萬片，在陽光下會隨角度呈現深淺不一的寶藍光澤。",
            certificateTitle: "自由廣場現代史蹟認證",
            badgeIconName: "building.columns"
        ),
        HistoricalLandmark(
            id: "fort-san-domingo",
            name: "淡水紅毛城",
            subtitle: "歷經西班牙、荷蘭、明鄭、清朝與英國的百年堡壘",
            era: .dutchAndSpanish,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 25.17545, longitude: 121.43295),
            unlockRadiusMeters: 85,
            region: "新北市淡水區",
            city: "新北市",
            category: "國定古蹟",
            yearBuilt: "1628年／1644年重建",
            yearBuiltNumeric: 1628,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "矗立於淡水河口山丘的紅磚方堡，曾懸掛九個不同政權或國家的旗幟，是臺灣大航海時代最具代表性的海防遺產。",
            fullStory: "1628年西班牙人於淡水興建木石結構的「聖多明哥城」；1642年荷蘭人北上驅逐西班牙人後，於1644年以石塊與紅磚重建更為堅固的「安東尼堡」，因漢人稱荷蘭人為紅毛，遂得名「紅毛城」。隨後歷經明鄭駐軍、清廷設水師防務，1867年起英國租借並於旁增建紅磚維多利亞式英國領事官邸。直到1980年正式歸還中華民國，超過三百九十年的風雲變幻皆濃縮於這座俯瞰觀音山與淡水夕照的山城之中。",
            architecturalHighlights: [
                "主堡牆厚逾一公尺九，採防砲擊的雙層磚石構造與圓拱穹窿",
                "主堡旁1891年建成的英國領事官邸紅磚迴廊與「VR」磚雕",
                "居高臨下扼守淡水河口與關渡門戶的戰略視野"
            ],
            funFact: "園區內的英國領事官邸一樓迴廊地上還留有清代「南門」與「VR 1891」磚雕，是維多利亞女王時代的印記。",
            certificateTitle: "淡水紅毛城海疆踏查認證",
            badgeIconName: "shield.lefthalf.filled"
        ),
        HistoricalLandmark(
            id: "chihkan-tower",
            name: "臺南赤崁樓（普羅民遮城）",
            subtitle: "荷蘭東印度公司行政中心與清代文教樓閣的歷史層積",
            era: .dutchAndSpanish,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 22.99748, longitude: 120.20255),
            unlockRadiusMeters: 80,
            region: "臺南市中西區",
            city: "臺南市",
            category: "國定古蹟",
            yearBuilt: "1653年（荷治時期）",
            yearBuiltNumeric: 1653,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "由荷蘭人修築的普羅民遮城演變而來，在十七世紀遺址磚基上矗立清代海神廟與文昌閣，見證府城三百餘年興衰。",
            fullStory: "1652年郭懷一事件後，荷蘭人為強化臺江內海東岸統治，於1653年動工興建「普羅民遮城」（Fort Provintia），漢人稱之為赤崁樓或番仔樓。1661年鄭成功登陸臺南後率先攻下此城作為承天府治所。歷經清代地震傾圮與十九世紀重建，在荷式紅磚稜堡基座上先後築起海神廟、文昌閣與蓬壺書院，庭院前並陳列乾隆御製平定林爽文事件九座贔屭石碑，是全臺罕見的多文化建築地層。",
            architecturalHighlights: [
                "荷蘭時期糯米、糖水與牡蠣殼灰黏合的三合土稜堡遺跡",
                "清代重檐歇山式海神廟與雙層八角翼頂的文昌閣",
                "九座贔屭馱負的清乾隆滿漢文御碑"
            ],
            funFact: "庭院中共有九座贔屭碑，但當初運送時有一座贔屭不幸落海，百餘年後才在高雄漁港撈起，現安置於嘉義公園。",
            certificateTitle: "赤崁普羅民遮史蹟認證",
            badgeIconName: "building.fill"
        ),
        HistoricalLandmark(
            id: "anping-fort",
            name: "安平古堡（熱蘭遮城）",
            subtitle: "臺灣建城歷史的起點——大員港灣的熱蘭遮要塞",
            era: .dutchAndSpanish,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 23.00155, longitude: 120.16065),
            unlockRadiusMeters: 90,
            region: "臺南市安平區",
            city: "臺南市",
            category: "國定古蹟",
            yearBuilt: "1624年（荷治時期）",
            yearBuiltNumeric: 1624,
            sourceAttribution: "參考文化部國家文化資產網開放資料架構",
            summary: "荷蘭東印度公司於大員沙洲構築的貿易堡壘，臺灣「Taiwan」之名由此發端，也是鄭成功收復臺灣的最後戰場。",
            fullStory: "1624年荷蘭人進駐大員（今安平），在沙洲上築起奧蘭治城，後擴建為磚石稜堡「熱蘭遮城」（Fort Zeelandia），成為東亞海上絲路的重要轉運樞紐，中國生絲、日本白銀與歐洲香料在此交匯。1662年鄭成功圍城九個月，迫使荷蘭長官揆一簽約撤離，並將此城改稱「安平鎮」，成為鄭氏三世王城。現今除了可見老榕樹盤根的荷蘭殘蹟外牆，日治時期興建的紅磚階梯與白色瞭望台更是遊客登高眺望安平港的標誌。",
            architecturalHighlights: [
                "保存於外城南側長約七十公尺的十七世紀荷蘭原牆殘蹟",
                "壁面上可見用於防止牆體外傾的「壁鎖」（鐵剪刀）構件",
                "日治時期修築的三層紅磚平台與白色展望高塔"
            ],
            funFact: "殘蹟外牆上的鐵件「壁鎖」常被誤認為鄭成功時期的兵器，其實是荷蘭建築用來固定樑木與磚牆的結構鐵件。",
            certificateTitle: "熱蘭遮城大員開拓認證",
            badgeIconName: "binoculars.fill"
        ),
        HistoricalLandmark(
            id: "roman-colosseum",
            name: "羅馬競技場",
            subtitle: "帝國榮光與拱券工程巔峰的永恆圓形劇場",
            era: .worldWonders,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 41.89021, longitude: 12.49223),
            unlockRadiusMeters: 120,
            region: "義大利羅馬",
            city: "羅馬",
            country: "義大利",
            continent: "歐洲",
            category: "UNESCO 世界遺產",
            yearBuilt: "西元72–80年",
            yearBuiltNumeric: 80,
            sourceAttribution: "UNESCO 世界遺產名錄",
            summary: "古羅馬弗拉維王朝建造的巨型橢圓形角鬥場，可容納五萬名觀眾，象徵羅馬混凝土與拱門建築技術的極致。",
            fullStory: "由韋斯巴薌皇帝於西元72年動工、提圖斯皇帝於西元80年揭幕，羅馬競技場（Colosseum / 弗拉維圓形劇場）耗時八年完成。其外牆高四十八公尺，四層立面分別運用多立克、愛奧尼與科林斯柱式裝飾，地下層更設有精密的升降梯與獸籠通道系統。即使經歷中世紀地震與採石破壞，這座矗立兩千年的巨構依然是世界建築史與義大利文明不朽的象徵。",
            architecturalHighlights: [
                "八十道放射狀拱門形成高效人流疏散系統，十分鐘可淨空全場",
                "由下而上依序配置多立克、愛奧尼、科林斯與壁柱的四層立面",
                "火山灰混凝土與凝灰岩、洞石（Travertine）混築的抗震結構"
            ],
            funFact: "競技場啟用典禮曾連續舉辦一百天慶典，甚至一度引水淹沒場地模擬真實海戰。",
            certificateTitle: "羅馬弗拉維劇場巡禮認證",
            badgeIconName: "building.columns.circle.fill"
        ),
        HistoricalLandmark(
            id: "kyoto-kiyomizu",
            name: "京都清水寺",
            subtitle: "不用一根鐵釘支撐千年懸空木造舞台的世界遺產",
            era: .worldWonders,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 34.99486, longitude: 135.78505),
            unlockRadiusMeters: 100,
            region: "日本京都市東山區",
            city: "京都市",
            country: "日本",
            continent: "亞洲",
            category: "UNESCO 世界遺產",
            yearBuilt: "西元778年創建／1633年重建本堂",
            yearBuiltNumeric: 778,
            sourceAttribution: "UNESCO 世界遺產名錄",
            summary: "依音羽山懸崖而建的平安古剎，著名「清水舞台」以一百三十九根櫸木交錯卡榫凌空矗立，四季楓櫻如畫。",
            fullStory: "清水寺創建於西元778年奈良時代末期，由延鎮上人因尋覓清澈「音羽瀑布」而開山，後得坂上田村麻呂資助擴建。現存本堂為1633年德川家光捐資重建的江戶初期國寶建築，最具傳奇色彩的懸空舞台延伸出斷崖十三公尺，完全依賴傳統「懸造」木構榫卯承受山坡重量與地震剪力。1994年作為古都京都文化財列入聯合國世界遺產。",
            architecturalHighlights: [
                "完全不使用釘子的「地獄組」縱橫木榫抗震懸造架構",
                "高十三公尺的檜木柏皮葺屋頂與四方遠眺京都市景的木平台",
                "自古被奉為延命、學業與良緣靈泉的三道音羽瀑布"
            ],
            funFact: "日語成語「清水の舞台から飛び降りる」（從清水舞台跳下去），形容下定決心做重大抉擇，據統計江戶時代還真有人為了祈願而跳。",
            certificateTitle: "京都東山清水舞台認證",
            badgeIconName: "leaf.fill"
        ),
        HistoricalLandmark(
            id: "athens-acropolis",
            name: "雅典衛城帕德嫩神廟",
            subtitle: "西方民主與古典黃金比例建築的聖山神殿",
            era: .prehistoricAndAncient,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: 37.97153, longitude: 23.72575),
            unlockRadiusMeters: 120,
            region: "希臘雅典",
            city: "雅典",
            country: "希臘",
            continent: "歐洲",
            category: "UNESCO 世界遺產",
            yearBuilt: "西元前447–438年",
            yearBuiltNumeric: -447,
            sourceAttribution: "UNESCO 世界遺產名錄",
            summary: "伯里克里斯時代獻給雅典娜女神的大理石神廟，透過細微視覺矯正技術展現完美的古典對稱美學。",
            fullStory: "矗立於高一百五十公尺石灰岩台地上的雅典衛城，是古希臘城邦的精神與政治核心。西元前五世紀希波戰爭勝利後，雅典在伯里克里斯領導下由建築師伊克蒂諾斯、卡利克拉提斯與雕刻大師菲迪亞斯共同打造帕德嫩神廟。全廟採用彭特利庫斯白大理石建造，看似筆直的台基與柱身其實皆帶有精微的弧度修正，使人眼在遠觀時感受不到任何下垂或扭曲，被譽為人類古典美學的最高結晶。",
            architecturalHighlights: [
                "精妙的「視覺矯正」（Entasis）：柱身微凸與台階微拱抵消視錯覺",
                "八柱圍廊式多立克柱列與內殿愛奧尼浮雕裝飾融合",
                "與伊瑞克提翁神廟女像柱群共同構成衛城聖域天際線"
            ],
            funFact: "帕德嫩神廟其實幾乎沒有一條真正的完全直線，連四角的柱子都比內側柱子略粗且微微向內傾斜。",
            certificateTitle: "雅典衛城古典聖域認證",
            badgeIconName: "theatermasks.fill"
        ),
        HistoricalLandmark(
            id: "machu-picchu",
            name: "馬丘比丘古城",
            subtitle: "隱沒於安地斯雲霧山脊的印加帝國失落石城",
            era: .worldWonders,
            contentTier: .featured,
            coordinate: GeoCoordinate(latitude: -13.16314, longitude: -72.54496),
            unlockRadiusMeters: 140,
            region: "秘魯庫斯科大區",
            city: "庫斯科大區",
            country: "秘魯",
            continent: "南美洲",
            category: "UNESCO 世界遺產",
            yearBuilt: "約西元1450年",
            yearBuiltNumeric: 1450,
            sourceAttribution: "UNESCO 世界遺產名錄",
            summary: "印加帝國帕查庫蒂統治時期建造的高山聖城，不用灰泥的巨石榫接技術使其屹立於地震帶五百餘年。",
            fullStory: "坐落於海拔兩千四百三十公尺安地斯山脊鞍部的馬丘比丘，建於十五世紀印加帝國極盛期，直到1911年美國探險家海勒姆·賓漢在當地原住民引領下才向世界重新披露其存在。整座山城依天文方位與山勢劃分為農業梯田區與神廟居住區，包含太陽神廟、栓日石（Intihuatana）與三窗神廟。印加工匠將花崗岩琢磨至毫釐不差，無需任何砂漿即能密合抗震，展現人類適應高山環境的卓越智慧。",
            architecturalHighlights: [
                "「乾砌石牆」無灰泥接縫工藝，連刀片都難以插入石縫",
                "結合集水排水系統的數百階高山石砌防滑梯田",
                "精準對齊夏至與冬至日照角度的太陽神廟與栓日石天文裝置"
            ],
            funFact: "馬丘比丘之所以能在安地斯強震區屹立數百年，秘密在於石塊接縫在地震時會微微「跳舞」錯位，隨後又自動滑回原位鎖緊。",
            certificateTitle: "安地斯印加雲城認證",
            badgeIconName: "mountain.2.fill"
        )
    ]
}
