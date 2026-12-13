import CoreLocation
import Foundation
import MapKit
import MistCore
import SwiftUI
import UIKit

/// Visual map base style for `ExplorationMapView`.
public enum MapAppearanceStyle: String, CaseIterable, Identifiable, Sendable {
    case darkMuted
    case lightMuted
    case standard
    case satelliteHybrid

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .darkMuted: return "夜霧高對比"
        case .lightMuted: return "羊皮紙淺色"
        case .standard: return "標準適應"
        case .satelliteHybrid: return "衛星實景"
        }
    }
}

/// One-shot camera navigation directive passed from SwiftUI to `ExplorationMapView`.
public struct MapCameraCommand: Equatable, Identifiable, Sendable {
    public enum Target: Equatable, Sendable {
        case coordinate(GeoCoordinate, spanMeters: Double)
        case landmark(HistoricalLandmark, spanMeters: Double)
        case userLocation(spanMeters: Double)
        case route(VirtualRoute)
    }

    public let id: UUID
    public let target: Target
    public let animated: Bool

    public init(id: UUID = UUID(), target: Target, animated: Bool = true) {
        self.id = id
        self.target = target
        self.animated = animated
    }

    public static func focusPlayer(spanMeters: Double = 380, animated: Bool = true) -> MapCameraCommand {
        MapCameraCommand(target: .userLocation(spanMeters: spanMeters), animated: animated)
    }

    public static func flyToLandmark(
        _ landmark: HistoricalLandmark,
        spanMeters: Double = 350,
        animated: Bool = true
    ) -> MapCameraCommand {
        MapCameraCommand(target: .landmark(landmark, spanMeters: spanMeters), animated: animated)
    }

    public static func focusCoordinate(
        _ coordinate: GeoCoordinate,
        spanMeters: Double = 800,
        animated: Bool = true
    ) -> MapCameraCommand {
        MapCameraCommand(target: .coordinate(coordinate, spanMeters: spanMeters), animated: animated)
    }

    public static func fitRoute(_ route: VirtualRoute, animated: Bool = true) -> MapCameraCommand {
        MapCameraCommand(target: .route(route), animated: animated)
    }
}

/// Controls how historical landmark pins scale and cluster across zoom levels.
public enum LandmarkDisplayDensity: String, CaseIterable, Identifiable, Sendable, Codable {
    /// Featured (14) and unlocked landmarks always remain visible unclustered;
    /// standard landmarks progressively reveal by viewport zoom and heritage priority.
    case smart
    /// Shows only featured (14) and unlocked landmarks with zero standard pin clutter.
    case featuredAndUnlockedOnly
    /// Shows all 2,300+ landmarks using native MapKit clustering circles.
    case allClustered

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .smart: return "智慧分級（預設）"
        case .featuredAndUnlockedOnly: return "僅精選與已解鎖"
        case .allClustered: return "全部顯示（含聚合）"
        }
    }

    public var subtitle: String {
        switch self {
        case .smart: return "精選與已解鎖常駐顯示，其餘依放大倍率漸進呈現"
        case .featuredAndUnlockedOnly: return "僅顯示 14 座精選古蹟與已解鎖徽章，版面最純淨"
        case .allClustered: return "以圓形聚合數字顯示全台 2,300+ 座古蹟密度"
        }
    }
}

/// Interactive `MKMapView` wrapper rendering the Web Mercator fog-of-war overlay,
/// stippled/feathered fog edges, visit-depth heat, exploration trail, pulsing explorer beacon,
/// historical landmark medallions, era timeline atmosphere filtering, and GPS drift eraser mode.
public struct ExplorationMapView: UIViewRepresentable {

    public let exploredTiles: Set<FogTileKey>
    public let exploredCells: [FogTileKey: ExploredCell]?
    public let fogIncrementalRevision: Int
    public let fogIncrementalCells: [ExploredCell]
    public let fogFullRefreshRevision: Int
    public let showsVisitDepthHeat: Bool
    public let fogEdgeStyle: FogEdgeStyle
    public let routePoints: [RoutePoint]
    public let landmarks: [HistoricalLandmark]
    public let unlockedLandmarkIDs: Set<String>
    public let playerCoordinate: GeoCoordinate?
    public let playerHeadingDegrees: Double
    public let previewRoute: VirtualRoute?

    @Binding public var isFollowingUser: Bool
    @Binding public var cameraCommand: MapCameraCommand?

    public let mapStyle: MapAppearanceStyle
    public let historicalMapLayer: HistoricalMapLayer
    public let historicalMapOpacity: Double
    public let landmarkDensity: LandmarkDisplayDensity
    public let themePalette: MapThemePalette
    public let selectedEraFilter: HistoricalEra?
    public let isEraserMode: Bool
    public let eraserRadiusMeters: Double
    public let onBeginEraseStroke: (() -> Void)?
    public let onEraseCoordinate: ((GeoCoordinate) -> Void)?
    public let onEndEraseStroke: (() -> Void)?
    public let flights: [FlightRecord]
    public let initialRegion: MKCoordinateRegion?
    public let onRegionDidChange: ((MKCoordinateRegion) -> Void)?
    public let onSelectLandmark: (HistoricalLandmark) -> Void

    public init(
        exploredTiles: Set<FogTileKey>,
        exploredCells: [FogTileKey: ExploredCell]? = nil,
        fogIncrementalRevision: Int = 0,
        fogIncrementalCells: [ExploredCell] = [],
        fogFullRefreshRevision: Int = 0,
        showsVisitDepthHeat: Bool = true,
        fogEdgeStyle: FogEdgeStyle = .stippledDotMatrix,
        routePoints: [RoutePoint],
        landmarks: [HistoricalLandmark],
        unlockedLandmarkIDs: Set<String>,
        playerCoordinate: GeoCoordinate?,
        playerHeadingDegrees: Double = 0,
        previewRoute: VirtualRoute? = nil,
        isFollowingUser: Binding<Bool>,
        cameraCommand: Binding<MapCameraCommand?>,
        mapStyle: MapAppearanceStyle = .darkMuted,
        historicalMapLayer: HistoricalMapLayer = .modern,
        historicalMapOpacity: Double = 0.85,
        landmarkDensity: LandmarkDisplayDensity = .smart,
        fogColor: UIColor? = nil,
        trailColor: UIColor? = nil,
        visitHeatTintColor: UIColor? = nil,
        accentColor: UIColor? = nil,
        themePalette: MapThemePalette = .archivalDark,
        selectedEraFilter: HistoricalEra? = nil,
        isEraserMode: Bool = false,
        eraserRadiusMeters: Double = 65,
        onBeginEraseStroke: (() -> Void)? = nil,
        onEraseCoordinate: ((GeoCoordinate) -> Void)? = nil,
        onEndEraseStroke: (() -> Void)? = nil,
        flights: [FlightRecord] = [],
        initialRegion: MKCoordinateRegion? = nil,
        onRegionDidChange: ((MKCoordinateRegion) -> Void)? = nil,
        onSelectLandmark: @escaping (HistoricalLandmark) -> Void
    ) {
        self.exploredTiles = exploredTiles
        self.exploredCells = exploredCells
        self.fogIncrementalRevision = fogIncrementalRevision
        self.fogIncrementalCells = fogIncrementalCells
        self.fogFullRefreshRevision = fogFullRefreshRevision
        self.showsVisitDepthHeat = showsVisitDepthHeat
        self.fogEdgeStyle = fogEdgeStyle
        self.routePoints = routePoints
        self.landmarks = landmarks
        self.unlockedLandmarkIDs = unlockedLandmarkIDs
        self.playerCoordinate = playerCoordinate
        self.playerHeadingDegrees = playerHeadingDegrees
        self.previewRoute = previewRoute
        self._isFollowingUser = isFollowingUser
        self._cameraCommand = cameraCommand
        self.mapStyle = mapStyle
        self.historicalMapLayer = historicalMapLayer
        self.historicalMapOpacity = min(1.0, max(0.0, historicalMapOpacity))
        self.landmarkDensity = landmarkDensity

        var resolvedPalette = themePalette
        if let fogColor { resolvedPalette.fogColor = fogColor }
        if let trailColor { resolvedPalette.trailColor = trailColor }
        if let visitHeatTintColor {
            resolvedPalette.visitHeatBaseColor = visitHeatTintColor
            resolvedPalette.visitHeatPeakColor = Self.derivedPeakHeatColor(from: visitHeatTintColor)
        }
        if let accentColor {
            resolvedPalette.playerAccentColor = accentColor
            resolvedPalette.unlockedLandmarkAccentColor = accentColor
            resolvedPalette.unlockedLandmarkBorderColor = accentColor
            resolvedPalette.previewRouteColor = accentColor.withAlphaComponent(0.65)
        }
        self.themePalette = resolvedPalette
        self.selectedEraFilter = selectedEraFilter
        self.isEraserMode = isEraserMode
        self.eraserRadiusMeters = max(10, eraserRadiusMeters)
        self.onBeginEraseStroke = onBeginEraseStroke
        self.onEraseCoordinate = onEraseCoordinate
        self.onEndEraseStroke = onEndEraseStroke
        self.flights = flights
        self.initialRegion = initialRegion
        self.onRegionDidChange = onRegionDidChange
        self.onSelectLandmark = onSelectLandmark
    }

    /// Convenience initializer accepting raw coordinates when segment-break metadata is unavailable.
    public init(
        exploredTiles: Set<FogTileKey>,
        exploredCells: [FogTileKey: ExploredCell]? = nil,
        fogIncrementalRevision: Int = 0,
        fogIncrementalCells: [ExploredCell] = [],
        fogFullRefreshRevision: Int = 0,
        showsVisitDepthHeat: Bool = true,
        fogEdgeStyle: FogEdgeStyle = .stippledDotMatrix,
        routeCoordinates: [GeoCoordinate],
        landmarks: [HistoricalLandmark],
        unlockedLandmarkIDs: Set<String>,
        playerCoordinate: GeoCoordinate?,
        playerHeadingDegrees: Double = 0,
        previewRoute: VirtualRoute? = nil,
        isFollowingUser: Binding<Bool>,
        cameraCommand: Binding<MapCameraCommand?>,
        mapStyle: MapAppearanceStyle = .darkMuted,
        historicalMapLayer: HistoricalMapLayer = .modern,
        historicalMapOpacity: Double = 0.85,
        landmarkDensity: LandmarkDisplayDensity = .smart,
        fogColor: UIColor? = nil,
        trailColor: UIColor? = nil,
        visitHeatTintColor: UIColor? = nil,
        accentColor: UIColor? = nil,
        themePalette: MapThemePalette = .archivalDark,
        selectedEraFilter: HistoricalEra? = nil,
        isEraserMode: Bool = false,
        eraserRadiusMeters: Double = 65,
        onBeginEraseStroke: (() -> Void)? = nil,
        onEraseCoordinate: ((GeoCoordinate) -> Void)? = nil,
        onEndEraseStroke: (() -> Void)? = nil,
        flights: [FlightRecord] = [],
        initialRegion: MKCoordinateRegion? = nil,
        onRegionDidChange: ((MKCoordinateRegion) -> Void)? = nil,
        onSelectLandmark: @escaping (HistoricalLandmark) -> Void
    ) {
        self.init(
            exploredTiles: exploredTiles,
            exploredCells: exploredCells,
            fogIncrementalRevision: fogIncrementalRevision,
            fogIncrementalCells: fogIncrementalCells,
            fogFullRefreshRevision: fogFullRefreshRevision,
            showsVisitDepthHeat: showsVisitDepthHeat,
            fogEdgeStyle: fogEdgeStyle,
            routePoints: routeCoordinates.enumerated().map { index, coord in
                RoutePoint(coordinate: coord, startsNewSegment: index == 0)
            },
            landmarks: landmarks,
            unlockedLandmarkIDs: unlockedLandmarkIDs,
            playerCoordinate: playerCoordinate,
            playerHeadingDegrees: playerHeadingDegrees,
            previewRoute: previewRoute,
            isFollowingUser: isFollowingUser,
            cameraCommand: cameraCommand,
            mapStyle: mapStyle,
            historicalMapLayer: historicalMapLayer,
            historicalMapOpacity: historicalMapOpacity,
            landmarkDensity: landmarkDensity,
            fogColor: fogColor,
            trailColor: trailColor,
            visitHeatTintColor: visitHeatTintColor,
            accentColor: accentColor,
            themePalette: themePalette,
            selectedEraFilter: selectedEraFilter,
            isEraserMode: isEraserMode,
            eraserRadiusMeters: eraserRadiusMeters,
            onBeginEraseStroke: onBeginEraseStroke,
            onEraseCoordinate: onEraseCoordinate,
            onEndEraseStroke: onEndEraseStroke,
            flights: flights,
            initialRegion: initialRegion,
            onRegionDidChange: onRegionDidChange,
            onSelectLandmark: onSelectLandmark
        )
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.showsCompass = false
        mapView.showsScale = false
        mapView.showsUserLocation = false
        mapView.isPitchEnabled = true
        mapView.isRotateEnabled = true
        mapView.pointOfInterestFilter = .excludingAll

        applyMapStyle(mapStyle, to: mapView)

        let resolvedInitialRegion: MKCoordinateRegion
        if let initialRegion {
            resolvedInitialRegion = initialRegion
        } else {
            let initialCenter = playerCoordinate ?? GeoCoordinate(latitude: 25.04450, longitude: 121.51100)
            resolvedInitialRegion = MKCoordinateRegion(
                center: initialCenter.clLocationCoordinate,
                latitudinalMeters: 380,
                longitudinalMeters: 380
            )
        }
        mapView.setRegion(resolvedInitialRegion, animated: false)

        let effectiveFogColor = Self.eraFilteredFogColor(
            base: themePalette.fogColor,
            era: selectedEraFilter
        )

        let fogOverlay: FogOverlay
        if let exploredCells {
            fogOverlay = FogOverlay(
                exploredCells: exploredCells,
                fogColor: effectiveFogColor,
                visitHeatBaseColor: themePalette.visitHeatBaseColor,
                visitHeatPeakColor: themePalette.visitHeatPeakColor,
                showsVisitDepthHeat: showsVisitDepthHeat,
                edgeStyle: fogEdgeStyle
            )
            context.coordinator.lastExploredCells = exploredCells
        } else {
            fogOverlay = FogOverlay(
                exploredTiles: exploredTiles,
                fogColor: effectiveFogColor,
                visitHeatBaseColor: themePalette.visitHeatBaseColor,
                visitHeatPeakColor: themePalette.visitHeatPeakColor,
                showsVisitDepthHeat: showsVisitDepthHeat,
                edgeStyle: fogEdgeStyle
            )
            context.coordinator.lastExploredTiles = exploredTiles
        }
        context.coordinator.fogOverlay = fogOverlay
        context.coordinator.lastFogFullRefreshRevision = fogFullRefreshRevision
        context.coordinator.lastFogIncrementalRevision = fogIncrementalRevision
        context.coordinator.lastMapStyle = mapStyle
        context.coordinator.lastThemePalette = themePalette
        context.coordinator.lastEraFilter = selectedEraFilter
        mapView.addOverlay(fogOverlay, level: .aboveLabels)

        // Mount historical map layer strictly below FogOverlay so mist parts reveal history underneath.
        context.coordinator.syncHistoricalMapLayer(
            historicalMapLayer,
            opacity: historicalMapOpacity,
            on: mapView
        )

        context.coordinator.setupEraserTools(on: mapView, isActive: isEraserMode, radiusMeters: eraserRadiusMeters)

        context.coordinator.syncLandmarks(
            landmarks,
            unlockedIDs: unlockedLandmarkIDs,
            palette: themePalette,
            eraFilter: selectedEraFilter,
            density: landmarkDensity,
            on: mapView
        )
        context.coordinator.syncTrails(
            routePoints: routePoints,
            previewRoute: previewRoute,
            on: mapView
        )
        context.coordinator.syncFlightArcs(flights, on: mapView)
        context.coordinator.syncPlayerBeacon(
            coordinate: playerCoordinate,
            headingDegrees: playerHeadingDegrees,
            palette: themePalette,
            on: mapView
        )

        return mapView
    }

    public func updateUIView(_ mapView: MKMapView, context: Context) {
        context.coordinator.parent = self

        if context.coordinator.lastMapStyle != mapStyle {
            context.coordinator.lastMapStyle = mapStyle
            applyMapStyle(mapStyle, to: mapView)
        }

        let paletteChanged = context.coordinator.lastThemePalette != themePalette
        if paletteChanged {
            context.coordinator.lastThemePalette = themePalette
            context.coordinator.applyThemePalette(themePalette, on: mapView)
        }

        let eraChanged = context.coordinator.lastEraFilter != selectedEraFilter
        if eraChanged {
            context.coordinator.lastEraFilter = selectedEraFilter
        }

        context.coordinator.syncEraserMode(
            isActive: isEraserMode,
            radiusMeters: eraserRadiusMeters,
            on: mapView
        )

        var effectivePalette = themePalette
        effectivePalette.fogColor = Self.eraFilteredFogColor(
            base: themePalette.fogColor,
            era: selectedEraFilter
        )

        context.coordinator.syncHistoricalMapLayer(
            historicalMapLayer,
            opacity: historicalMapOpacity,
            on: mapView
        )

        context.coordinator.syncFog(
            cells: exploredCells,
            fallbackTiles: exploredTiles,
            incrementalRevision: fogIncrementalRevision,
            incrementalCells: fogIncrementalCells,
            fullRefreshRevision: fogFullRefreshRevision,
            palette: effectivePalette,
            showsVisitDepthHeat: showsVisitDepthHeat,
            edgeStyle: fogEdgeStyle
        )
        context.coordinator.syncTrails(
            routePoints: routePoints,
            previewRoute: previewRoute,
            on: mapView
        )
        context.coordinator.syncFlightArcs(flights, on: mapView)
        context.coordinator.syncLandmarks(
            landmarks,
            unlockedIDs: unlockedLandmarkIDs,
            palette: themePalette,
            eraFilter: selectedEraFilter,
            density: landmarkDensity,
            forceRefresh: paletteChanged || eraChanged,
            on: mapView
        )
        context.coordinator.syncPlayerBeacon(
            coordinate: playerCoordinate,
            headingDegrees: playerHeadingDegrees,
            palette: themePalette,
            forceRefresh: paletteChanged,
            on: mapView
        )

        if let command = cameraCommand, command.id != context.coordinator.lastHandledCommandID {
            context.coordinator.lastHandledCommandID = command.id
            context.coordinator.executeCameraCommand(command, on: mapView, playerCoordinate: playerCoordinate)
            let commandBinding = _cameraCommand
            Task { @MainActor in
                if commandBinding.wrappedValue?.id == command.id {
                    commandBinding.wrappedValue = nil
                }
            }
        } else if isFollowingUser, !isEraserMode, let playerCoordinate {
            context.coordinator.followPlayerIfNeeded(playerCoordinate, on: mapView)
        }
    }

    private func applyMapStyle(_ style: MapAppearanceStyle, to mapView: MKMapView) {
        switch style {
        case .darkMuted:
            mapView.overrideUserInterfaceStyle = .dark
            let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            config.pointOfInterestFilter = .excludingAll
            mapView.preferredConfiguration = config
        case .lightMuted:
            mapView.overrideUserInterfaceStyle = .light
            let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            config.pointOfInterestFilter = .excludingAll
            mapView.preferredConfiguration = config
        case .standard:
            mapView.overrideUserInterfaceStyle = .unspecified
            let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .default)
            config.pointOfInterestFilter = .excludingAll
            mapView.preferredConfiguration = config
        case .satelliteHybrid:
            mapView.overrideUserInterfaceStyle = .dark
            let config = MKHybridMapConfiguration(elevationStyle: .flat)
            config.pointOfInterestFilter = .excludingAll
            mapView.preferredConfiguration = config
        }
    }

    private static func derivedPeakHeatColor(from color: UIColor) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if color.getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            let boostedSat = min(1.0, max(0.58, s * 1.32 + 0.14))
            let shiftedHue: CGFloat = (h >= 0.06 && h <= 0.22) ? max(0.03, h - 0.045) : h
            let adjustedBrightness: CGFloat = b >= 0.55
                ? max(0.48, b * 0.88)
                : max(0.28, b * 0.72)
            return UIColor(hue: shiftedHue, saturation: boostedSat, brightness: adjustedBrightness, alpha: a)
        }
        return color
    }

    private static func eraFilteredFogColor(base: UIColor, era: HistoricalEra?) -> UIColor {
        guard let era, let accent = UIColor(mistHex: era.accentHex) else {
            return base
        }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        base.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        accent.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let blend: CGFloat = 0.16
        return UIColor(
            red: r1 + (r2 - r1) * blend,
            green: g1 + (g2 - g1) * blend,
            blue: b1 + (b2 - b1) * blend,
            alpha: a1
        )
    }

    // MARK: - Coordinator

    @MainActor
    public final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: ExplorationMapView

        var fogOverlay: FogOverlay?
        weak var fogRenderer: FogOverlayRenderer?
        var lastExploredTiles: Set<FogTileKey> = []
        var lastExploredCells: [FogTileKey: ExploredCell] = [:]
        var lastFogFullRefreshRevision: Int = 0
        var lastFogIncrementalRevision: Int = 0
        var lastMapStyle: MapAppearanceStyle?
        var lastThemePalette: MapThemePalette = .archivalDark
        var lastEraFilter: HistoricalEra?

        private var historicalOverlay: HistoricalMapTileOverlay?
        private weak var historicalRenderer: MKTileOverlayRenderer?
        private var lastHistoricalLayer: HistoricalMapLayer = .modern
        private var lastHistoricalOpacity: Double = 0.85

        private var trailSegmentPolylines: [MKPolyline] = []
        private var activeSegmentPoints: [CLLocationCoordinate2D] = []
        private var activeSegmentHasPolyline: Bool = false
        private var lastTrailCount: Int = 0
        private var lastTrailFirstCoordinate: GeoCoordinate?
        private var lastTrailEndCoordinate: GeoCoordinate?

        private var previewRouteOverlay: MKPolyline?
        private var lastPreviewRouteID: String?

        private var flightArcPolylines: [FlightArcPolyline] = []
        private var lastFlightIDs: [UUID] = []

        private var landmarkAnnotations: [String: LandmarkAnnotation] = [:]
        private var spatialIndex: LandmarkSpatialIndex = LandmarkSpatialIndex(landmarks: [])
        private var featuredLandmarks: [HistoricalLandmark] = []
        private var lastLandmarkCount: Int = -1
        private var lastLandmarkFirstID: String?
        private var lastLandmarkLastID: String?
        private var lastUnlockedIDs: Set<String> = []
        private var lastDensity: LandmarkDisplayDensity = .smart
        private var viewportRefreshTask: Task<Void, Never>?

        private var playerAnnotation: PlayerLocationAnnotation?
        private var lastFollowCoordinate: GeoCoordinate?

        var lastHandledCommandID: UUID?
        private var isApplyingProgrammaticCamera = false

        // Eraser interaction state
        private weak var mapViewRef: MKMapView?
        private var eraserPanGesture: UIPanGestureRecognizer?
        private var eraserTapGesture: UITapGestureRecognizer?
        private var eraserReticleView: EraserBrushReticleView?
        private var lastEraserModeActive: Bool = false
        private var lastErasedCoordinate: GeoCoordinate?
        private var lastEraserTouchPoint: CGPoint?

        init(parent: ExplorationMapView) {
            self.parent = parent
        }

        // MARK: - Eraser Setup & Gestures

        func setupEraserTools(on mapView: MKMapView, isActive: Bool, radiusMeters: Double) {
            self.mapViewRef = mapView

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handleEraserPan(_:)))
            pan.minimumNumberOfTouches = 1
            pan.maximumNumberOfTouches = 1
            pan.cancelsTouchesInView = true
            pan.delegate = self
            pan.isEnabled = isActive
            mapView.addGestureRecognizer(pan)
            self.eraserPanGesture = pan

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleEraserTap(_:)))
            tap.numberOfTapsRequired = 1
            tap.cancelsTouchesInView = true
            tap.delegate = self
            tap.isEnabled = isActive
            mapView.addGestureRecognizer(tap)
            self.eraserTapGesture = tap

            let reticle = EraserBrushReticleView(frame: CGRect(x: 0, y: 0, width: 72, height: 72))
            reticle.isHidden = !isActive
            reticle.isUserInteractionEnabled = false
            mapView.addSubview(reticle)
            self.eraserReticleView = reticle

            syncEraserMode(isActive: isActive, radiusMeters: radiusMeters, on: mapView)
        }

        func syncEraserMode(isActive: Bool, radiusMeters: Double, on mapView: MKMapView) {
            eraserPanGesture?.isEnabled = isActive
            eraserTapGesture?.isEnabled = isActive

            // Require two-finger pan for map scrolling while in 1-finger eraser mode.
            if lastEraserModeActive != isActive {
                lastEraserModeActive = isActive
                lastErasedCoordinate = nil
                lastEraserTouchPoint = nil

                Self.setMapPanMinimumTouches(isActive ? 2 : 1, on: mapView, excluding: eraserPanGesture)
            }

            guard let reticle = eraserReticleView else { return }
            reticle.isHidden = !isActive
            if isActive {
                updateReticleGeometry(on: mapView, radiusMeters: radiusMeters, at: lastEraserTouchPoint)
            }
        }

        private static func setMapPanMinimumTouches(
            _ touches: Int,
            on view: UIView,
            excluding excluded: UIPanGestureRecognizer?
        ) {
            for gesture in view.gestureRecognizers ?? [] {
                if let pan = gesture as? UIPanGestureRecognizer, pan !== excluded {
                    pan.minimumNumberOfTouches = touches
                }
            }
            for subview in view.subviews {
                setMapPanMinimumTouches(touches, on: subview, excluding: excluded)
            }
        }

        private func updateReticleGeometry(
            on mapView: MKMapView,
            radiusMeters: Double,
            at touchPoint: CGPoint?
        ) {
            guard let reticle = eraserReticleView else { return }
            let anchorCoord: CLLocationCoordinate2D
            let centerPoint: CGPoint
            if let touchPoint {
                centerPoint = touchPoint
                anchorCoord = mapView.convert(touchPoint, toCoordinateFrom: mapView)
            } else {
                centerPoint = CGPoint(x: mapView.bounds.midX, y: mapView.bounds.midY)
                anchorCoord = mapView.centerCoordinate
            }

            let region = MKCoordinateRegion(
                center: anchorCoord,
                latitudinalMeters: radiusMeters * 2.0,
                longitudinalMeters: radiusMeters * 2.0
            )
            let projectedRect = mapView.convert(region, toRectTo: mapView)
            let diameter = max(30.0, min(280.0, max(projectedRect.width, projectedRect.height)))
            reticle.updateDiameter(diameter, center: centerPoint, isActivelyErasing: touchPoint != nil)
        }

        @objc private func handleEraserTap(_ recognizer: UITapGestureRecognizer) {
            guard parent.isEraserMode, let mapView = mapViewRef else { return }
            let pt = recognizer.location(in: mapView)
            let geo = mapView.convert(pt, toCoordinateFrom: mapView).geoCoordinate
            lastEraserTouchPoint = pt
            updateReticleGeometry(on: mapView, radiusMeters: parent.eraserRadiusMeters, at: pt)
            parent.onBeginEraseStroke?()
            parent.onEraseCoordinate?(geo)
            parent.onEndEraseStroke?()
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, let mapView = self.mapViewRef else { return }
                self.lastEraserTouchPoint = nil
                self.updateReticleGeometry(
                    on: mapView,
                    radiusMeters: self.parent.eraserRadiusMeters,
                    at: nil
                )
            }
        }

        @objc private func handleEraserPan(_ recognizer: UIPanGestureRecognizer) {
            guard parent.isEraserMode, let mapView = mapViewRef else { return }
            let pt = recognizer.location(in: mapView)
            let geo = mapView.convert(pt, toCoordinateFrom: mapView).geoCoordinate

            switch recognizer.state {
            case .began:
                lastEraserTouchPoint = pt
                lastErasedCoordinate = geo
                updateReticleGeometry(on: mapView, radiusMeters: parent.eraserRadiusMeters, at: pt)
                parent.onBeginEraseStroke?()
                parent.onEraseCoordinate?(geo)

            case .changed:
                lastEraserTouchPoint = pt
                updateReticleGeometry(on: mapView, radiusMeters: parent.eraserRadiusMeters, at: pt)
                let stepThreshold = max(8.0, parent.eraserRadiusMeters * 0.25)
                if lastErasedCoordinate == nil || lastErasedCoordinate!.distance(to: geo) >= stepThreshold {
                    lastErasedCoordinate = geo
                    parent.onEraseCoordinate?(geo)
                }

            case .ended, .cancelled, .failed:
                lastEraserTouchPoint = nil
                lastErasedCoordinate = nil
                updateReticleGeometry(on: mapView, radiusMeters: parent.eraserRadiusMeters, at: nil)
                parent.onEndEraseStroke?()

            default:
                break
            }
        }

        public func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            if gestureRecognizer === eraserPanGesture || gestureRecognizer === eraserTapGesture {
                return false
            }
            return true
        }

        // MARK: - Historical Map Overlay Sync (Strictly Below FogOverlay)

        func syncHistoricalMapLayer(
            _ layer: HistoricalMapLayer,
            opacity: Double,
            on mapView: MKMapView
        ) {
            let clampedOpacity = min(1.0, max(0.0, opacity))

            if layer != lastHistoricalLayer {
                lastHistoricalLayer = layer
                lastHistoricalOpacity = clampedOpacity

                if let existing = historicalOverlay {
                    mapView.removeOverlay(existing)
                    historicalOverlay = nil
                    historicalRenderer = nil
                }

                guard layer != .modern else { return }
                let tileOverlay = HistoricalMapTileOverlay(layer: layer)
                historicalOverlay = tileOverlay
                if let fogOverlay {
                    mapView.insertOverlay(tileOverlay, below: fogOverlay)
                } else {
                    mapView.addOverlay(tileOverlay, level: .aboveLabels)
                }
            } else if abs(clampedOpacity - lastHistoricalOpacity) > 0.001 {
                lastHistoricalOpacity = clampedOpacity
                if let renderer = historicalRenderer {
                    renderer.alpha = CGFloat(clampedOpacity)
                    renderer.setNeedsDisplay()
                }
            }
        }

        // MARK: - Live Theme Palette Updates

        func applyThemePalette(_ palette: MapThemePalette, on mapView: MKMapView) {
            for polyline in trailSegmentPolylines {
                if let renderer = mapView.renderer(for: polyline) as? MKPolylineRenderer {
                    renderer.strokeColor = palette.trailColor
                    renderer.setNeedsDisplay()
                }
            }
            if let preview = previewRouteOverlay,
               let renderer = mapView.renderer(for: preview) as? MKPolylineRenderer {
                renderer.strokeColor = palette.previewRouteColor
                renderer.setNeedsDisplay()
            }
            let flightColor = palette.trailColor.withAlphaComponent(0.82)
            for arc in flightArcPolylines {
                if let renderer = mapView.renderer(for: arc) as? MKPolylineRenderer {
                    renderer.strokeColor = flightColor
                    renderer.setNeedsDisplay()
                }
            }
        }

        // MARK: - Fog Sync (O(delta) Revision-Driven Incremental Redraw)

        func syncFog(
            cells: [FogTileKey: ExploredCell]?,
            fallbackTiles: Set<FogTileKey>,
            incrementalRevision: Int,
            incrementalCells: [ExploredCell],
            fullRefreshRevision: Int,
            palette: MapThemePalette,
            showsVisitDepthHeat: Bool,
            edgeStyle: FogEdgeStyle
        ) {
            guard let fogOverlay else { return }

            var styleChanged = false
            if fogOverlay.fogColor != palette.fogColor {
                fogOverlay.fogColor = palette.fogColor
                styleChanged = true
            }
            if fogOverlay.visitHeatBaseColor != palette.visitHeatBaseColor {
                fogOverlay.visitHeatBaseColor = palette.visitHeatBaseColor
                styleChanged = true
            }
            if fogOverlay.visitHeatPeakColor != palette.visitHeatPeakColor {
                fogOverlay.visitHeatPeakColor = palette.visitHeatPeakColor
                styleChanged = true
            }
            if fogOverlay.showsVisitDepthHeat != showsVisitDepthHeat {
                fogOverlay.showsVisitDepthHeat = showsVisitDepthHeat
                styleChanged = true
            }
            if fogOverlay.edgeStyle != edgeStyle {
                fogOverlay.edgeStyle = edgeStyle
                styleChanged = true
            }

            let usesRevisionSync = (fullRefreshRevision != 0 || incrementalRevision != 0)

            if usesRevisionSync {
                if fullRefreshRevision != lastFogFullRefreshRevision {
                    lastFogFullRefreshRevision = fullRefreshRevision
                    lastFogIncrementalRevision = incrementalRevision
                    if let cells {
                        fogOverlay.refreshCells(cells, on: fogRenderer)
                    } else {
                        let mapped = Dictionary(uniqueKeysWithValues: fallbackTiles.map { ($0, ExploredCell(key: $0)) })
                        fogOverlay.refreshCells(mapped, on: fogRenderer)
                    }
                    if styleChanged {
                        fogRenderer?.refreshAll()
                    }
                    return
                }

                if incrementalRevision != lastFogIncrementalRevision {
                    lastFogIncrementalRevision = incrementalRevision
                    if !incrementalCells.isEmpty {
                        fogOverlay.upsertExploredCells(incrementalCells, on: fogRenderer)
                    }
                }

                if styleChanged {
                    fogRenderer?.refreshAll()
                }
                return
            }

            // Legacy fallback when caller does not provide revision tokens.
            if let cells {
                if styleChanged {
                    fogOverlay.replaceExploredCells(cells)
                    lastExploredCells = cells
                    lastExploredTiles = []
                    fogRenderer?.refreshAll()
                    return
                }

                if cells == lastExploredCells {
                    return
                }

                fogOverlay.refreshCells(cells, on: fogRenderer)
                lastExploredCells = cells
                lastExploredTiles = []
            } else {
                if styleChanged {
                    fogOverlay.replaceExploredTiles(fallbackTiles)
                    lastExploredTiles = fallbackTiles
                    lastExploredCells = [:]
                    fogRenderer?.refreshAll()
                    return
                }

                if fallbackTiles.count == lastExploredTiles.count && fallbackTiles == lastExploredTiles {
                    return
                }

                let mapped = Dictionary(uniqueKeysWithValues: fallbackTiles.map { ($0, ExploredCell(key: $0)) })
                fogOverlay.refreshCells(mapped, on: fogRenderer)
                lastExploredTiles = fallbackTiles
                lastExploredCells = [:]
            }
        }

        // MARK: - Trail & Preview Route Sync

        func syncTrails(
            routePoints: [RoutePoint],
            previewRoute: VirtualRoute?,
            on mapView: MKMapView
        ) {
            if previewRoute?.id != lastPreviewRouteID {
                if let existingPreview = previewRouteOverlay {
                    mapView.removeOverlay(existingPreview)
                    previewRouteOverlay = nil
                }
                lastPreviewRouteID = previewRoute?.id
                if let previewRoute, previewRoute.waypoints.count >= 2 {
                    let coords = previewRoute.waypoints.map(\.clLocationCoordinate)
                    let polyline = PreviewRoutePolyline(coordinates: coords, count: coords.count)
                    previewRouteOverlay = polyline
                    if let fogOverlay {
                        mapView.insertOverlay(polyline, above: fogOverlay)
                    } else {
                        mapView.addOverlay(polyline, level: .aboveLabels)
                    }
                }
            }

            let count = routePoints.count
            let firstCoord = routePoints.first?.coordinate
            let lastCoord = routePoints.last?.coordinate
            guard count != lastTrailCount || firstCoord != lastTrailFirstCoordinate || lastCoord != lastTrailEndCoordinate else {
                return
            }

            let isMonotonicAppend = count >= lastTrailCount
                && lastTrailCount > 0
                && firstCoord == lastTrailFirstCoordinate
                && routePoints[lastTrailCount - 1].coordinate == lastTrailEndCoordinate

            if !isMonotonicAppend {
                if !trailSegmentPolylines.isEmpty {
                    mapView.removeOverlays(trailSegmentPolylines)
                    trailSegmentPolylines.removeAll(keepingCapacity: true)
                }
                activeSegmentPoints.removeAll(keepingCapacity: true)
                activeSegmentHasPolyline = false
                lastTrailCount = 0
            }

            if count > 0 {
                let startIndex = isMonotonicAppend ? lastTrailCount : 0
                var activeSegmentNeedsRender = false

                for index in startIndex..<count {
                    let point = routePoints[index]
                    if point.startsNewSegment && !activeSegmentPoints.isEmpty {
                        if activeSegmentNeedsRender && activeSegmentPoints.count >= 2 {
                            replaceActiveTrailPolyline(on: mapView)
                        }
                        activeSegmentPoints = [point.coordinate.clLocationCoordinate]
                        activeSegmentHasPolyline = false
                        activeSegmentNeedsRender = true
                    } else {
                        activeSegmentPoints.append(point.coordinate.clLocationCoordinate)
                        activeSegmentNeedsRender = true
                    }
                }

                if activeSegmentNeedsRender && activeSegmentPoints.count >= 2 {
                    replaceActiveTrailPolyline(on: mapView)
                    activeSegmentHasPolyline = true
                }
            }

            lastTrailCount = count
            lastTrailFirstCoordinate = firstCoord
            lastTrailEndCoordinate = lastCoord
        }

        private func replaceActiveTrailPolyline(on mapView: MKMapView) {
            if activeSegmentHasPolyline, !trailSegmentPolylines.isEmpty {
                let oldActive = trailSegmentPolylines.removeLast()
                mapView.removeOverlay(oldActive)
            }
            guard activeSegmentPoints.count >= 2 else { return }
            let polyline = ExploredTrailPolyline(coordinates: activeSegmentPoints, count: activeSegmentPoints.count)
            trailSegmentPolylines.append(polyline)
            if let fogOverlay {
                mapView.insertOverlay(polyline, above: fogOverlay)
            } else {
                mapView.addOverlay(polyline, level: .aboveLabels)
            }
        }

        // MARK: - Great-Circle Flight Arcs

        func syncFlightArcs(_ flights: [FlightRecord], on mapView: MKMapView) {
            let incomingIDs = flights.map(\.id)
            guard incomingIDs != lastFlightIDs else { return }
            lastFlightIDs = incomingIDs

            if !flightArcPolylines.isEmpty {
                mapView.removeOverlays(flightArcPolylines)
                flightArcPolylines.removeAll(keepingCapacity: true)
            }

            guard !flights.isEmpty else { return }

            for flight in flights {
                let segments = flight.greatCircleSegments(steps: 64)
                for segment in segments where segment.count >= 2 {
                    let coords = segment.map(\.clLocationCoordinate)
                    let arc = FlightArcPolyline(coordinates: coords, count: coords.count)
                    flightArcPolylines.append(arc)
                    if let fogOverlay {
                        mapView.insertOverlay(arc, above: fogOverlay)
                    } else {
                        mapView.addOverlay(arc, level: .aboveLabels)
                    }
                }
            }
        }

        // MARK: - Landmark Annotations Sync (Smart Zoom LOD + Incremental Diff)

        func syncLandmarks(
            _ landmarks: [HistoricalLandmark],
            unlockedIDs: Set<String>,
            palette: MapThemePalette,
            eraFilter: HistoricalEra?,
            density: LandmarkDisplayDensity,
            forceRefresh: Bool = false,
            on mapView: MKMapView
        ) {
            let catalogChanged = landmarks.count != lastLandmarkCount
                || landmarks.first?.id != lastLandmarkFirstID
                || landmarks.last?.id != lastLandmarkLastID

            if catalogChanged {
                lastLandmarkCount = landmarks.count
                lastLandmarkFirstID = landmarks.first?.id
                lastLandmarkLastID = landmarks.last?.id
                spatialIndex = LandmarkSpatialIndex.resolved(for: landmarks)
                featuredLandmarks = landmarks.filter { $0.contentTier == .featured }
            }

            let densityChanged = density != lastDensity
            if densityChanged {
                lastDensity = density
            }

            let needsViewportSetRecompute = catalogChanged || densityChanged || (unlockedIDs != lastUnlockedIDs) || forceRefresh
            if needsViewportSetRecompute {
                applyDesiredLandmarkAnnotations(
                    on: mapView,
                    unlockedIDs: unlockedIDs,
                    palette: palette,
                    eraFilter: eraFilter,
                    density: density,
                    forceVisualRefresh: forceRefresh || densityChanged
                )
            }
        }

        private func refreshSmartViewportAnnotations(on mapView: MKMapView) {
            guard lastDensity == .smart else { return }
            applyDesiredLandmarkAnnotations(
                on: mapView,
                unlockedIDs: lastUnlockedIDs,
                palette: lastThemePalette,
                eraFilter: lastEraFilter,
                density: .smart,
                forceVisualRefresh: false
            )
        }

        private func applyDesiredLandmarkAnnotations(
            on mapView: MKMapView,
            unlockedIDs: Set<String>,
            palette: MapThemePalette,
            eraFilter: HistoricalEra?,
            density: LandmarkDisplayDensity,
            forceVisualRefresh: Bool
        ) {
            let desiredLandmarks = computeDesiredLandmarks(
                on: mapView,
                unlockedIDs: unlockedIDs,
                density: density,
                eraFilter: eraFilter
            )
            let allowClustering = (density == .allClustered)
            let desiredByID = Dictionary(uniqueKeysWithValues: desiredLandmarks.map { ($0.id, $0) })

            var toRemove: [LandmarkAnnotation] = []
            for (id, existing) in landmarkAnnotations where desiredByID[id] == nil {
                toRemove.append(existing)
                landmarkAnnotations.removeValue(forKey: id)
            }
            if !toRemove.isEmpty {
                mapView.removeAnnotations(toRemove)
            }

            var toAdd: [LandmarkAnnotation] = []
            let previousUnlocked = lastUnlockedIDs

            for landmark in desiredLandmarks {
                let nowUnlocked = unlockedIDs.contains(landmark.id)
                if let existing = landmarkAnnotations[landmark.id] {
                    let wasUnlocked = existing.isUnlocked
                    let newlyUnlocked = !wasUnlocked && nowUnlocked
                    let clusteringChanged = existing.allowsClustering != allowClustering
                    existing.isUnlocked = nowUnlocked
                    existing.allowsClustering = allowClustering

                    if newlyUnlocked || (wasUnlocked != nowUnlocked) || clusteringChanged || forceVisualRefresh {
                        if let view = mapView.view(for: existing) as? LandmarkAnnotationView {
                            view.configure(
                                with: landmark,
                                isUnlocked: nowUnlocked,
                                allowsClustering: allowClustering,
                                palette: palette,
                                eraFilter: eraFilter,
                                animated: newlyUnlocked
                            )
                        } else if newlyUnlocked || clusteringChanged {
                            mapView.removeAnnotation(existing)
                            mapView.addAnnotation(existing)
                        }
                    }
                } else {
                    let annotation = LandmarkAnnotation(
                        landmark: landmark,
                        isUnlocked: nowUnlocked,
                        allowsClustering: allowClustering
                    )
                    landmarkAnnotations[landmark.id] = annotation
                    toAdd.append(annotation)
                }
            }

            if !toAdd.isEmpty {
                mapView.addAnnotations(toAdd)
            }

            if forceVisualRefresh && allowClustering {
                let visibleSet = mapView.annotations(in: mapView.visibleMapRect)
                for case let annotation as MKAnnotation in visibleSet {
                    if let cluster = annotation as? MKClusterAnnotation,
                       let view = mapView.view(for: cluster) as? LandmarkClusterAnnotationView {
                        view.configure(with: cluster, palette: palette)
                    }
                }
            }

            _ = previousUnlocked
            lastUnlockedIDs = unlockedIDs
        }

        private func computeDesiredLandmarks(
            on mapView: MKMapView,
            unlockedIDs: Set<String>,
            density: LandmarkDisplayDensity,
            eraFilter: HistoricalEra?
        ) -> [HistoricalLandmark] {
            if density == .allClustered {
                return spatialIndex.landmarks
            }

            // Always include all 14 featured landmarks and all unlocked landmarks (never clustered).
            var result: [HistoricalLandmark] = []
            var seenIDs: Set<String> = []
            result.reserveCapacity(featuredLandmarks.count + unlockedIDs.count + 64)

            for landmark in featuredLandmarks where seenIDs.insert(landmark.id).inserted {
                result.append(landmark)
            }
            for id in unlockedIDs where !seenIDs.contains(id) {
                if let landmark = spatialIndex.landmark(id: id) {
                    seenIDs.insert(id)
                    result.append(landmark)
                }
            }

            guard density == .smart else {
                return result
            }

            let region = mapView.region
            let latDelta = region.span.latitudeDelta
            let lonDelta = region.span.longitudeDelta
            guard latDelta > 0, latDelta <= 0.08 else {
                // Far zoom (> ~9 km): keep screen clean with only featured & unlocked landmarks.
                return result
            }

            let center = region.center.geoCoordinate
            let cosLat = max(0.05, cos(center.latitude * .pi / 180.0))
            let halfH = latDelta * 111_000.0 * 0.58
            let halfW = lonDelta * 111_000.0 * cosLat * 0.58
            let searchRadiusMeters = min(18_000.0, max(1_000.0, hypot(halfH, halfW)))

            let minLat = region.center.latitude - latDelta * 0.58
            let maxLat = region.center.latitude + latDelta * 0.58
            let minLon = region.center.longitude - lonDelta * 0.58
            let maxLon = region.center.longitude + lonDelta * 0.58

            let candidates = spatialIndex.candidates(near: center, radiusMeters: searchRadiusMeters).filter { landmark in
                guard !seenIDs.contains(landmark.id) else { return false }
                let lat = landmark.coordinate.latitude
                let lon = landmark.coordinate.longitude
                return lat >= minLat && lat <= maxLat && lon >= minLon && lon <= maxLon
            }

            let sorted = candidates.sorted { lhs, rhs in
                if let eraFilter {
                    let lMatch = lhs.era == eraFilter
                    let rMatch = rhs.era == eraFilter
                    if lMatch != rMatch { return lMatch }
                }
                let lRank = Self.heritageCategoryRank(lhs)
                let rRank = Self.heritageCategoryRank(rhs)
                if lRank != rRank { return lRank > rRank }
                return lhs.id < rhs.id
            }

            let isMediumZoom = latDelta > 0.02
            let maxStandardPins = isMediumZoom ? 18 : 65
            let minSpacingDeg = isMediumZoom ? (latDelta * 0.13) : 0.00032
            let minSpacingSq = minSpacingDeg * minSpacingDeg

            var acceptedCoords: [GeoCoordinate] = []
            acceptedCoords.reserveCapacity(maxStandardPins)

            for candidate in sorted {
                if acceptedCoords.count >= maxStandardPins {
                    break
                }
                let coord = candidate.coordinate
                let tooClose = acceptedCoords.contains { existing in
                    let dLat = coord.latitude - existing.latitude
                    let dLon = (coord.longitude - existing.longitude) * cosLat
                    return (dLat * dLat + dLon * dLon) < minSpacingSq
                }
                if !tooClose {
                    seenIDs.insert(candidate.id)
                    acceptedCoords.append(coord)
                    result.append(candidate)
                }
            }

            return result
        }

        private static func heritageCategoryRank(_ landmark: HistoricalLandmark) -> Int {
            guard let category = landmark.category else { return 1 }
            if category.contains("國定") || category.contains("世界") {
                return 3
            }
            if category.contains("古蹟") {
                return 2
            }
            return 1
        }

        // MARK: - Player Beacon Sync

        func syncPlayerBeacon(
            coordinate: GeoCoordinate?,
            headingDegrees: Double,
            palette: MapThemePalette,
            forceRefresh: Bool = false,
            on mapView: MKMapView
        ) {
            guard let coordinate else {
                if let existing = playerAnnotation {
                    mapView.removeAnnotation(existing)
                    playerAnnotation = nil
                }
                return
            }

            let clCoord = coordinate.clLocationCoordinate
            if let existing = playerAnnotation {
                UIView.animate(withDuration: 0.22, delay: 0, options: [.allowUserInteraction, .curveLinear]) {
                    existing.coordinate = clCoord
                }
                existing.headingDegrees = headingDegrees
                if let view = mapView.view(for: existing) as? PlayerPulseAnnotationView {
                    view.updateHeading(headingDegrees)
                    if forceRefresh {
                        view.applyPalette(palette)
                    }
                }
            } else {
                let annotation = PlayerLocationAnnotation(coordinate: clCoord, headingDegrees: headingDegrees)
                playerAnnotation = annotation
                mapView.addAnnotation(annotation)
            }
        }

        // MARK: - Camera Navigation

        func executeCameraCommand(
            _ command: MapCameraCommand,
            on mapView: MKMapView,
            playerCoordinate: GeoCoordinate?
        ) {
            isApplyingProgrammaticCamera = true
            defer {
                Task { @MainActor [weak self] in
                    self?.isApplyingProgrammaticCamera = false
                }
            }

            switch command.target {
            case .coordinate(let coord, let spanMeters):
                let region = MKCoordinateRegion(
                    center: coord.clLocationCoordinate,
                    latitudinalMeters: spanMeters,
                    longitudinalMeters: spanMeters
                )
                mapView.setRegion(region, animated: command.animated)

            case .landmark(let landmark, let spanMeters):
                let region = MKCoordinateRegion(
                    center: landmark.coordinate.clLocationCoordinate,
                    latitudinalMeters: spanMeters,
                    longitudinalMeters: spanMeters
                )
                mapView.setRegion(region, animated: command.animated)

            case .userLocation(let spanMeters):
                guard let playerCoordinate else { return }
                let region = MKCoordinateRegion(
                    center: playerCoordinate.clLocationCoordinate,
                    latitudinalMeters: spanMeters,
                    longitudinalMeters: spanMeters
                )
                lastFollowCoordinate = playerCoordinate
                mapView.setRegion(region, animated: command.animated)

            case .route(let route):
                guard route.waypoints.count >= 2 else { return }
                let coords = route.waypoints.map(\.clLocationCoordinate)
                let polyline = MKPolyline(coordinates: coords, count: coords.count)
                let edgePadding = UIEdgeInsets(top: 120, left: 48, bottom: 210, right: 48)
                mapView.setVisibleMapRect(polyline.boundingMapRect, edgePadding: edgePadding, animated: command.animated)
            }
        }

        func followPlayerIfNeeded(_ coordinate: GeoCoordinate, on mapView: MKMapView) {
            if let last = lastFollowCoordinate, last.distance(to: coordinate) < 1.5 {
                return
            }
            lastFollowCoordinate = coordinate
            isApplyingProgrammaticCamera = true
            mapView.setCenter(coordinate.clLocationCoordinate, animated: true)
            Task { @MainActor [weak self] in
                self?.isApplyingProgrammaticCamera = false
            }
        }

        // MARK: - MKMapViewDelegate

        public func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let historical = overlay as? HistoricalMapTileOverlay {
                let renderer = MKTileOverlayRenderer(tileOverlay: historical)
                renderer.alpha = CGFloat(min(1.0, max(0.0, lastHistoricalOpacity)))
                self.historicalRenderer = renderer
                return renderer
            }

            if let fogOverlay = overlay as? FogOverlay {
                let renderer = FogOverlayRenderer(overlay: fogOverlay)
                self.fogRenderer = renderer
                return renderer
            }

            if let trail = overlay as? ExploredTrailPolyline {
                let renderer = MKPolylineRenderer(polyline: trail)
                renderer.strokeColor = lastThemePalette.trailColor
                renderer.lineWidth = 3.5
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }

            if let preview = overlay as? PreviewRoutePolyline {
                let renderer = MKPolylineRenderer(polyline: preview)
                renderer.strokeColor = lastThemePalette.previewRouteColor
                renderer.lineWidth = 2.5
                renderer.lineDashPattern = [7, 6]
                renderer.lineCap = .round
                return renderer
            }

            if let flightArc = overlay as? FlightArcPolyline {
                let renderer = MKPolylineRenderer(polyline: flightArc)
                renderer.strokeColor = lastThemePalette.trailColor.withAlphaComponent(0.82)
                renderer.lineWidth = 1.9
                renderer.lineDashPattern = [6, 5]
                renderer.lineCap = .round
                return renderer
            }

            return MKOverlayRenderer(overlay: overlay)
        }

        public func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let player = annotation as? PlayerLocationAnnotation {
                let identifier = PlayerPulseAnnotationView.reuseIdentifier
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? PlayerPulseAnnotationView)
                    ?? PlayerPulseAnnotationView(annotation: player, reuseIdentifier: identifier)
                view.annotation = player
                view.applyPalette(lastThemePalette)
                view.updateHeading(player.headingDegrees)
                view.displayPriority = .required
                return view
            }

            if let cluster = annotation as? MKClusterAnnotation {
                let identifier = LandmarkClusterAnnotationView.reuseIdentifier
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? LandmarkClusterAnnotationView)
                    ?? LandmarkClusterAnnotationView(annotation: cluster, reuseIdentifier: identifier)
                view.annotation = cluster
                view.configure(with: cluster, palette: lastThemePalette)
                return view
            }

            if let landmarkAnnotation = annotation as? LandmarkAnnotation {
                let identifier = LandmarkAnnotationView.reuseIdentifier
                let view = (mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? LandmarkAnnotationView)
                    ?? LandmarkAnnotationView(annotation: landmarkAnnotation, reuseIdentifier: identifier)
                view.annotation = landmarkAnnotation
                view.configure(
                    with: landmarkAnnotation.landmark,
                    isUnlocked: landmarkAnnotation.isUnlocked,
                    allowsClustering: landmarkAnnotation.allowsClustering,
                    palette: lastThemePalette,
                    eraFilter: lastEraFilter,
                    animated: false
                )
                return view
            }

            return nil
        }

        public func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let cluster = view.annotation as? MKClusterAnnotation {
                mapView.deselectAnnotation(cluster, animated: false)
                guard !parent.isEraserMode else { return }
                if parent.isFollowingUser {
                    Task { @MainActor [weak self] in
                        self?.parent.isFollowingUser = false
                    }
                }
                isApplyingProgrammaticCamera = true
                mapView.showAnnotations(cluster.memberAnnotations, animated: true)
                Task { @MainActor [weak self] in
                    self?.isApplyingProgrammaticCamera = false
                }
                return
            }

            if let landmarkAnnotation = view.annotation as? LandmarkAnnotation {
                mapView.deselectAnnotation(landmarkAnnotation, animated: false)
                guard !parent.isEraserMode else { return }
                parent.onSelectLandmark(landmarkAnnotation.landmark)
            }
        }

        public func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            if parent.isEraserMode {
                updateReticleGeometry(
                    on: mapView,
                    radiusMeters: parent.eraserRadiusMeters,
                    at: lastEraserTouchPoint
                )
            }

            if lastDensity == .smart {
                viewportRefreshTask?.cancel()
                viewportRefreshTask = Task { @MainActor [weak self, weak mapView] in
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled, let self, let mapView else { return }
                    self.refreshSmartViewportAnnotations(on: mapView)
                }
            }

            if let onRegionDidChange = parent.onRegionDidChange {
                let region = mapView.region
                Task { @MainActor in
                    onRegionDidChange(region)
                }
            }
        }

        public func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            guard !isApplyingProgrammaticCamera else { return }
            let isGestureDriven = mapView.subviews.first?.gestureRecognizers?.contains(where: {
                $0.state == .began || $0.state == .changed || $0.state == .ended
            }) ?? false

            if isGestureDriven && parent.isFollowingUser {
                Task { @MainActor [weak self] in
                    self?.parent.isFollowingUser = false
                }
            }
        }
    }
}

// MARK: - Private Overlay Marker Subclasses

private final class ExploredTrailPolyline: MKPolyline {}
private final class PreviewRoutePolyline: MKPolyline {}
private final class FlightArcPolyline: MKPolyline {}

// MARK: - Eraser Brush Reticle Overlay View

private final class EraserBrushReticleView: UIView {
    private let fillLayer = CAShapeLayer()
    private let dashLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        fillLayer.fillColor = UIColor(red: 0.875, green: 0.290, blue: 0.227, alpha: 0.16).cgColor
        layer.addSublayer(fillLayer)

        dashLayer.fillColor = UIColor.clear.cgColor
        dashLayer.strokeColor = UIColor(red: 0.965, green: 0.847, blue: 0.569, alpha: 0.92).cgColor
        dashLayer.lineWidth = 2.0
        dashLayer.lineDashPattern = [6, 4]
        layer.addSublayer(dashLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateDiameter(_ diameter: CGFloat, center: CGPoint, isActivelyErasing: Bool) {
        bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        self.center = center

        let path = UIBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2)).cgPath
        fillLayer.frame = bounds
        fillLayer.path = path
        fillLayer.fillColor = UIColor(
            red: 0.875,
            green: 0.290,
            blue: 0.227,
            alpha: isActivelyErasing ? 0.28 : 0.14
        ).cgColor

        dashLayer.frame = bounds
        dashLayer.path = path
    }
}

// MARK: - Player Beacon Annotation & View

private final class PlayerLocationAnnotation: NSObject, MKAnnotation {
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var headingDegrees: Double

    init(coordinate: CLLocationCoordinate2D, headingDegrees: Double) {
        self.coordinate = coordinate
        self.headingDegrees = headingDegrees
        super.init()
    }
}

private final class PlayerPulseAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "PlayerPulseAnnotationView"

    private let pulseLayer = CAShapeLayer()
    private let headingLayer = CAShapeLayer()
    private let coreLayer = CAShapeLayer()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 56, height: 56)
        centerOffset = .zero
        canShowCallout = false
        isEnabled = false
        setupLayers()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayers() {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)

        let pulseRadius: CGFloat = 24
        pulseLayer.frame = bounds
        pulseLayer.path = UIBezierPath(
            arcCenter: center,
            radius: pulseRadius,
            startAngle: 0,
            endAngle: .pi * 2,
            clockwise: true
        ).cgPath
        layer.addSublayer(pulseLayer)
        startPulseAnimation()

        let conePath = UIBezierPath()
        conePath.move(to: center)
        conePath.addArc(
            withCenter: center,
            radius: 26,
            startAngle: -.pi / 2 - 0.38,
            endAngle: -.pi / 2 + 0.38,
            clockwise: true
        )
        conePath.close()
        headingLayer.frame = bounds
        headingLayer.path = conePath.cgPath
        layer.addSublayer(headingLayer)

        let coreRadius: CGFloat = 8.5
        coreLayer.frame = bounds
        coreLayer.path = UIBezierPath(
            arcCenter: center,
            radius: coreRadius,
            startAngle: 0,
            endAngle: .pi * 2,
            clockwise: true
        ).cgPath
        coreLayer.lineWidth = 2.6
        coreLayer.shadowOpacity = 0.75
        coreLayer.shadowRadius = 6
        coreLayer.shadowOffset = .zero
        layer.addSublayer(coreLayer)

        applyPalette(.archivalDark)
    }

    func applyPalette(_ palette: MapThemePalette) {
        pulseLayer.fillColor = palette.playerCoreColor.withAlphaComponent(0.34).cgColor
        headingLayer.fillColor = palette.playerAccentColor.withAlphaComponent(0.42).cgColor
        coreLayer.fillColor = palette.playerCoreColor.cgColor
        coreLayer.strokeColor = palette.playerAccentColor.cgColor
        coreLayer.shadowColor = palette.playerCoreColor.cgColor
    }

    private func startPulseAnimation() {
        pulseLayer.removeAllAnimations()
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.45
        scale.toValue = 1.25

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.85
        opacity.toValue = 0.0

        let group = CAAnimationGroup()
        group.animations = [scale, opacity]
        group.duration = 1.9
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        pulseLayer.add(group, forKey: "explorerPulse")
    }

    func updateHeading(_ degrees: Double) {
        let radians = CGFloat(degrees * .pi / 180.0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        headingLayer.setAffineTransform(CGAffineTransform(rotationAngle: radians))
        CATransaction.commit()
    }
}

// MARK: - Landmark Annotation & View

private final class LandmarkAnnotation: NSObject, MKAnnotation {
    let landmark: HistoricalLandmark
    var isUnlocked: Bool
    var allowsClustering: Bool

    var coordinate: CLLocationCoordinate2D {
        landmark.coordinate.clLocationCoordinate
    }

    var title: String? {
        landmark.name
    }

    init(landmark: HistoricalLandmark, isUnlocked: Bool, allowsClustering: Bool) {
        self.landmark = landmark
        self.isUnlocked = isUnlocked
        self.allowsClustering = allowsClustering
        super.init()
    }
}

private final class LandmarkAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "LandmarkAnnotationView"
    static let clusterIdentifier = "mist.landmark.cluster"
    static let dimmedClusterIdentifier = "mist.landmark.cluster.dimmed"

    private let haloView = UIView()
    private let badgeView = UIView()
    private let iconImageView = UIImageView()
    private let titlePill = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 124, height: 64)
        centerOffset = CGPoint(x: 0, y: -12)
        canShowCallout = false
        clusteringIdentifier = Self.clusterIdentifier
        setupViews()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        haloView.frame = CGRect(x: 41, y: 2, width: 42, height: 42)
        haloView.layer.cornerRadius = 21
        haloView.isUserInteractionEnabled = false
        addSubview(haloView)

        badgeView.frame = CGRect(x: 44, y: 5, width: 36, height: 36)
        badgeView.layer.cornerRadius = 18
        badgeView.isUserInteractionEnabled = false
        addSubview(badgeView)

        iconImageView.frame = CGRect(x: 8, y: 8, width: 20, height: 20)
        iconImageView.contentMode = .scaleAspectFit
        badgeView.addSubview(iconImageView)

        titlePill.frame = CGRect(x: 4, y: 44, width: 116, height: 18)
        titlePill.font = .systemFont(ofSize: 10, weight: .semibold)
        titlePill.textAlignment = .center
        titlePill.layer.cornerRadius = 9
        titlePill.layer.masksToBounds = true
        titlePill.isUserInteractionEnabled = false
        addSubview(titlePill)
    }

    func configure(
        with landmark: HistoricalLandmark,
        isUnlocked: Bool,
        allowsClustering: Bool,
        palette: MapThemePalette,
        eraFilter: HistoricalEra?,
        animated: Bool
    ) {
        let eraAccent = UIColor(mistHex: landmark.era.accentHex)
        let clusterID: String? = allowsClustering
            ? ((eraFilter == nil || landmark.era == eraFilter) ? Self.clusterIdentifier : Self.dimmedClusterIdentifier)
            : nil

        if isUnlocked {
            let accent = (eraFilter == landmark.era ? eraAccent : nil) ?? palette.unlockedLandmarkAccentColor
            haloView.backgroundColor = accent.withAlphaComponent(0.28)
            haloView.layer.borderColor = palette.unlockedLandmarkBorderColor.withAlphaComponent(0.68).cgColor
            haloView.layer.borderWidth = 1.0

            badgeView.backgroundColor = palette.unlockedLandmarkAccentColor
            badgeView.layer.borderColor = palette.unlockedLandmarkBorderColor.cgColor
            badgeView.layer.borderWidth = 2.0
            badgeView.layer.shadowColor = palette.unlockedLandmarkBorderColor.cgColor
            badgeView.layer.shadowOpacity = 0.75
            badgeView.layer.shadowRadius = 7
            badgeView.layer.shadowOffset = .zero

            let config = UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)
            iconImageView.image = UIImage(systemName: landmark.badgeIconName, withConfiguration: config)
                ?? UIImage(systemName: "building.columns.fill", withConfiguration: config)
            iconImageView.tintColor = palette.unlockedLandmarkIconTint

            titlePill.text = " \(landmark.name) "
            titlePill.textColor = palette.pillTextColor
            titlePill.backgroundColor = palette.pillBackgroundColor
            titlePill.isHidden = false
            displayPriority = .required
            clusteringIdentifier = clusterID
            zPriority = .max
        } else {
            let border = (eraFilter == landmark.era ? eraAccent : nil) ?? palette.lockedLandmarkBorderColor
            haloView.backgroundColor = border.withAlphaComponent(0.20)
            haloView.layer.borderColor = border.withAlphaComponent(0.40).cgColor
            haloView.layer.borderWidth = 1.0

            badgeView.backgroundColor = palette.lockedLandmarkBackgroundColor
            badgeView.layer.borderColor = border.cgColor
            badgeView.layer.borderWidth = 1.4
            badgeView.layer.shadowColor = border.cgColor
            badgeView.layer.shadowOpacity = 0.45
            badgeView.layer.shadowRadius = 5
            badgeView.layer.shadowOffset = .zero

            let config = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            iconImageView.image = UIImage(systemName: "lock.fill", withConfiguration: config)
            iconImageView.tintColor = border.withAlphaComponent(0.95)

            let showPill = landmark.contentTier == .featured || eraFilter == landmark.era
            titlePill.text = " ??? · \(landmark.era.shortTitle) "
            titlePill.textColor = palette.pillTextColor.withAlphaComponent(0.85)
            titlePill.backgroundColor = palette.pillBackgroundColor.withAlphaComponent(0.82)
            titlePill.isHidden = !showPill
            displayPriority = landmark.contentTier == .featured ? .required : .defaultLow
            clusteringIdentifier = landmark.contentTier == .featured ? nil : clusterID
            zPriority = .defaultUnselected
        }

        // Era timeline emphasis / dimming
        let targetAlpha: CGFloat
        let targetScale: CGFloat
        if let eraFilter {
            if landmark.era == eraFilter {
                targetAlpha = 1.0
                targetScale = 1.12
                zPriority = .max
            } else {
                targetAlpha = 0.28
                targetScale = 0.85
                zPriority = .min
            }
        } else {
            targetAlpha = 1.0
            targetScale = 1.0
        }

        UIView.animate(withDuration: 0.22, delay: 0, options: [.allowUserInteraction]) {
            self.alpha = targetAlpha
            self.transform = CGAffineTransform(scaleX: targetScale, y: targetScale)
        }

        if animated {
            badgeView.transform = CGAffineTransform(scaleX: 0.55, y: 0.55)
            UIView.animate(
                withDuration: 0.5,
                delay: 0,
                usingSpringWithDamping: 0.55,
                initialSpringVelocity: 0.8,
                options: [.allowUserInteraction]
            ) {
                self.badgeView.transform = .identity
            }
        }
    }
}

private final class LandmarkClusterAnnotationView: MKAnnotationView {
    static let reuseIdentifier = "LandmarkClusterAnnotationView"

    private let circleView = UIView()
    private let countLabel = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        centerOffset = .zero
        collisionMode = .circle
        displayPriority = .defaultHigh
        canShowCallout = false
        setupViews()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        circleView.frame = bounds.insetBy(dx: 2, dy: 2)
        circleView.layer.cornerRadius = circleView.bounds.width * 0.5
        circleView.isUserInteractionEnabled = false
        addSubview(circleView)

        countLabel.frame = circleView.bounds
        countLabel.textAlignment = .center
        countLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .bold)
        countLabel.adjustsFontSizeToFitWidth = true
        countLabel.minimumScaleFactor = 0.7
        circleView.addSubview(countLabel)
    }

    func configure(with cluster: MKClusterAnnotation, palette: MapThemePalette) {
        let count = cluster.memberAnnotations.count
        let diameter: CGFloat = count >= 100 ? 44 : (count >= 20 ? 40 : 36)
        frame = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        circleView.frame = bounds
        circleView.layer.cornerRadius = diameter * 0.5
        countLabel.frame = circleView.bounds.insetBy(dx: 3, dy: 0)

        circleView.backgroundColor = palette.unlockedLandmarkAccentColor
        circleView.layer.borderColor = palette.unlockedLandmarkBorderColor.cgColor
        circleView.layer.borderWidth = 2.0
        circleView.layer.shadowColor = UIColor.black.cgColor
        circleView.layer.shadowOpacity = 0.22
        circleView.layer.shadowRadius = 4
        circleView.layer.shadowOffset = CGSize(width: 0, height: 2)

        countLabel.text = count > 999 ? "999+" : "\(count)"
        countLabel.textColor = palette.unlockedLandmarkIconTint
    }
}

private extension UIColor {
    convenience init?(mistHex: String) {
        let cleaned = mistHex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
