import Foundation
import MapKit
import MistCore

/// Selectable historical map overlay layers revealing Taiwan's past cartography beneath cleared fog.
public enum HistoricalMapLayer: String, CaseIterable, Identifiable, Sendable, Codable {
    case modern
    case taiwan1904FortMap
    case taiwan1921Topographic
    case taiwan1945CityPlan

    public var id: String { rawValue }

    // ponytail: 中研院圖磚授權確認前只在 DEBUG 開放；拿到書面授權後改成 true
    #if DEBUG
    public static let isAvailable = true
    #else
    public static let isAvailable = false
    #endif

    public var displayName: String {
        switch self {
        case .modern: return "現代底圖"
        case .taiwan1904FortMap: return "1904 臺灣堡圖"
        case .taiwan1921Topographic: return "1921 日治地形圖"
        case .taiwan1945CityPlan: return "1945 美軍城市圖"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var yearTag: String {
        switch self {
        case .modern: return "現代"
        case .taiwan1904FortMap: return "1904"
        case .taiwan1921Topographic: return "1921"
        case .taiwan1945CityPlan: return "1945"
        }
    }

    public func yearTag(for lang: AppLanguage) -> String {
        self == .modern ? L10n.tr(yearTag, lang: lang) : yearTag
    }

    public var subtitle: String {
        switch self {
        case .modern:
            return "Apple MapKit 現代標準地圖（不疊加歷史圖磚）"
        case .taiwan1904FortMap:
            return "明治版二萬分之一臺灣堡圖（呈現清末至日治初期街廓）"
        case .taiwan1921Topographic:
            return "大正時期二萬五千分之一地形圖（見證鐵路與市區改正）"
        case .taiwan1945CityPlan:
            return "1945 年美軍測繪臺灣主要城市平面圖"
        }
    }

    public func subtitle(for lang: AppLanguage) -> String {
        L10n.tr(subtitle, lang: lang)
    }

    public var attributionText: String {
        switch self {
        case .modern:
            return "Apple Maps"
        case .taiwan1904FortMap, .taiwan1921Topographic, .taiwan1945CityPlan:
            return "中央研究院人社中心 GIS 專題中心・臺灣百年歷史地圖"
        }
    }

    public func attributionText(for lang: AppLanguage) -> String {
        self == .modern ? attributionText : L10n.tr(attributionText, lang: lang)
    }

    public var licenseReminder: String? {
        switch self {
        case .modern:
            return nil
        case .taiwan1904FortMap, .taiwan1921Topographic, .taiwan1945CityPlan:
            return "圖磚取自中研院臺灣百年歷史地圖 WMTS，正式上架前請確認學術／商業授權規範。"
        }
    }

    public func licenseReminder(for lang: AppLanguage) -> String? {
        licenseReminder.map { L10n.tr($0, lang: lang) }
    }

    /// XYZ slippy-map tile URL template for `MKTileOverlay`, or `nil` for `.modern`.
    public var tileURLTemplate: String? {
        switch self {
        case .modern:
            return nil
        case .taiwan1904FortMap:
            return "https://gis.sinica.edu.tw/tileserver/file-exists.php?img=JM20K_1904-jpg-{z}-{x}-{y}"
        case .taiwan1921Topographic:
            return "https://gis.sinica.edu.tw/tileserver/file-exists.php?img=JM25K_1921-jpg-{z}-{x}-{y}"
        case .taiwan1945CityPlan:
            return "https://gis.sinica.edu.tw/tileserver/file-exists.php?img=AMCityPlan_1945-png-{z}-{x}-{y}"
        }
    }
}

/// MapKit tile overlay configured for Academia Sinica's historical map WMTS tiles (`z = 8...16`).
///
/// Always inserted below `FogOverlay` so unexplored regions stay shrouded in mist while
/// cleared paths reveal historical cartography underneath.
public final class HistoricalMapTileOverlay: MKTileOverlay {
    public let layer: HistoricalMapLayer

    public init(layer: HistoricalMapLayer) {
        self.layer = layer
        super.init(urlTemplate: layer.tileURLTemplate)
        self.minimumZ = 8
        self.maximumZ = 16
        self.canReplaceMapContent = false
        self.tileSize = CGSize(width: 256, height: 256)
    }
}
