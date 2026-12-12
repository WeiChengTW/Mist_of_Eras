import Foundation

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

    public init(
        id: String,
        month: Int,
        day: Int,
        year: Int,
        title: String,
        summary: String,
        relatedLandmarkID: String? = nil,
        era: HistoricalEra
    ) {
        self.id = id
        self.month = month
        self.day = day
        self.year = year
        self.title = title
        self.summary = summary
        self.relatedLandmarkID = relatedLandmarkID
        self.era = era
    }

    public var dateLabel: String {
        "\(year) 年 \(month) 月 \(day) 日"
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
        )
    ]

    /// Finds an exact `(month, day)` match if available, otherwise selects the closest calendar event
    /// (preferring unlocked landmarks when `isExactDayMatch` ties).
    public static func event(
        for date: Date = Date(),
        unlockedLandmarkIDs: Set<String> = [],
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> (event: HistoricalDailyEvent, isExactDayMatch: Bool) {
        let comps = calendar.dateComponents([.month, .day], from: date)
        let month = comps.month ?? 1
        let day = comps.day ?? 1

        let exactMatches = all.filter { $0.month == month && $0.day == day }
        if let preferred = exactMatches.first(where: {
            if let id = $0.relatedLandmarkID { return unlockedLandmarkIDs.contains(id) }
            return false
        }) ?? exactMatches.first {
            return (preferred, true)
        }

        // Fallback: closest calendar distance within the year (prefer same month, then unlocked landmark tie-breaker)
        let targetDayOfYear = (month - 1) * 31 + day
        let sorted = all.sorted { lhs, rhs in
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
