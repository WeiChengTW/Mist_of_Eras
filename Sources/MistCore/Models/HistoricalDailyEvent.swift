import Foundation

/// Geographic scope filter for "On This Day in Heritage History" matching.
public enum DailyHistoryScope: String, Sendable, Codable, Hashable, CaseIterable, Identifiable {
    case local
    case global

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .local: return "所在／已訪地區"
        case .global: return "全球史蹟"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }
}

/// Resolution result returned by `HistoricalEventCatalog.match(...)`.
public struct DailyHistoryMatch: Sendable, Hashable {
    public let event: HistoricalDailyEvent
    public let isExactDayMatch: Bool
    public let didFallbackToGlobal: Bool
    public let matchedScopeLabel: String

    public func localizedMatchedScopeLabel(for lang: AppLanguage) -> String {
        L10n.tr(matchedScopeLabel, lang: lang)
    }

    public init(
        event: HistoricalDailyEvent,
        isExactDayMatch: Bool,
        didFallbackToGlobal: Bool,
        matchedScopeLabel: String
    ) {
        self.event = event
        self.isExactDayMatch = isExactDayMatch
        self.didFallbackToGlobal = didFallbackToGlobal
        self.matchedScopeLabel = matchedScopeLabel
    }
}

/// Curated "On This Day in Heritage History" event linked to bundled landmarks.
public struct HistoricalDailyEvent: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let month: Int
    public let day: Int
    public let year: Int
    public let title: String
    public let summary: String
    public let relatedLandmarkID: String?
    public let era: HistoricalEra
    public let countryCode: String
    public let regionLabel: String

    public init(
        id: String,
        month: Int,
        day: Int,
        year: Int,
        title: String,
        summary: String,
        relatedLandmarkID: String? = nil,
        era: HistoricalEra,
        countryCode: String = "TW",
        regionLabel: String = "臺灣"
    ) {
        self.id = id
        self.month = month
        self.day = day
        self.year = year
        self.title = title
        self.summary = summary
        self.relatedLandmarkID = relatedLandmarkID
        self.era = era
        self.countryCode = countryCode.uppercased()
        self.regionLabel = regionLabel
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case month
        case day
        case year
        case title
        case summary
        case relatedLandmarkID
        case era
        case countryCode
        case regionLabel
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.month = try container.decode(Int.self, forKey: .month)
        self.day = try container.decode(Int.self, forKey: .day)
        self.year = try container.decode(Int.self, forKey: .year)
        self.title = try container.decode(String.self, forKey: .title)
        self.summary = try container.decode(String.self, forKey: .summary)
        self.relatedLandmarkID = try container.decodeIfPresent(String.self, forKey: .relatedLandmarkID)
        self.era = try container.decode(HistoricalEra.self, forKey: .era)
        self.countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode) ?? "TW"
        self.regionLabel = try container.decodeIfPresent(String.self, forKey: .regionLabel) ?? "臺灣"
    }

    public var dateLabel: String {
        "\(year) 年 \(month) 月 \(day) 日"
    }

    public func localizedRegionLabel(for lang: AppLanguage) -> String {
        L10n.tr(regionLabel, lang: lang)
    }

    public func dateLabel(for lang: AppLanguage) -> String {
        switch lang.resolved {
        case .traditionalChinese, .system:
            return dateLabel
        case .japanese:
            return "\(year)年\(month)月\(day)日"
        case .english:
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            let cal = Calendar(identifier: .gregorian)
            if let date = cal.date(from: comps) {
                let f = DateFormatter()
                f.locale = lang.locale
                f.dateStyle = .medium
                return f.string(from: date)
            }
            return "\(year)-\(month)-\(day)"
        }
    }

    public func localizedTitle(for lang: AppLanguage) -> String { L10n.tr(title, lang: lang) }
    public func localizedSummary(for lang: AppLanguage) -> String { L10n.tr(summary, lang: lang) }
}

/// Year-round curated historical events covering all 12 calendar months.
public enum HistoricalEventCatalog {
    public static let all: [HistoricalDailyEvent] = [
        HistoricalDailyEvent(
            id: "event-01-24",
            month: 1,
            day: 24,
            year: 1882,
            title: "臺北府城動工築城",
            summary: "清廷核准臺北築城並於歲首擇吉動工，1884 年完成五座城門與石砌城垣，開啟臺北盆地近代城市規模。",
            relatedLandmarkID: "taipei-north-gate",
            era: .mingQing
        ),
        HistoricalDailyEvent(
            id: "event-02-01",
            month: 2,
            day: 1,
            year: 1662,
            title: "荷蘭締約撤離熱蘭遮城",
            summary: "歷經九個月圍城後，荷蘭長官揆一簽署締約書退出大員熱蘭遮城，結束三十八年荷蘭東印度公司在臺統治。",
            relatedLandmarkID: "anping-fort",
            era: .dutchAndSpanish
        ),
        HistoricalDailyEvent(
            id: "event-02-28",
            month: 2,
            day: 28,
            year: 1932,
            title: "林百貨於臺南末廣町開幕",
            summary: "人稱「五棧樓仔」的臺南林百貨正式開幕，搭載南臺灣首部商務電梯與現代建築語彙。",
            relatedLandmarkID: "hayashi-department-store",
            era: .japaneseEra
        ),
        HistoricalDailyEvent(
            id: "event-03-14",
            month: 3,
            day: 14,
            year: 1912,
            title: "臺南林投姐與安平開港航運史",
            summary: "早春之際，日治初期臺南運河與安平港貿易轉型，見證南臺灣商埠自帆船邁向鐵道海運的時代交會。",
            relatedLandmarkID: "anping-fort",
            era: .japaneseEra
        ),
        HistoricalDailyEvent(
            id: "event-03-31",
            month: 3,
            day: 31,
            year: 1919,
            title: "臺灣總督府新廳舍完工",
            summary: "歷時七年興築的紅磚白飾帶官署（今總統府）竣工，60 公尺中央高塔俯瞰臺北城內與凱達格蘭大道。",
            relatedLandmarkID: "presidential-office",
            era: .japaneseEra
        ),
        HistoricalDailyEvent(
            id: "event-04-30",
            month: 4,
            day: 30,
            year: 1661,
            title: "鄭成功船隊自鹿耳門登陸臺江",
            summary: "鄭成功趁漲潮駛入鹿耳門水道登陸禾寮港，迅速包圍普羅民遮城（赤崁樓），改寫臺灣歷史版圖。",
            relatedLandmarkID: "chihkan-tower",
            era: .mingQing
        ),
        HistoricalDailyEvent(
            id: "event-05-01",
            month: 5,
            day: 1,
            year: 1930,
            title: "烏山頭水庫與嘉南大圳竣工啟用",
            summary: "歷經十年艱鉅施工，八田與一主導的嘉南大圳全面完工通水，徹底翻轉嘉南平原旱作耕作面貌。",
            relatedLandmarkID: "boch-20091221000001",
            era: .japaneseEra
        ),
        HistoricalDailyEvent(
            id: "event-06-05",
            month: 6,
            day: 5,
            year: 1885,
            title: "清法戰後劉銘傳重整基隆與滬尾海防",
            summary: "清法戰爭停戰之際，劉銘傳奏請整頓北臺灣砲臺防線，改建二沙灣砲臺與興建滬尾「北門鎖鑰」礮臺。",
            relatedLandmarkID: "erhshawan-battery",
            era: .mingQing
        ),
        HistoricalDailyEvent(
            id: "event-06-17",
            month: 6,
            day: 17,
            year: 1895,
            title: "臺灣總督府於臺北舉行始政式",
            summary: "日治時期於臺北府城舊衙署區展開行政運作，隨即於二十世紀初展開市區改正與近代西洋建築興建。",
            relatedLandmarkID: "taiwan-museum",
            era: .japaneseEra
        ),
        HistoricalDailyEvent(
            id: "event-07-09",
            month: 7,
            day: 9,
            year: 1887,
            title: "臺灣鐵路第一段於大稻埕動工",
            summary: "劉銘傳於大稻埕設立「全臺鐵路商務總局」開工鋪軌，自大稻埕通往基隆與新竹，開啟臺灣鐵道紀元。",
            relatedLandmarkID: "dadaocheng-dihua",
            era: .mingQing
        ),
        HistoricalDailyEvent(
            id: "event-08-05",
            month: 8,
            day: 5,
            year: 1884,
            title: "清法戰爭基隆砲臺攻防戰",
            summary: "法國遠東艦隊砲擊基隆港與二沙灣砲臺，清軍與地方義勇奮力守禦，戰事延燒至淡水滬尾與澎湖。",
            relatedLandmarkID: "erhshawan-battery",
            era: .mingQing
        ),
        HistoricalDailyEvent(
            id: "event-08-26",
            month: 8,
            day: 26,
            year: 1624,
            title: "荷蘭東印度公司登陸大員築城",
            summary: "荷蘭東印度公司自澎湖轉進大員沙洲，著手興建奧倫治城並擴建為熱蘭遮城，將臺灣納入大航海全球貿易網。",
            relatedLandmarkID: "anping-fort",
            era: .dutchAndSpanish
        ),
        HistoricalDailyEvent(
            id: "event-09-19",
            month: 9,
            day: 19,
            year: 2001,
            title: "全國古蹟日暨文化資產守護響應",
            summary: "臺灣響應歐洲遺產日每年九月第三個週末舉辦「全國古蹟日」，各地古蹟與歷史建築同步開放免費導覽踏查。",
            relatedLandmarkID: "taipei-north-gate",
            era: .modernHeritage
        ),
        HistoricalDailyEvent(
            id: "event-10-08",
            month: 10,
            day: 8,
            year: 1884,
            title: "清法戰爭滬尾大捷",
            summary: "法軍登陸淡水沙崙搶灘進逼滬尾，孫開華與地方壯勇奮力擊退登陸部隊，守住臺北府城門戶。",
            relatedLandmarkID: "fort-san-domingo",
            era: .mingQing
        ),
        HistoricalDailyEvent(
            id: "event-10-24",
            month: 10,
            day: 24,
            year: 1915,
            title: "總督府博物館（今國立臺灣博物館）落成開館",
            summary: "採希臘多立克式列柱與羅馬圓頂設計的新館於新公園落成，成為臺灣現存歷史最悠久的自然人文博物館。",
            relatedLandmarkID: "taiwan-museum",
            era: .japaneseEra
        ),
        HistoricalDailyEvent(
            id: "event-11-11",
            month: 11,
            day: 11,
            year: 1884,
            title: "臺北府城五座城門正式竣工",
            summary: "北門承恩門、東門景福門、南門麗正門、小南門重熙門與西門寶成門全面建成，成為清領末期最宏偉的官府石城。",
            relatedLandmarkID: "taipei-north-gate",
            era: .mingQing
        ),
        HistoricalDailyEvent(
            id: "event-12-08",
            month: 12,
            day: 8,
            year: 1908,
            title: "西門市場八角堂（西門紅樓）落成",
            summary: "近藤十郎設計的紅磚八角樓與十字樓市場啟用，見證西門町自日治商場蛻變為當代劇場文化聚落。",
            relatedLandmarkID: "taipei-red-house",
            era: .japaneseEra
        ),
        HistoricalDailyEvent(
            id: "event-12-25",
            month: 12,
            day: 25,
            year: 1665,
            title: "臺南孔子廟（全臺首學）初建落成",
            summary: "陳永華倡議於承天府興建先師聖廟與明倫堂，開啟臺灣儒學官學教育傳統，三百餘年文風綿延至今。",
            relatedLandmarkID: "tainan-confucius-temple",
            era: .mingQing
        ),
        // Global World Heritage Events (covering JP, IT, GR, FR, GB, TR, PE, US, EG, IN, KH, JO across all 12 months)
        HistoricalDailyEvent(
            id: "global-01-11",
            month: 1,
            day: 11,
            year: 1693,
            title: "義大利用火山灰與巴洛克美學重建西西里古鎮",
            summary: "南義大利地震後以本地石灰岩與巴洛克城市規劃重生，奠定後來聯合國登錄的世界文化遺產建築群面貌。",
            relatedLandmarkID: "roman-colosseum",
            era: .worldWonders,
            countryCode: "IT",
            regionLabel: "義大利"
        ),
        HistoricalDailyEvent(
            id: "global-02-15",
            month: 2,
            day: 15,
            year: 1798,
            title: "拿破崙軍隊進入羅馬與古羅馬遺跡保護轉捩點",
            summary: "十八世紀末歐洲考古風潮方興未艾，促使羅馬教廷與學者加強保護羅馬競技場等古典石砌遺構。",
            relatedLandmarkID: "roman-colosseum",
            era: .worldWonders,
            countryCode: "IT",
            regionLabel: "義大利"
        ),
        HistoricalDailyEvent(
            id: "global-03-23",
            month: 3,
            day: 23,
            year: 1609,
            title: "池田輝政完成日本姬路城連立式天守",
            summary: "歷經九年大改建，白漆塗籠壁面的「白鷺城」峻工，集結戰國築城與木構防禦工藝顛峰。",
            relatedLandmarkID: "himeji-castle",
            era: .worldWonders,
            countryCode: "JP",
            regionLabel: "日本"
        ),
        HistoricalDailyEvent(
            id: "global-04-15",
            month: 4,
            day: 15,
            year: 1163,
            title: "巴黎聖母院於塞納河西堤島奠基開工",
            summary: "法王路易七世與主教莫里斯·德·蘇利為哥德式大教堂奠基，飛扶壁與玫瑰窗成為歐洲建築史經典。",
            relatedLandmarkID: nil,
            era: .worldWonders,
            countryCode: "FR",
            regionLabel: "法國"
        ),
        HistoricalDailyEvent(
            id: "global-05-06",
            month: 5,
            day: 6,
            year: 1682,
            title: "路易十四正式將法蘭西宮廷遷駐凡爾賽宮",
            summary: "鏡廳與幾何對稱御花園落成，凡爾賽宮躍居十七世紀歐洲王室建築與古典藝術典範。",
            relatedLandmarkID: nil,
            era: .worldWonders,
            countryCode: "FR",
            regionLabel: "法國"
        ),
        HistoricalDailyEvent(
            id: "global-05-29",
            month: 5,
            day: 29,
            year: 1453,
            title: "聖索菲亞大教堂見證伊斯坦堡跨文明轉換",
            summary: "建於西元 537 年的拜占庭巨大穹頂建築改作清真寺並增建四座宣禮塔，至今屹立博斯普魯斯海峽畔。",
            relatedLandmarkID: nil,
            era: .worldWonders,
            countryCode: "TR",
            regionLabel: "土耳其"
        ),
        HistoricalDailyEvent(
            id: "global-06-21",
            month: 6,
            day: 21,
            year: -2500,
            title: "英格蘭巨石陣夏至日出軸線盛典",
            summary: "新石器時代巨石環以精準天文方位對準夏至日出與冬至日落，歷經四千餘年仍是人類史前巨石建築奇蹟。",
            relatedLandmarkID: nil,
            era: .prehistoricAndAncient,
            countryCode: "GB",
            regionLabel: "英國"
        ),
        HistoricalDailyEvent(
            id: "global-07-07",
            month: 7,
            day: 7,
            year: 2007,
            title: "佩特拉、泰姬瑪哈陵與馬丘比丘入選當代世界新七大奇蹟",
            summary: "跨洲民選聚焦全球古城與石雕建築保存，喚起旅人對納巴泰玫瑰古城與安地斯山巔印加遺址的嚮往。",
            relatedLandmarkID: "machu-picchu",
            era: .worldWonders,
            countryCode: "PE",
            regionLabel: "秘魯"
        ),
        HistoricalDailyEvent(
            id: "global-07-24",
            month: 7,
            day: 24,
            year: 1911,
            title: "海勒姆·賓漢重返探索安地斯山巔馬丘比丘",
            summary: "隱沒於烏魯班巴河谷雲霧間的十五世紀印加石砌古城重現世人眼前，展現無灰漿精密楔石技藝。",
            relatedLandmarkID: "machu-picchu",
            era: .worldWonders,
            countryCode: "PE",
            regionLabel: "秘魯"
        ),
        HistoricalDailyEvent(
            id: "global-07-28",
            month: 7,
            day: 28,
            year: -438,
            title: "雅典衛城帕德嫩神廟落成獻祭典禮",
            summary: "菲迪亞斯主持雕塑、伊克蒂諾斯設計的多立克柱式大理石神廟完工，成為古希臘黃金時代建築象徵。",
            relatedLandmarkID: "athens-acropolis",
            era: .prehistoricAndAncient,
            countryCode: "GR",
            regionLabel: "希臘"
        ),
        HistoricalDailyEvent(
            id: "global-08-22",
            month: 8,
            day: 22,
            year: 1812,
            title: "布爾克哈特重新發現約旦佩特拉玫瑰紅石城",
            summary: "穿越狹長蛇道峽谷，刻於砂岩絕壁上的納巴泰卡茲尼神殿再度驚豔世界。",
            relatedLandmarkID: "petra-treasury",
            era: .prehistoricAndAncient,
            countryCode: "JO",
            regionLabel: "約旦"
        ),
        HistoricalDailyEvent(
            id: "global-08-24",
            month: 8,
            day: 24,
            year: 79,
            title: "維蘇威火山噴發封存龐貝古城街區",
            summary: "火山灰瞬間凝結羅馬共和與帝國初期的浴場、劇場與壁畫民宅，成為後世了解古典生活的第一手時間膠囊。",
            relatedLandmarkID: "roman-colosseum",
            era: .prehistoricAndAncient,
            countryCode: "IT",
            regionLabel: "義大利"
        ),
        HistoricalDailyEvent(
            id: "global-09-14",
            month: 9,
            day: 14,
            year: 778,
            title: "京都清水寺於音羽山創建開基",
            summary: "僧人延鎮上人結庵並由坂上田村麻呂捐建堂舍，不用一根鐵釘的懸造「清水舞台」成為千年古都地標。",
            relatedLandmarkID: "kyoto-kiyomizu",
            era: .worldWonders,
            countryCode: "JP",
            regionLabel: "日本"
        ),
        HistoricalDailyEvent(
            id: "global-09-22",
            month: 9,
            day: 22,
            year: 1968,
            title: "聯合國教科文組織完成埃及阿布辛貝神廟整體遷移",
            summary: "國際考古團隊將巨型砂岩神廟切割並高遷六十餘公尺免遭水庫淹沒，催生《世界遺產公約》誕生。",
            relatedLandmarkID: "giza-pyramids",
            era: .prehistoricAndAncient,
            countryCode: "EG",
            regionLabel: "埃及"
        ),
        HistoricalDailyEvent(
            id: "global-10-16",
            month: 10,
            day: 16,
            year: 1113,
            title: "高棉蘇利耶跋摩二世登基並營建吳哥窟",
            summary: "以護城河象徵印度教須彌山宇宙觀的砂岩寺廟群逐步成型，見證吳哥王朝水利與雕刻藝術極致。",
            relatedLandmarkID: "angkor-wat",
            era: .worldWonders,
            countryCode: "KH",
            regionLabel: "柬埔寨"
        ),
        HistoricalDailyEvent(
            id: "global-10-28",
            month: 10,
            day: 28,
            year: 1886,
            title: "自由女神像於紐約港自由島揭幕",
            summary: "法國雕塑家巴托爾迪創作、艾菲爾打造鐵骨的銅像正式亮燈，成為跨大西洋航程與自由精神的地標。",
            relatedLandmarkID: nil,
            era: .worldWonders,
            countryCode: "US",
            regionLabel: "美國"
        ),
        HistoricalDailyEvent(
            id: "global-11-12",
            month: 11,
            day: 12,
            year: 1987,
            title: "埃及吉薩金字塔群與法老古墓保存計畫推進",
            summary: "建於西元前 2560 年的古夫大金字塔與人面獅身像展開現代科學監測，守護四千五百年古王國石築奇觀。",
            relatedLandmarkID: "giza-pyramids",
            era: .prehistoricAndAncient,
            countryCode: "EG",
            regionLabel: "埃及"
        ),
        HistoricalDailyEvent(
            id: "global-11-26",
            month: 11,
            day: 26,
            year: 1078,
            title: "倫敦塔白塔始建泰晤士河北岸要塞",
            summary: "威廉一世以諾曼白石構築白塔，九百餘年間歷經王宮、兵器庫、鑄幣廠與王冠寶庫守護者。",
            relatedLandmarkID: nil,
            era: .worldWonders,
            countryCode: "GB",
            regionLabel: "英國"
        ),
        HistoricalDailyEvent(
            id: "global-12-17",
            month: 12,
            day: 17,
            year: 1994,
            title: "「古都京都的文化財」正式登錄 UNESCO 世界遺產",
            summary: "清水寺、二條城與天龍寺等十七處歷史建築獲國際認可，串聯日本千年木構工藝與庭園美學。",
            relatedLandmarkID: "kyoto-kiyomizu",
            era: .worldWonders,
            countryCode: "JP",
            regionLabel: "日本"
        ),
        HistoricalDailyEvent(
            id: "global-12-20",
            month: 12,
            day: 20,
            year: 1632,
            title: "蒙兀兒帝國於亞穆納河畔展開泰姬瑪哈陵營建",
            summary: "融合波斯、印度與伊斯蘭對稱建築語彙的純白大理石陵寢動工，以寶石鑲嵌技藝傳頌至今。",
            relatedLandmarkID: "taj-mahal",
            era: .worldWonders,
            countryCode: "IN",
            regionLabel: "印度"
        )
    ]

    /// Finds an exact `(month, day)` match if available, otherwise selects the closest calendar event
    /// (preferring unlocked landmarks when `isExactDayMatch` ties). Backward-compatible wrapper.
    public static func event(
        for date: Date = Date(),
        unlockedLandmarkIDs: Set<String> = [],
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> (event: HistoricalDailyEvent, isExactDayMatch: Bool) {
        let matched = match(
            for: date,
            scope: .global,
            unlockedLandmarkIDs: unlockedLandmarkIDs,
            calendar: calendar
        )
        return (matched.event, matched.isExactDayMatch)
    }

    /// Matches a daily heritage event honoring `scope` (`.local` prioritizes `currentCountryCode` -> `visitedCountryCodes` -> `"TW"`,
    /// falling back to global events when the local country has no curated entries).
    public static func match(
        for date: Date = Date(),
        scope: DailyHistoryScope = .local,
        currentCountryCode: String? = nil,
        visitedCountryCodes: Set<String> = [],
        unlockedLandmarkIDs: Set<String> = [],
        calendar: Calendar = .current
    ) -> DailyHistoryMatch {
        let pool: [HistoricalDailyEvent]
        let didFallbackToGlobal: Bool
        let scopeLabel: String

        switch scope {
        case .global:
            pool = all
            didFallbackToGlobal = false
            scopeLabel = DailyHistoryScope.global.displayName

        case .local:
            let normalizedCurrent = currentCountryCode?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            let normalizedVisited = Set(
                visitedCountryCodes
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                    .filter { !$0.isEmpty }
            )

            if let current = normalizedCurrent, !current.isEmpty {
                let currentEvents = all.filter { $0.countryCode == current }
                if !currentEvents.isEmpty {
                    pool = currentEvents
                    didFallbackToGlobal = false
                    scopeLabel = currentEvents[0].regionLabel
                } else {
                    let visitedEvents = all.filter { normalizedVisited.contains($0.countryCode) }
                    if !visitedEvents.isEmpty {
                        pool = visitedEvents
                        didFallbackToGlobal = false
                        scopeLabel = "已訪地區"
                    } else {
                        pool = all
                        didFallbackToGlobal = true
                        scopeLabel = DailyHistoryScope.global.displayName
                    }
                }
            } else if !normalizedVisited.isEmpty {
                let visitedEvents = all.filter { normalizedVisited.contains($0.countryCode) }
                if !visitedEvents.isEmpty {
                    pool = visitedEvents
                    didFallbackToGlobal = false
                    scopeLabel = visitedEvents.count == 1 ? visitedEvents[0].regionLabel : "已訪地區"
                } else {
                    pool = all
                    didFallbackToGlobal = true
                    scopeLabel = DailyHistoryScope.global.displayName
                }
            } else {
                let twEvents = all.filter { $0.countryCode == "TW" }
                pool = twEvents.isEmpty ? all : twEvents
                didFallbackToGlobal = twEvents.isEmpty
                scopeLabel = twEvents.isEmpty ? DailyHistoryScope.global.displayName : "臺灣"
            }
        }

        let (selected, isExact) = pickBestEvent(
            from: pool,
            for: date,
            unlockedLandmarkIDs: unlockedLandmarkIDs,
            calendar: calendar
        )
        return DailyHistoryMatch(
            event: selected,
            isExactDayMatch: isExact,
            didFallbackToGlobal: didFallbackToGlobal,
            matchedScopeLabel: scopeLabel
        )
    }

    private static func pickBestEvent(
        from pool: [HistoricalDailyEvent],
        for date: Date,
        unlockedLandmarkIDs: Set<String>,
        calendar: Calendar
    ) -> (event: HistoricalDailyEvent, isExactDayMatch: Bool) {
        let candidates = pool.isEmpty ? all : pool
        let comps = calendar.dateComponents([.month, .day], from: date)
        let month = comps.month ?? 1
        let day = comps.day ?? 1

        let exactMatches = candidates.filter { $0.month == month && $0.day == day }
        if let preferred = exactMatches.first(where: {
            if let id = $0.relatedLandmarkID { return unlockedLandmarkIDs.contains(id) }
            return false
        }) ?? exactMatches.first {
            return (preferred, true)
        }

        let targetDayOfYear = (month - 1) * 31 + day
        let sorted = candidates.sorted { lhs, rhs in
            let lDay = (lhs.month - 1) * 31 + lhs.day
            let rDay = (rhs.month - 1) * 31 + rhs.day
            let lDiff = min(abs(lDay - targetDayOfYear), 372 - abs(lDay - targetDayOfYear))
            let rDiff = min(abs(rDay - targetDayOfYear), 372 - abs(rDay - targetDayOfYear))
            if lDiff != rDiff {
                return lDiff < rDiff
            }
            let lUnlocked = lhs.relatedLandmarkID.map { unlockedLandmarkIDs.contains($0) } ?? false
            let rUnlocked = rhs.relatedLandmarkID.map { unlockedLandmarkIDs.contains($0) } ?? false
            if lUnlocked != rUnlocked {
                return lUnlocked && !rUnlocked
            }
            return lhs.id < rhs.id
        }
        return (sorted[0], false)
    }
}
