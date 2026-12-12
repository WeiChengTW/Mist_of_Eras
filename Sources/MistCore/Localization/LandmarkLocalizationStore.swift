import Foundation

/// Localized copy record for one landmark in one language (`en` or `ja`).
public struct LandmarkLocalizedCopy: Codable, Sendable, Hashable {
    public let n: String?
    public let sub: String?
    public let s: String?
    public let f: String?

    public init(n: String? = nil, sub: String? = nil, s: String? = nil, f: String? = nil) {
        self.n = n
        self.sub = sub
        self.s = s
        self.f = f
    }
}

/// Thread-safe, lazy-loaded localized landmark catalog backed by `Resources/landmarks_i18n.json`.
public final class LandmarkLocalizationStore: Sendable {
    public static let shared = LandmarkLocalizationStore()

    private let lock = NSLock()
    private nonisolated(unsafe) var loadedTable: [String: [String: LandmarkLocalizedCopy]]?

    public init() {}

    public func entry(for landmarkID: String, language: AppLanguage) -> LandmarkLocalizedCopy? {
        let resolved = language.resolved
        guard resolved != .traditionalChinese else { return nil }
        let table = loadIfNeeded()
        return table[landmarkID]?[resolved.languageCode]
    }

    public var loadedCount: Int {
        loadIfNeeded().count
    }

    private func loadIfNeeded() -> [String: [String: LandmarkLocalizedCopy]] {
        lock.lock()
        defer { lock.unlock() }
        if let loadedTable {
            return loadedTable
        }

        var candidates: [Bundle] = [Bundle.main]
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif
        for bundle in candidates {
            if let url = bundle.url(forResource: "landmarks_i18n", withExtension: "json")
                ?? bundle.url(forResource: "landmarks_i18n", withExtension: "json", subdirectory: "Resources"),
               let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([String: [String: LandmarkLocalizedCopy]].self, from: data) {
                loadedTable = decoded
                return decoded
            }
        }
        loadedTable = [:]
        return [:]
    }
}

public extension HistoricalLandmark {
    func localizedName(for lang: AppLanguage) -> String {
        if let copy = LandmarkLocalizationStore.shared.entry(for: id, language: lang),
           let n = copy.n, !n.isEmpty {
            return n
        }
        return name
    }

    func localizedSubtitle(for lang: AppLanguage) -> String {
        let resolved = lang.resolved
        if resolved == .traditionalChinese {
            return subtitle
        }
        if let copy = LandmarkLocalizationStore.shared.entry(for: id, language: resolved),
           let sub = copy.sub, !sub.isEmpty {
            return sub
        }
        if id.hasPrefix("whc-") {
            let localizedCtry = localizedCountry(for: resolved)
            switch resolved {
            case .english: return "UNESCO World Heritage · \(localizedCtry)"
            case .japanese: return "UNESCO 世界遺産・\(localizedCtry)"
            default: return subtitle
            }
        }
        return subtitle
    }

    func localizedSummary(for lang: AppLanguage) -> String {
        if let copy = LandmarkLocalizationStore.shared.entry(for: id, language: lang),
           let s = copy.s, !s.isEmpty {
            return s
        }
        return summary
    }

    func localizedFullStory(for lang: AppLanguage) -> String {
        if let copy = LandmarkLocalizationStore.shared.entry(for: id, language: lang) {
            if let f = copy.f, !f.isEmpty {
                return f
            }
            if let s = copy.s, !s.isEmpty {
                return s
            }
        }
        return fullStory
    }

    func localizedYearBuilt(for lang: AppLanguage) -> String {
        L10n.formatYearBuilt(yearBuilt, numeric: yearBuiltNumeric, lang: lang)
    }

    func localizedCountry(for lang: AppLanguage) -> String {
        L10n.countryName(country, lang: lang)
    }

    func localizedContinent(for lang: AppLanguage) -> String {
        L10n.continentName(continent, lang: lang)
    }

    func localizedCategory(for lang: AppLanguage) -> String? {
        guard let category else { return nil }
        let resolved = lang.resolved
        if resolved == .traditionalChinese { return category }
        if category == "UNESCO 世界遺產" {
            return resolved == .japanese ? "UNESCO 世界遺産" : "UNESCO World Heritage"
        }
        return L10n.tr(category, lang: resolved)
    }

    func localizedCertificateTitle(for lang: AppLanguage) -> String {
        let resolved = lang.resolved
        if resolved == .traditionalChinese {
            return certificateTitle
        }
        let locName = localizedName(for: resolved)
        switch resolved {
        case .english:
            return "\(locName) Heritage Certification"
        case .japanese:
            return "\(locName) 歴史遺産認定書"
        default:
            return certificateTitle
        }
    }
}
