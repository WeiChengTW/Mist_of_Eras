import Foundation

/// Historical place-name origin seal discovered when walking through historic Taiwanese settlements.
public struct PlaceNameOrigin: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let oldName: String
    public let city: String
    public let coordinate: GeoCoordinate
    public let radiusMeters: Double
    public let originStory: String
    public let eraTag: String

    public init(
        id: String,
        name: String,
        oldName: String,
        city: String,
        coordinate: GeoCoordinate,
        radiusMeters: Double = 800.0,
        originStory: String,
        eraTag: String
    ) {
        self.id = id
        self.name = name
        self.oldName = oldName
        self.city = city
        self.coordinate = coordinate
        self.radiusMeters = radiusMeters
        self.originStory = originStory
        self.eraTag = eraTag
    }

    public func localizedName(for lang: AppLanguage) -> String { L10n.tr(name, lang: lang) }
    public func localizedOldName(for lang: AppLanguage) -> String { L10n.tr(oldName, lang: lang) }
    public func localizedCity(for lang: AppLanguage) -> String { L10n.tr(city, lang: lang) }
    public func localizedOriginStory(for lang: AppLanguage) -> String { L10n.tr(originStory, lang: lang) }
    public func localizedEraTag(for lang: AppLanguage) -> String { L10n.tr(eraTag, lang: lang) }
}

/// Curated catalog of 12 iconic Taiwan historical toponyms and their etymological stories.
public enum PlaceNameOriginCatalog {
    public static let all: [PlaceNameOrigin] = [
        PlaceNameOrigin(
            id: "origin-bangka",
            name: "萬華（艋舺）",
            oldName: "Bangka（獨木舟聚集處）",
            city: "臺北市",
            coordinate: GeoCoordinate(latitude: 25.0372, longitude: 121.4999),
            radiusMeters: 800,
            originStory: "源自平埔凱達格蘭族語「Bangka / Mankah」，意指「獨木舟」與獨木舟聚集交易的水岸。十八世紀淡水河畔舟楫雲集，「一府二鹿三艋舺」遂成為北臺灣最早繁華的港市代名詞。",
            eraTag: "凱達格蘭語・清雍乾港市"
        ),
        PlaceNameOrigin(
            id: "origin-dadaocheng",
            name: "大稻埕",
            oldName: "大稻埕（曬穀廣坪）",
            city: "臺北市",
            coordinate: GeoCoordinate(latitude: 25.0558, longitude: 121.5097),
            radiusMeters: 800,
            originStory: "原為平埔族聚落旁的大片曬穀場（「稻埕」即曬穀廣場）。1853 年頂下郊拚後同安移民沿淡水河重建商街，1860 年淡水開港更帶動烏龍茶外銷全球，使「大稻埕」躍升國際商埠。",
            eraTag: "清咸豐開港・茶業黃金期"
        ),
        PlaceNameOrigin(
            id: "origin-takow",
            name: "高雄（打狗）",
            oldName: "Takao（刺竹林聚落）",
            city: "高雄市",
            coordinate: GeoCoordinate(latitude: 22.6194, longitude: 120.2669),
            radiusMeters: 1200,
            originStory: "源自馬卡道族語「Takao」，意指海岸邊繁茂防衛村社的「刺竹林」，漢譯音寫為「打狗」。1920 年日本地方制度改正時取日語漢字音近雅字「高雄（Takao）」，沿用至今。",
            eraTag: "馬卡道族語・1920 更名"
        ),
        PlaceNameOrigin(
            id: "origin-keelung",
            name: "基隆（雞籠）",
            oldName: "雞籠（Ketagalan 音譯）",
            city: "基隆市",
            coordinate: GeoCoordinate(latitude: 25.1341, longitude: 121.7440),
            radiusMeters: 1200,
            originStory: "一說音譯自原住民族群「凱達格蘭（Ketagalan）」或巴賽族語，另一說取基隆嶼與和平島山勢宛如竹編雞籠。1875 年清廷設臺北府海防同知時取「基地昌隆」之吉祥寓意改寫為「基隆」。",
            eraTag: "大航海港灣・1875 雅化改名"
        ),
        PlaceNameOrigin(
            id: "origin-zhuluo",
            name: "嘉義（諸羅）",
            oldName: "Tirosen / 諸羅山",
            city: "嘉義市",
            coordinate: GeoCoordinate(latitude: 23.4805, longitude: 120.4519),
            radiusMeters: 1000,
            originStory: "原稱「諸羅山」，音譯自平埔洪雅族「Tirosen」社名。1787 年林爽文事件期間諸羅城軍民固守未陷，清乾隆帝遂下詔「嘉其忠義」，賜名「嘉義」以彰守城之功。",
            eraTag: "洪雅族社名・1787 清乾隆賜名"
        ),
        PlaceNameOrigin(
            id: "origin-chukcham",
            name: "新竹（竹塹）",
            oldName: "Tek-kham（竹塹社）",
            city: "新竹市",
            coordinate: GeoCoordinate(latitude: 24.8055, longitude: 120.9690),
            radiusMeters: 900,
            originStory: "出自道卡斯族「竹塹（Pochien / Tek-kham）」社名與清初環城植竹作籬（「塹」指護城壕溝）。1875 年沈葆楨奏請設府縣時以「新設竹塹」取「日新又新」之意定名為「新竹」。",
            eraTag: "道卡斯族語・1875 設縣定名"
        ),
        PlaceNameOrigin(
            id: "origin-fucheng",
            name: "臺南（府城）",
            oldName: "東寧・臺灣府城",
            city: "臺南市",
            coordinate: GeoCoordinate(latitude: 22.9975, longitude: 120.2026),
            radiusMeters: 1000,
            originStory: "鄭成功時期稱東都、東寧，1684 年清廷置「臺灣府」於此，長達兩百年作為全臺政治文教首府，故民間尊稱為「府城」。1887 年全臺建省、首府北移後方改稱「臺南」。",
            eraTag: "明鄭東寧・清領臺灣府"
        ),
        PlaceNameOrigin(
            id: "origin-lukang",
            name: "鹿港（鹿仔港）",
            oldName: "鹿仔港（貿易鹿皮商港）",
            city: "彰化縣",
            coordinate: GeoCoordinate(latitude: 24.0537, longitude: 120.4359),
            radiusMeters: 900,
            originStory: "十七世紀起中部平原野生梅花鹿群聚，且為漢人與平埔族輸出鹿皮、鹿脯的重要河港而稱「鹿仔港」，簡稱「鹿港」。1784 年清廷開為正口直渡泉州蚶江，繁盛一時。",
            eraTag: "1784 正口通商・中部商港"
        ),
        PlaceNameOrigin(
            id: "origin-hobe",
            name: "淡水（滬尾）",
            oldName: "Hobe（漁滬之尾端）",
            city: "新北市",
            coordinate: GeoCoordinate(latitude: 25.1745, longitude: 121.4345),
            radiusMeters: 1100,
            originStory: "「滬尾」一說為凱達格蘭族語「Hobe」（河口）音譯，亦指河口先民捕魚石滬的最外側。1860 年開港後洋人慣稱淡水河口港「Tamsui」，日治後統一以河名「淡水」稱呼。",
            eraTag: "凱達格蘭語・滬尾海關開港"
        ),
        PlaceNameOrigin(
            id: "origin-tayouan",
            name: "安平（大員）",
            oldName: "Tayouan（臺灣之名起源）",
            city: "臺南市",
            coordinate: GeoCoordinate(latitude: 23.0016, longitude: 120.1606),
            radiusMeters: 1000,
            originStory: "源自西拉雅族稱呼沙洲外來者的「Taivoan / Tayouan」，明代閩南音寫為「大員」、「臺員」或「臺灣」，正是今日「臺灣」島名的真正發源地。1662 年鄭成功以故鄉福建省晉江縣「安平鎮」為名，改稱安平。",
            eraTag: "西拉雅族語・臺灣島名源頭"
        ),
        PlaceNameOrigin(
            id: "origin-kavalan",
            name: "宜蘭（蛤仔難）",
            oldName: "Kbalan / 蛤仔難",
            city: "宜蘭縣",
            coordinate: GeoCoordinate(latitude: 24.7541, longitude: 121.7491),
            radiusMeters: 1200,
            originStory: "音譯自世居蘭陽平原的「噶瑪蘭（Kavalan）」族名，早年漢籍寫為「蛤仔難」或「甲子蘭」。1812 年清廷設「噶瑪蘭廳」，1875 年改縣時取「適宜蘭花」及音近雅化為「宜蘭」。",
            eraTag: "噶瑪蘭族語・1812 設廳"
        ),
        PlaceNameOrigin(
            id: "origin-puyuma",
            name: "臺東（卑南）",
            oldName: "Puyuma / 寶桑",
            city: "臺東縣",
            coordinate: GeoCoordinate(latitude: 22.7905, longitude: 121.1145),
            radiusMeters: 1500,
            originStory: "「卑南」出自卑南族「Puyuma」社名與頭目稱號（意為「尊貴或團結」），清初稱「卑南覓」，海濱聚落舊稱「寶桑」。1888 年清廷於後山新設「臺東直隸州」，始定「臺東」之名。",
            eraTag: "卑南族社名・1888 後山建州"
        )
    ]

    public static func origin(id: String) -> PlaceNameOrigin? {
        all.first { $0.id == id }
    }
}
