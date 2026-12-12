import Foundation

/// User-selectable display language for the application.
public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "system"
    case traditionalChinese = "zh-Hant"
    case english = "en"
    case japanese = "ja"

    public var id: String { rawValue }

    /// Resolves `.system` against `preferredLanguages` into a concrete supported language.
    public static func resolve(preferredLanguages: [String]) -> AppLanguage {
        for raw in preferredLanguages {
            let lower = raw.lowercased()
            if lower.hasPrefix("ja") {
                return .japanese
            }
            if lower.hasPrefix("zh") {
                return .traditionalChinese
            }
            if lower.hasPrefix("en") {
                return .english
            }
        }
        return .english
    }

    /// Concrete language (`.traditionalChinese`, `.english`, or `.japanese`).
    public var resolved: AppLanguage {
        switch self {
        case .system:
            return Self.resolve(preferredLanguages: Locale.preferredLanguages)
        case .traditionalChinese, .english, .japanese:
            return self
        }
    }

    public var languageCode: String {
        switch resolved {
        case .traditionalChinese: return "zh-Hant"
        case .english: return "en"
        case .japanese: return "ja"
        case .system: return "en"
        }
    }

    public var locale: Locale {
        switch resolved {
        case .traditionalChinese: return Locale(identifier: "zh_Hant_TW")
        case .english: return Locale(identifier: "en_US")
        case .japanese: return Locale(identifier: "ja_JP")
        case .system: return Locale(identifier: "en_US")
        }
    }

    public var speechVoiceCode: String {
        switch resolved {
        case .traditionalChinese: return "zh-TW"
        case .english: return "en-US"
        case .japanese: return "ja-JP"
        case .system: return "en-US"
        }
    }

    public var shortBadgeLabel: String {
        switch self {
        case .system: return "AUTO"
        case .traditionalChinese: return "繁中"
        case .english: return "EN"
        case .japanese: return "日本語"
        }
    }

    public func displayName(in current: AppLanguage) -> String {
        switch self {
        case .system:
            return L10n.tr("跟隨系統", lang: current)
        case .traditionalChinese:
            return "繁體中文"
        case .english:
            return "English"
        case .japanese:
            return "日本語"
        }
    }
}

/// Thread-safe UI string, country/continent, and historical-year localizer backed by `Resources/l10n.json`.
public enum L10n {
    private struct Tables: Sendable {
        let en: [String: String]
        let ja: [String: String]
        let zhCountryToISO: [String: String]
    }

    private static let tables: Tables = loadTables()

    private static func loadTables() -> Tables {
        var enMap: [String: String] = [:]
        var jaMap: [String: String] = [:]

        var candidates: [Bundle] = [Bundle.main]
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif
        for bundle in candidates {
            if let url = bundle.url(forResource: "l10n", withExtension: "json")
                ?? bundle.url(forResource: "l10n", withExtension: "json", subdirectory: "Resources"),
               let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([String: [String: String]].self, from: data) {
                enMap = decoded["en"] ?? [:]
                jaMap = decoded["ja"] ?? [:]
                break
            }
        }

        // Build reverse lookup from zh-Hant region names to ISO 3166-1 alpha-2 codes.
        let zhLocale = Locale(identifier: "zh-Hant")
        var rev: [String: String] = [
            "臺灣": "TW",
            "台灣": "TW",
            "中國大陸": "CN",
            "中國": "CN",
            "香港": "HK",
            "澳門": "MO",
            "巴勒斯坦自治區": "PS",
            "巴勒斯坦": "PS",
            "捷克": "CZ",
            "捷克共和國": "CZ",
            "蒙特內哥羅": "ME",
            "波士尼亞與赫塞哥維納": "BA",
            "北馬其頓": "MK",
            "南韓": "KR",
            "北韓": "KP",
            "史瓦帝尼": "SZ",
            "維德角": "CV",
            "象牙海岸": "CI",
            "剛果民主共和國": "CD",
            "剛果共和國": "CG",
            "聖多美普林西比": "ST",
            "聖文森及格瑞那丁": "VC",
            "聖克里斯多福及尼維斯": "KN",
            "聖露西亞": "LC",
            "安地卡及巴布達": "AG",
            "千里達及托巴哥": "TT",
            "巴布亞紐幾內亞": "PG",
            "索羅門群島": "SB",
            "馬紹爾群島": "MH",
            "密克羅尼西亞": "FM",
            "教廷（梵蒂岡）": "VA",
            "梵蒂岡": "VA",
            "寮國": "LA",
            "汶萊": "BN",
            "東帝汶": "TL",
            "緬甸": "MM",
            "敘利亞": "SY",
            "伊朗": "IR",
            "俄羅斯": "RU",
            "坦尚尼亞": "TZ",
            "波札那": "BW",
            "莫三比克": "MZ",
            "馬達加斯加": "MG",
            "納米比亞": "NA",
            "衣索比亞": "ET",
            "肯亞": "KE",
            "奈及利亞": "NG",
            "布吉納法索": "BF",
            "塞內加爾": "SN",
            "茅利塔尼亞": "MR",
            "模里西斯": "MU",
            "塞席爾": "SC",
            "突尼西亞": "TN",
            "摩洛哥": "MA",
            "阿爾及利亞": "DZ",
            "沙烏地阿拉伯": "SA",
            "阿拉伯聯合大公國": "AE",
            "葉門": "YE",
            "亞塞拜然": "AZ",
            "喬治亞": "GE",
            "亞美尼亞": "AM",
            "哈薩克": "KZ",
            "烏茲別克": "UZ",
            "土庫曼": "TM",
            "吉爾吉斯": "KG",
            "塔吉克": "TJ",
            "烏克蘭": "UA",
            "白俄羅斯": "BY",
            "斯洛維尼亞": "SI",
            "克羅埃西亞": "HR",
            "塞爾維亞": "RS",
            "斯洛伐克": "SK",
            "瓜地馬拉": "GT",
            "宏都拉斯": "HN",
            "哥斯大黎加": "CR",
            "尼加拉瓜": "NI",
            "薩爾瓦多": "SV",
            "貝里斯": "BZ",
            "厄瓜多": "EC",
            "玻利維亞": "BO",
            "蘇利南": "SR",
            "蓋亞那": "GY",
            "烏拉圭": "UY",
            "巴拉圭": "PY",
            "紐西蘭": "NZ",
            "澳大利亞": "AU",
            "澳洲": "AU",
            "萬那杜": "VU",
            "斐濟": "FJ",
            "帛琉": "PW",
        ]

        for region in Locale.Region.isoRegions {
            let code = region.identifier
            if let name = zhLocale.localizedString(forRegionCode: code), !name.isEmpty {
                rev[name] = rev[name] ?? code
            }
        }

        return Tables(en: enMap, ja: jaMap, zhCountryToISO: rev)
    }

    public static var allKeys: (en: Set<String>, ja: Set<String>) {
        (Set(tables.en.keys), Set(tables.ja.keys))
    }

    /// Translates a canonical Traditional Chinese UI string into `lang`.
    public static func tr(_ zhHantKey: String, lang: AppLanguage) -> String {
        switch lang.resolved {
        case .traditionalChinese:
            return zhHantKey
        case .english:
            return tables.en[zhHantKey] ?? zhHantKey
        case .japanese:
            return tables.ja[zhHantKey] ?? zhHantKey
        case .system:
            return zhHantKey
        }
    }

    /// Formats a localized printf-style template using `lang.locale`.
    public static func fmt(_ zhHantFormatKey: String, lang: AppLanguage, _ args: CVarArg...) -> String {
        let template = tr(zhHantFormatKey, lang: lang)
        return String(format: template, locale: lang.locale, arguments: args)
    }

    /// Localizes a canonical Traditional Chinese country name (`"臺灣"`, `"日本"`, etc.).
    public static func countryName(_ canonicalZhCountry: String, lang: AppLanguage) -> String {
        let resolved = lang.resolved
        if resolved == .traditionalChinese {
            return canonicalZhCountry
        }
        if canonicalZhCountry == "臺灣" || canonicalZhCountry == "台灣" {
            return resolved == .japanese ? "台湾" : "Taiwan"
        }
        if canonicalZhCountry == "中國大陸" {
            return resolved == .japanese ? "中国" : "China"
        }
        if canonicalZhCountry == "巴勒斯坦自治區" {
            return resolved == .japanese ? "パレスチナ" : "Palestine"
        }
        if let iso = tables.zhCountryToISO[canonicalZhCountry],
           let localized = resolved.locale.localizedString(forRegionCode: iso),
           !localized.isEmpty {
            return localized
        }
        return canonicalZhCountry
    }

    /// Localizes a canonical Traditional Chinese continent name (`"亞洲"`, `"歐洲"`, etc.).
    public static func continentName(_ canonicalZhContinent: String, lang: AppLanguage) -> String {
        switch lang.resolved {
        case .traditionalChinese, .system:
            return canonicalZhContinent
        case .english:
            switch canonicalZhContinent {
            case "亞洲": return "Asia"
            case "歐洲": return "Europe"
            case "非洲": return "Africa"
            case "北美洲": return "North America"
            case "南美洲": return "South America"
            case "大洋洲": return "Oceania"
            case "南極洲": return "Antarctica"
            case "海洋島嶼": return "Oceanic Islands"
            default: return canonicalZhContinent
            }
        case .japanese:
            switch canonicalZhContinent {
            case "亞洲": return "アジア"
            case "歐洲": return "ヨーロッパ"
            case "非洲": return "アフリカ"
            case "北美洲": return "北アメリカ"
            case "南美洲": return "南アメリカ"
            case "大洋洲": return "オセアニア"
            case "南極洲": return "南極"
            case "海洋島嶼": return "海洋諸島"
            default: return canonicalZhContinent
            }
        }
    }

    /// Localizes `yearBuilt` strings cleanly for English and Japanese without altering stored data.
    public static func formatYearBuilt(_ raw: String, numeric: Int?, lang: AppLanguage) -> String {
        let resolved = lang.resolved
        if resolved == .traditionalChinese || resolved == .system {
            return raw
        }

        // Special UNESCO inscription strings: e.g. "2001 年列入世界遺產" or "1994 年列入世界遺產（2007 年除名）"
        if raw.contains("列入世界遺產") {
            let digits = raw.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if let first = digits.first {
                if raw.contains("除名"), digits.count >= 2 {
                    return resolved == .japanese
                        ? "\(first)年世界遺産登録（\(digits[1])年抹消）"
                        : "Inscribed \(first) (Delisted \(digits[1]))"
                }
                return resolved == .japanese
                    ? "\(first)年世界遺産登録"
                    : "Inscribed \(first)"
            }
        }

        // Taiwan BOCH era-only tags
        switch raw {
        case "明清時期":
            return resolved == .japanese ? "明清時代" : "Ming–Qing Era"
        case "日治時期":
            return resolved == .japanese ? "日本統治時代" : "Japanese Colonial Era"
        case "大航海時期":
            return resolved == .japanese ? "大航海時代" : "Age of Discovery"
        case "近現代":
            return resolved == .japanese ? "近現代" : "Modern Era"
        default:
            break
        }

        // BCE numeric or text
        if let num = numeric {
            if num < 0 {
                let absYear = abs(num)
                return resolved == .japanese ? "紀元前\(absYear)年" : "\(absYear) BCE"
            }
            // If raw contains a range like "1878–1896 年" or "西元72–80年"
            if raw.contains("–") || raw.contains("-") {
                let nums = raw.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
                if nums.count >= 2 {
                    return resolved == .japanese ? "\(nums[0])–\(nums[1])年" : "\(nums[0])–\(nums[1])"
                }
            }
            return resolved == .japanese ? "\(num)年" : "\(num)"
        }

        // Century / range strings like "13 世紀" / "西元前 3 世紀" / "19 世紀初" / "1530 年代"
        if raw.contains("世紀") {
            let nums = raw.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            let isBCE = raw.contains("西元前")
            if nums.count == 2 {
                return resolved == .japanese
                    ? "\(isBCE ? "紀元前" : "")\(nums[0])〜\(nums[1])世紀"
                    : "\(nums[0])th–\(nums[1])th c.\(isBCE ? " BCE" : "")"
            } else if let c = nums.first, let ci = Int(c) {
                if resolved == .japanese {
                    return "\(isBCE ? "紀元前" : "")\(ci)世紀"
                }
                let suffix: String
                switch ci % 100 {
                case 11, 12, 13: suffix = "th"
                default:
                    switch ci % 10 {
                    case 1: suffix = "st"
                    case 2: suffix = "nd"
                    case 3: suffix = "rd"
                    default: suffix = "th"
                    }
                }
                return "\(ci)\(suffix) c.\(isBCE ? " BCE" : "")"
            }
        }

        if raw.contains("年代") {
            let nums = raw.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if let d = nums.first {
                return resolved == .japanese ? "\(d)年代" : "\(d)s"
            }
        }

        // Fallback: strip Chinese suffixes if digits exist
        if let firstDigitRange = raw.rangeOfCharacter(from: .decimalDigits) {
            let trimmed = raw[firstDigitRange.lowerBound...]
            let nums = trimmed.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
            if let y = nums.first, y.count >= 3 {
                return resolved == .japanese ? "\(y)年" : y
            }
        }
        return raw
    }
}
