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

    private final class TileMemoryCache: @unchecked Sendable {
        let storage: NSCache<NSString, NSData>

        init() {
            let cache = NSCache<NSString, NSData>()
            cache.countLimit = 400
            cache.totalCostLimit = 48 * 1024 * 1024
            self.storage = cache
        }
    }

    private enum TileLoadError: Error {
        case invalidTileURL
        case invalidHTTPStatus(Int)
        case invalidImagePayload
    }

    private static let tileCache = TileMemoryCache()
    private static let retryDelaysSeconds: [Double] = [0.35, 0.8, 1.5]
    private static let tileSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpMaximumConnectionsPerHost = 4
        config.timeoutIntervalForRequest = 12
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpAdditionalHeaders = [
            "User-Agent": "MistOfEras/1.0 (iOS; HistoricalMapTileLoader)"
        ]
        config.urlCache = URLCache(
            memoryCapacity: 32 * 1024 * 1024,
            diskCapacity: 128 * 1024 * 1024
        )
        return URLSession(configuration: config)
    }()

    public init(layer: HistoricalMapLayer) {
        self.layer = layer
        super.init(urlTemplate: layer.tileURLTemplate)
        self.minimumZ = 8
        self.maximumZ = 16
        self.canReplaceMapContent = false
        self.tileSize = CGSize(width: 256, height: 256)
    }

    public override func loadTile(
        at path: MKTileOverlayPath,
        result: @escaping @Sendable (Data?, (any Error)?) -> Void
    ) {
        guard layer != .modern else {
            result(nil, TileLoadError.invalidTileURL)
            return
        }

        let cacheKey = "\(layer.rawValue)/\(path.z)/\(path.x)/\(path.y)" as NSString
        if let cached = Self.tileCache.storage.object(forKey: cacheKey) {
            result(Data(referencing: cached), nil)
            return
        }

        let tileURL = url(forTilePath: path)
        Task {
            do {
                let data = try await Self.fetchValidTileData(from: tileURL)
                Self.tileCache.storage.setObject(data as NSData, forKey: cacheKey, cost: data.count)
                result(data, nil)
            } catch {
                result(nil, error)
            }
        }
    }

    private static func fetchValidTileData(from url: URL) async throws -> Data {
        var lastError: any Error = TileLoadError.invalidTileURL

        for attempt in 0...retryDelaysSeconds.count {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            request.cachePolicy = attempt == 0 ? .returnCacheDataElseLoad : .reloadIgnoringLocalCacheData

            do {
                let (data, response) = try await tileSession.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw TileLoadError.invalidHTTPStatus(-1)
                }
                guard http.statusCode == 200 else {
                    throw TileLoadError.invalidHTTPStatus(http.statusCode)
                }
                guard isValidImageData(data) else {
                    tileSession.configuration.urlCache?.removeCachedResponse(for: request)
                    throw TileLoadError.invalidImagePayload
                }
                return data
            } catch {
                lastError = error
                if attempt < retryDelaysSeconds.count {
                    let delaySeconds = retryDelaysSeconds[attempt]
                    try? await Task.sleep(for: .seconds(delaySeconds))
                }
            }
        }

        throw lastError
    }

    private static func isValidImageData(_ data: Data) -> Bool {
        guard data.count >= 32 else { return false }
        let isJPEG = data.starts(with: [0xFF, 0xD8])
        let isPNG = data.starts(with: [0x89, 0x50, 0x4E, 0x47])
        return isJPEG || isPNG
    }
}
