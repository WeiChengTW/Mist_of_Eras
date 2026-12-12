import Foundation

/// Five-tier museum seal classification sharing unified vermilion aesthetics while distinguishing heritage prestige.
public enum SealGrade: String, Sendable, Codable, Hashable, CaseIterable, Identifiable {
    case worldHeritage
    case nationalMonument
    case municipalMonument
    case historicBuilding
    case passportStamp

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .worldHeritage: return "世界遺產"
        case .nationalMonument: return "國定古蹟"
        case .municipalMonument: return "市定古蹟"
        case .historicBuilding: return "歷史建築"
        case .passportStamp: return "旅人戳記"
        }
    }

    public var shortTag: String {
        displayName
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var formTitle: String {
        switch self {
        case .worldHeritage: return "八角御璽印"
        case .nationalMonument: return "重框大方印"
        case .municipalMonument: return "點陣古典圓印"
        case .historicBuilding: return "書卷橢圓藏書印"
        case .passportStamp: return "雙環旅人郵戳印"
        }
    }
}
