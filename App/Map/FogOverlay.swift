import Foundation
import MapKit
import MistCore
import UIKit

/// Visual brush style for the boundary where explored paths meet unexplored fog.
public enum FogEdgeStyle: String, CaseIterable, Identifiable, Sendable, Codable {
    /// Classical engraved halftone dot-matrix stipple edge.
    case stippledDotMatrix
    /// Smooth radial feathered mist gradient.
    case softFeathered

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .stippledDotMatrix: return "古典點陣"
        case .softFeathered: return "柔和羽化"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var subtitle: String {
        switch self {
        case .stippledDotMatrix: return "古典銅版畫半調網點漸隱邊緣"
        case .softFeathered: return "細膩霧氣暈染羽化邊緣"
        }
    }

    public func subtitle(for lang: AppLanguage) -> String {
        L10n.tr(subtitle, lang: lang)
    }
}

/// Complete map-layer color palette enabling seamless Dark/Light appearance and multi-theme switching.
public struct MapThemePalette: Equatable, @unchecked Sendable {
    public var fogColor: UIColor
    public var trailColor: UIColor
    public var previewRouteColor: UIColor
    public var playerCoreColor: UIColor
    public var playerAccentColor: UIColor
    public var visitHeatBaseColor: UIColor
    public var visitHeatPeakColor: UIColor
    public var unlockedLandmarkAccentColor: UIColor
    public var unlockedLandmarkBorderColor: UIColor
    public var unlockedLandmarkIconTint: UIColor
    public var lockedLandmarkBackgroundColor: UIColor
    public var lockedLandmarkBorderColor: UIColor
    public var pillBackgroundColor: UIColor
    public var pillTextColor: UIColor

    public init(
        fogColor: UIColor = UIColor(red: 0.047, green: 0.075, blue: 0.129, alpha: 0.82),
        trailColor: UIColor = UIColor(red: 0.965, green: 0.847, blue: 0.569, alpha: 0.92),
        previewRouteColor: UIColor = UIColor(red: 0.847, green: 0.698, blue: 0.427, alpha: 0.65),
        playerCoreColor: UIColor = UIColor(red: 0.255, green: 0.725, blue: 0.588, alpha: 1.0),
        playerAccentColor: UIColor = UIColor(red: 0.965, green: 0.847, blue: 0.569, alpha: 1.0),
        visitHeatBaseColor: UIColor = UIColor(red: 0.847, green: 0.698, blue: 0.427, alpha: 1.0),
        visitHeatPeakColor: UIColor = UIColor(red: 0.980, green: 0.650, blue: 0.220, alpha: 1.0),
        unlockedLandmarkAccentColor: UIColor = UIColor(red: 0.847, green: 0.698, blue: 0.427, alpha: 1.0),
        unlockedLandmarkBorderColor: UIColor = UIColor(red: 0.965, green: 0.847, blue: 0.569, alpha: 1.0),
        unlockedLandmarkIconTint: UIColor = UIColor(red: 0.120, green: 0.095, blue: 0.075, alpha: 1.0),
        lockedLandmarkBackgroundColor: UIColor = UIColor(red: 0.110, green: 0.155, blue: 0.240, alpha: 0.92),
        lockedLandmarkBorderColor: UIColor = UIColor(red: 0.769, green: 0.808, blue: 0.867, alpha: 0.55),
        pillBackgroundColor: UIColor = UIColor(red: 0.065, green: 0.095, blue: 0.160, alpha: 0.88),
        pillTextColor: UIColor = UIColor(red: 0.961, green: 0.929, blue: 0.859, alpha: 1.0)
    ) {
        self.fogColor = fogColor
        self.trailColor = trailColor
        self.previewRouteColor = previewRouteColor
        self.playerCoreColor = playerCoreColor
        self.playerAccentColor = playerAccentColor
        self.visitHeatBaseColor = visitHeatBaseColor
        self.visitHeatPeakColor = visitHeatPeakColor
        self.unlockedLandmarkAccentColor = unlockedLandmarkAccentColor
        self.unlockedLandmarkBorderColor = unlockedLandmarkBorderColor
        self.unlockedLandmarkIconTint = unlockedLandmarkIconTint
        self.lockedLandmarkBackgroundColor = lockedLandmarkBackgroundColor
        self.lockedLandmarkBorderColor = lockedLandmarkBorderColor
        self.pillBackgroundColor = pillBackgroundColor
        self.pillTextColor = pillTextColor
    }

    /// Default museum night-mist & antique gold palette for Dark Mode.
    public static let archivalDark = MapThemePalette()

    /// Warm sunlit parchment-mist & burnished bronze palette for Light Mode.
    public static let archivalLight = MapThemePalette(
        fogColor: UIColor(red: 0.835, green: 0.800, blue: 0.725, alpha: 0.80),
        trailColor: UIColor(red: 0.710, green: 0.435, blue: 0.145, alpha: 0.92),
        previewRouteColor: UIColor(red: 0.550, green: 0.360, blue: 0.165, alpha: 0.65),
        playerCoreColor: UIColor(red: 0.125, green: 0.530, blue: 0.420, alpha: 1.0),
        playerAccentColor: UIColor(red: 0.760, green: 0.530, blue: 0.200, alpha: 1.0),
        visitHeatBaseColor: UIColor(red: 0.780, green: 0.540, blue: 0.210, alpha: 1.0),
        visitHeatPeakColor: UIColor(red: 0.750, green: 0.260, blue: 0.170, alpha: 1.0),
        unlockedLandmarkAccentColor: UIColor(red: 0.790, green: 0.560, blue: 0.230, alpha: 1.0),
        unlockedLandmarkBorderColor: UIColor(red: 0.960, green: 0.865, blue: 0.620, alpha: 1.0),
        unlockedLandmarkIconTint: UIColor(red: 0.985, green: 0.965, blue: 0.920, alpha: 1.0),
        lockedLandmarkBackgroundColor: UIColor(red: 0.945, green: 0.915, blue: 0.855, alpha: 0.92),
        lockedLandmarkBorderColor: UIColor(red: 0.460, green: 0.390, blue: 0.310, alpha: 0.60),
        pillBackgroundColor: UIColor(red: 0.975, green: 0.955, blue: 0.905, alpha: 0.92),
        pillTextColor: UIColor(red: 0.165, green: 0.130, blue: 0.095, alpha: 1.0)
    )
}

/// Thread-safe `MKOverlay` representing the unexplored historical fog-of-war layer across the world map.
///
/// Internally indexes explored `ExploredCell` records (including `visitCount` / `VisitDepthLevel`)
/// in coarse spatial buckets so `FogOverlayRenderer` can query only the cells intersecting
/// the visible `MKMapRect` in constant/local time.
public final class FogOverlay: NSObject, MKOverlay, @unchecked Sendable {

    public static let defaultCoarseZoom: Int = 14

    public let zoomLevel: Int
    public let coarseZoom: Int

    private let lock = NSLock()
    private var exploredCellsMap: [FogTileKey: ExploredCell] = [:]
    private var spatialBuckets: [FogTileKey: [FogTileKey]] = [:]
    private var _fogColor: UIColor
    private var _visitHeatBaseColor: UIColor
    private var _visitHeatPeakColor: UIColor
    private var _showsVisitDepthHeat: Bool
    private var _edgeStyle: FogEdgeStyle

    // MARK: - MKOverlay

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: 0, longitude: 0)
    }

    public var boundingMapRect: MKMapRect {
        MKMapRect.world
    }

    public func intersects(_ mapRect: MKMapRect) -> Bool {
        true
    }

    // MARK: - Styling

    /// Base color of the unexplored mist veil.
    public var fogColor: UIColor {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _fogColor
        }
        set {
            lock.lock()
            _fogColor = newValue
            lock.unlock()
        }
    }

    /// Base color for moderately revisited paths (`familiar` / `wellTrodden`).
    public var visitHeatBaseColor: UIColor {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _visitHeatBaseColor
        }
        set {
            lock.lock()
            _visitHeatBaseColor = newValue
            lock.unlock()
        }
    }

    /// Peak color for heavily revisited paths (`legendaryRegular`).
    public var visitHeatPeakColor: UIColor {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _visitHeatPeakColor
        }
        set {
            lock.lock()
            _visitHeatPeakColor = newValue
            lock.unlock()
        }
    }

    /// Whether revisited cells (`visitCount >= 2`) show a warm familiarity glow.
    public var showsVisitDepthHeat: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _showsVisitDepthHeat
        }
        set {
            lock.lock()
            _showsVisitDepthHeat = newValue
            lock.unlock()
        }
    }

    /// Boundary brush style used when carving explored clearings out of the mist.
    public var edgeStyle: FogEdgeStyle {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _edgeStyle
        }
        set {
            lock.lock()
            _edgeStyle = newValue
            lock.unlock()
        }
    }

    /// Current total number of explored grid cells tracked by this overlay.
    public var exploredCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return exploredCellsMap.count
    }

    // MARK: - Initialization

    public init(
        exploredCells: [FogTileKey: ExploredCell] = [:],
        zoomLevel: Int = WebMercatorProjection.defaultZoom,
        fogColor: UIColor = MapThemePalette.archivalDark.fogColor,
        visitHeatBaseColor: UIColor = MapThemePalette.archivalDark.visitHeatBaseColor,
        visitHeatPeakColor: UIColor = MapThemePalette.archivalDark.visitHeatPeakColor,
        showsVisitDepthHeat: Bool = true,
        edgeStyle: FogEdgeStyle = .stippledDotMatrix
    ) {
        self.zoomLevel = zoomLevel
        self.coarseZoom = min(zoomLevel, Self.defaultCoarseZoom)
        self._fogColor = fogColor
        self._visitHeatBaseColor = visitHeatBaseColor
        self._visitHeatPeakColor = visitHeatPeakColor
        self._showsVisitDepthHeat = showsVisitDepthHeat
        self._edgeStyle = edgeStyle
        super.init()
        replaceExploredCells(exploredCells)
    }

    public convenience init(
        exploredTiles: Set<FogTileKey>,
        zoomLevel: Int = WebMercatorProjection.defaultZoom,
        fogColor: UIColor = MapThemePalette.archivalDark.fogColor,
        visitHeatBaseColor: UIColor = MapThemePalette.archivalDark.visitHeatBaseColor,
        visitHeatPeakColor: UIColor = MapThemePalette.archivalDark.visitHeatPeakColor,
        showsVisitDepthHeat: Bool = true,
        edgeStyle: FogEdgeStyle = .stippledDotMatrix
    ) {
        let cells = Dictionary(uniqueKeysWithValues: exploredTiles.map { ($0, ExploredCell(key: $0)) })
        self.init(
            exploredCells: cells,
            zoomLevel: zoomLevel,
            fogColor: fogColor,
            visitHeatBaseColor: visitHeatBaseColor,
            visitHeatPeakColor: visitHeatPeakColor,
            showsVisitDepthHeat: showsVisitDepthHeat,
            edgeStyle: edgeStyle
        )
    }

    // MARK: - Mutations (Return Dirty MKMapRect for Incremental Redraw)

    /// Replaces the entire explored cell dictionary (e.g., on initial load or progress reset).
    public func replaceExploredCells(_ cells: [FogTileKey: ExploredCell]) {
        lock.lock()
        exploredCellsMap = cells
        spatialBuckets.removeAll(keepingCapacity: true)
        for key in cells.keys {
            let bucket = coarseKey(for: key)
            spatialBuckets[bucket, default: []].append(key)
        }
        lock.unlock()
    }

    /// Replaces the entire explored set from raw tile keys (`visitCount = 1`).
    public func replaceExploredTiles(_ tiles: Set<FogTileKey>) {
        let cells = Dictionary(uniqueKeysWithValues: tiles.map { ($0, ExploredCell(key: $0)) })
        replaceExploredCells(cells)
    }

    /// Replaces the entire explored cell dictionary and optionally triggers a renderer refresh.
    public func refreshCells(_ cells: [FogTileKey: ExploredCell], on renderer: FogOverlayRenderer? = nil) {
        lock.lock()
        let prev = exploredCellsMap
        lock.unlock()

        replaceExploredCells(cells)

        guard let renderer else { return }
        if prev.count == cells.count && prev == cells {
            return
        }
        var changedKeys: [FogTileKey] = []
        for key in prev.keys where cells[key] == nil {
            changedKeys.append(key)
        }
        for (key, cell) in cells {
            if let old = prev[key] {
                if old.visitCount != cell.visitCount {
                    changedKeys.append(key)
                }
            } else {
                changedKeys.append(key)
            }
        }
        if changedKeys.isEmpty || changedKeys.count > 2_000 {
            renderer.refreshAll()
        } else {
            renderer.refreshTiles(changedKeys)
        }
    }

    /// Incrementally inserts or updates explored cells (including `visitCount` upgrades),
    /// returning the padded dirty `MKMapRect` and optionally refreshing `renderer`.
    @discardableResult
    public func upsertExploredCells(_ cells: [ExploredCell], on renderer: FogOverlayRenderer? = nil) -> MKMapRect? {
        guard !cells.isEmpty else { return nil }

        lock.lock()
        var dirtyKeys: [FogTileKey] = []
        dirtyKeys.reserveCapacity(cells.count)
        for cell in cells {
            if let existing = exploredCellsMap[cell.key] {
                if existing.visitCount != cell.visitCount {
                    exploredCellsMap[cell.key] = cell
                    dirtyKeys.append(cell.key)
                }
            } else {
                exploredCellsMap[cell.key] = cell
                let bucket = coarseKey(for: cell.key)
                spatialBuckets[bucket, default: []].append(cell.key)
                dirtyKeys.append(cell.key)
            }
        }
        lock.unlock()

        guard !dirtyKeys.isEmpty else { return nil }
        let dirtyRect = dirtyMapRect(for: dirtyKeys)
        if let renderer, let dirtyRect {
            renderer.setNeedsDisplay(dirtyRect)
        }
        return dirtyRect
    }

    /// Incrementally adds newly cleared tiles (`visitCount = 1`) and returns the padded dirty `MKMapRect`.
    @discardableResult
    public func addExploredTiles(_ tiles: [FogTileKey]) -> MKMapRect? {
        guard !tiles.isEmpty else { return nil }
        return upsertExploredCells(tiles.map { ExploredCell(key: $0) })
    }

    /// Computes a padded `MKMapRect` enclosing `tiles` (including feather bleed margin).
    public func dirtyMapRect(for tiles: [FogTileKey]) -> MKMapRect? {
        guard let first = tiles.first else { return nil }
        var unionRect = CoordinateConverter.mapRect(for: first)
        for key in tiles.dropFirst() {
            unionRect = unionRect.union(CoordinateConverter.mapRect(for: key))
        }
        let sampleRect = CoordinateConverter.mapRect(for: first)
        let pad = max(sampleRect.width, sampleRect.height) * 2.5
        return unionRect.insetBy(dx: -pad, dy: -pad).intersection(MKMapRect.world)
    }

    // MARK: - Thread-Safe Viewport Query for Renderer

    /// Returns all explored `ExploredCell`s intersecting `mapRect` (expanded by `paddingTiles` for feather overlap).
    public func visibleExploredCells(in mapRect: MKMapRect, paddingTiles: Int = 2) -> [ExploredCell] {
        let fineBoundsList = CoordinateConverter.visibleTileBounds(
            for: mapRect,
            zoom: zoomLevel,
            paddingTiles: paddingTiles
        )
        guard !fineBoundsList.isEmpty else { return [] }

        let coarseBoundsList = CoordinateConverter.visibleTileBounds(
            for: mapRect,
            zoom: coarseZoom,
            paddingTiles: 1
        )
        let totalCoarseTiles = coarseBoundsList.reduce(0) { $0 + $1.tileCount }

        lock.lock()
        defer { lock.unlock() }

        guard !exploredCellsMap.isEmpty else { return [] }

        var result: [ExploredCell] = []

        if totalCoarseTiles > spatialBuckets.count {
            for (bucketKey, candidates) in spatialBuckets {
                guard coarseBoundsList.contains(where: { $0.contains(bucketKey) }) else { continue }
                for key in candidates where fineBoundsList.contains(where: { $0.contains(key) }) {
                    if let cell = exploredCellsMap[key] {
                        result.append(cell)
                    }
                }
            }
        } else {
            for coarseBounds in coarseBoundsList {
                for cx in coarseBounds.xRange {
                    for cy in coarseBounds.yRange {
                        let bucketKey = FogTileKey(zoom: coarseZoom, x: cx, y: cy)
                        guard let candidates = spatialBuckets[bucketKey] else { continue }
                        for key in candidates where fineBoundsList.contains(where: { $0.contains(key) }) {
                            if let cell = exploredCellsMap[key] {
                                result.append(cell)
                            }
                        }
                    }
                }
            }
        }
        return result
    }

    /// Returns all explored `FogTileKey`s intersecting `mapRect`.
    public func visibleExploredTiles(in mapRect: MKMapRect, paddingTiles: Int = 2) -> [FogTileKey] {
        visibleExploredCells(in: mapRect, paddingTiles: paddingTiles).map(\.key)
    }

    // MARK: - Helpers

    private func coarseKey(for key: FogTileKey) -> FogTileKey {
        let shift = max(0, key.zoom - coarseZoom)
        return FogTileKey(
            zoom: coarseZoom,
            x: key.x >> shift,
            y: key.y >> shift
        )
    }
}
