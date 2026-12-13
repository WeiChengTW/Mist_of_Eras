import Combine
import Foundation
import MapKit
import MistCore
import os
import SwiftUI
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

/// Primary application navigation tabs.
public enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case explore
    case atlas
    case achievements
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .explore: return "探索地圖"
        case .atlas: return "遺跡圖鑑"
        case .achievements: return "獎章護照"
        case .settings: return "設定"
        }
    }

    public func title(for lang: AppLanguage) -> String {
        L10n.tr(title, lang: lang)
    }

    public var iconName: String {
        switch self {
        case .explore: return "map.fill"
        case .atlas: return "books.vertical.fill"
        case .achievements: return "medal.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Queued landmark unlock celebration payload so sequential discoveries never overlap.
public struct UnlockCelebrationItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let landmark: HistoricalLandmark
    public let certificate: Certificate?

    public init(id: UUID = UUID(), landmark: HistoricalLandmark, certificate: Certificate?) {
        self.id = id
        self.landmark = landmark
        self.certificate = certificate
    }
}

/// Cached period exhibition entry computed off-main by `RecapBuilder`.
public struct RecapPeriodEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let summary: RecapSummary

    public init(id: String, summary: RecapSummary) {
        self.id = id
        self.summary = summary
    }
}

/// Serialized off-main persistence actor that writes compact stripped JSON metadata
/// plus LZFSE-compressed binary fog cells without blocking the UI thread.
private actor PersistenceWriter {
    private let persistence: ProgressPersistence
    private let binaryStore: FogBinaryStore

    init(persistence: ProgressPersistence, binaryStore: FogBinaryStore) {
        self.persistence = persistence
        self.binaryStore = binaryStore
    }

    func write(snapshot: ExplorerProgress, widgetSnapshot: WidgetSnapshot? = nil) throws -> Int {
        try persistence.save(snapshot, stripExploredCells: true)
        try binaryStore.save(snapshot.exploredCells)
        if let widgetSnapshot {
            try? WidgetSnapshotStore.save(widgetSnapshot)
        }
        return binaryFileSizeBytes()
    }

    func deleteAll() throws {
        try persistence.delete()
        try binaryStore.delete()
    }

    func binaryFileSizeBytes() -> Int {
        let path = binaryStore.fileURL.path
        if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
           let size = attrs[.size] as? Int {
            return size
        }
        return 0
    }
}

/// Central `@MainActor` state coordinator connecting `MistCore` (50+ bundled JSON landmarks,
/// `FogOfWarEngine`, `FogBinaryStore` LZFSE binary persistence, `GPXCodec`, `CSVTrackImporter`,
/// `BackupManager`, `JourneyAnalyzer`), `JourneySwiftDataStore` (SwiftData), and `App/Map`
/// (`LocationTrackingService`, `HeritageGeofenceManager`, `ExplorationMapView`).
@MainActor
public final class AppViewModel: ObservableObject {

    // MARK: - Core Engines & Services

    public let fogEngine: FogOfWarEngine
    public let persistence: ProgressPersistence
    public let binaryStore: FogBinaryStore
    public let journeyStore: JourneySwiftDataStore
    public let geofenceManager: HeritageGeofenceManager
    public let placeGeocodingService: PlaceGeocodingService
    public let speechService: StorySpeechService
    public let cloudSyncManager: CloudSyncManager
    public let healthKitImporter: HealthKitWorkoutImporter
    public let locationService: LocationTrackingService

    private let persistenceWriter: PersistenceWriter

    // MARK: - Published Exploration Snapshot & Incremental Fog Sync

    @Published public private(set) var progress: ExplorerProgress
    @Published public private(set) var unlockedLandmarkIDs: Set<String>
    @Published public private(set) var storedJourneys: [StoredJourneySnapshot] = []
    @Published public private(set) var binaryFogFileSizeBytes: Int = 0

    @Published public private(set) var fogIncrementalRevision: Int = 0
    @Published public private(set) var fogIncrementalCells: [ExploredCell] = []
    @Published public private(set) var fogFullRefreshRevision: Int = 1

    // MARK: - Cached Derived Statistics (Avoids Recomputing in SwiftUI `body`)

    @Published public private(set) var cachedRegionReport: RegionExplorationReport
    @Published public private(set) var cachedEraCoverage: EraCoverageReport
    @Published public private(set) var cachedTimelineSummary: HistoricalTimelineSummary
    @Published public private(set) var cachedTopRevisitedHotspots: [RevisitHotspot]
    @Published public private(set) var cachedTopUpcomingMedals: [MedalProgressItem]
    @Published public private(set) var cachedNearestLockedLandmarks: [NearestLandmarkMatch] = []
    @Published public private(set) var latestWidgetSnapshot: WidgetSnapshot
    @Published public var activeGuidedRoute: VirtualRoute? = nil

    private var lastStatsCellCount: Int = -1
    private var lastStatsUnlockedCount: Int = -1
    private var lastStatsEarnedMedalsCount: Int = -1
    private var lastStatsMaxVisitCount: Int = -1
    private var lastStatsVisitCountsHash: Int = -1
    private var lastStatsDistanceBucket: Int = -1

    // MARK: - UI, Theme, Fog Style, Era Filter & Eraser State

    public static let appLanguageDefaultsKey = "mist_of_eras.app_language"
    private static let appearanceDefaultsKey = "mist_of_eras.appearance_mode"
    private static let themePresetDefaultsKey = "mist_of_eras.theme_preset"
    private static let fogEdgeStyleDefaultsKey = "mist_of_eras.fog_edge_style"
    private static let historicalMapLayerDefaultsKey = "mist_of_eras.historical_map_layer"
    private static let historicalMapOpacityDefaultsKey = "mist_of_eras.historical_map_opacity"
    private static let simulationModeEnabledDefaultsKey = "mist_of_eras.simulation_mode_enabled"
    private static let autoExplorationEnabledDefaultsKey = "mist_of_eras.auto_exploration_enabled"
    private static let landmarkNotificationEnabledDefaultsKey = "mist_of_eras.notifications.landmark_enabled"
    private static let recapNotificationEnabledDefaultsKey = "mist_of_eras.notifications.recap_enabled"
    private static let virtualTargetSpeedDefaultsKey = "mist_of_eras.virtual_target_speed_kmh"
    private static let landmarkDensityDefaultsKey = "mist_of_eras.landmark_display_density"
    private static let dailyHistoryScopeDefaultsKey = "mist_of_eras.daily_history_scope"
    private static let activeFormalJourneyStartDefaultsKey = "mist_of_eras.active_formal_journey_started_at"
    private static let lastViewedRecapIDDefaultsKey = "mist_of_eras.last_viewed_recap_id"

    @Published public var selectedTab: AppTab = .explore
    @Published public var atlasInitialSection: HeritageAtlasView.AtlasSection = .catalog
    @Published public var appLanguage: AppLanguage
    @Published public var appearanceMode: AppearanceMode
    @Published public var themePreset: AppThemePreset
    @Published public var fogEdgeStyle: FogEdgeStyle
    @Published public var selectedHistoricalMapLayer: HistoricalMapLayer
    @Published public var historicalMapOpacity: Double
    @Published public var isSimulationModeEnabled: Bool
    @Published public var isAutoExplorationEnabled: Bool
    @Published public var isLandmarkNotificationEnabled: Bool
    @Published public var isRecapNotificationEnabled: Bool
    @Published public private(set) var notificationAuthorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published public var lastMapRegion: MKCoordinateRegion?
    @Published public var isVirtualCruiseLocked: Bool = false
    @Published public var landmarkDisplayDensity: LandmarkDisplayDensity
    @Published public var dailyHistoryScope: DailyHistoryScope
    @Published public var isFollowingUser: Bool = true
    @Published public var cameraCommand: MapCameraCommand?
    @Published public var mapStyle: MapAppearanceStyle = .darkMuted
    @Published public var showsVisitDepthHeat: Bool = true
    @Published public var hidesPreviewRouteForShowcase: Bool = false
    @Published public var isUpcomingMedalsExpanded: Bool = true

    // Milestone 2 Interactive Map Controls
    @Published public var selectedEraFilter: HistoricalEra? = nil
    @Published public var isEraScrubberVisible: Bool = false
    @Published public var isEraserMode: Bool = false
    @Published public var eraserRadiusMeters: Double = 70.0
    @Published public private(set) var lastEraseSummary: String?

    // MARK: - Celebration Queue & Modal Presenters

    @Published public private(set) var unlockQueue: [UnlockCelebrationItem] = []
    @Published public private(set) var currentBatchTotal: Int = 0
    @Published public private(set) var currentBatchCompleted: Int = 0
    @Published public var activeMedalToast: Medal?
    @Published public var activePlaceOriginToast: PlaceNameOrigin?

    @Published public var selectedStoryLandmark: HistoricalLandmark?
    @Published public var selectedCertificate: Certificate?
    @Published public var presentedRecapEntry: RecapPeriodEntry?
    @Published public var recapInitialGalleryNumber: Int? = nil
    @Published public private(set) var recapEntries: [RecapPeriodEntry] = []
    @Published public private(set) var hasUnreadRecap: Bool = false
    @Published public var isRoutePickerPresented: Bool = false
    @Published public var isThemedRoutesPresented: Bool = false
    @Published public var isFootprintPosterPresented: Bool = false
    @Published public var isFlightLogPresented: Bool = false
    @Published public var isDataManagementPresented: Bool = false
    @Published public var isThemeStudioPresented: Bool = false
    @Published public private(set) var lastImportReport: ImportReport?
    @Published public private(set) var lastGoogleTimelineReport: GoogleTimelineImportReport?
    @Published public var persistenceErrorMessage: String?

    private nonisolated static let logger = Logger(subsystem: "com.mistoferas.app", category: "Persistence")
    private var cancellables: Set<AnyCancellable> = []
    private var pendingSaveTask: Task<Void, Never>?
    private var recapComputeTask: Task<Void, Never>?
    private var medalToastDismissTask: Task<Void, Never>?
    private var placeOriginToastDismissTask: Task<Void, Never>?

    // MARK: - Initialization

    public init(
        persistence: ProgressPersistence = ProgressPersistence(),
        binaryStore: FogBinaryStore = FogBinaryStore(),
        journeyStore: JourneySwiftDataStore = JourneySwiftDataStore(),
        placeGeocodingService: PlaceGeocodingService = PlaceGeocodingService(),
        speechService: StorySpeechService = StorySpeechService(),
        cloudSyncManager: CloudSyncManager = CloudSyncManager(),
        healthKitImporter: HealthKitWorkoutImporter = HealthKitWorkoutImporter(),
        configuration: FogConfiguration = .default
    ) {
        self.persistence = persistence
        self.binaryStore = binaryStore
        self.journeyStore = journeyStore
        self.placeGeocodingService = placeGeocodingService
        self.speechService = speechService
        self.cloudSyncManager = cloudSyncManager
        self.healthKitImporter = healthKitImporter
        self.persistenceWriter = PersistenceWriter(persistence: persistence, binaryStore: binaryStore)

        let savedLanguage = UserDefaults.standard.string(forKey: Self.appLanguageDefaultsKey)
            .flatMap(AppLanguage.init(rawValue:)) ?? .system
        let savedAppearance = UserDefaults.standard.string(forKey: Self.appearanceDefaultsKey)
            .flatMap(AppearanceMode.init(rawValue:)) ?? .dark
        let savedPreset = UserDefaults.standard.string(forKey: Self.themePresetDefaultsKey)
            .flatMap(AppThemePreset.init(rawValue:)) ?? .archivalGold
        let savedFogEdge = UserDefaults.standard.string(forKey: Self.fogEdgeStyleDefaultsKey)
            .flatMap(FogEdgeStyle.init(rawValue:)) ?? .stippledDotMatrix
        let savedHistoricalLayer = UserDefaults.standard.string(forKey: Self.historicalMapLayerDefaultsKey)
            .flatMap(HistoricalMapLayer.init(rawValue:)).flatMap { HistoricalMapLayer.isAvailable ? $0 : nil } ?? .modern
        let savedHistoricalOpacity: Double = {
            guard UserDefaults.standard.object(forKey: Self.historicalMapOpacityDefaultsKey) != nil else {
                return 0.85
            }
            return min(1.0, max(0.25, UserDefaults.standard.double(forKey: Self.historicalMapOpacityDefaultsKey)))
        }()
        let savedSimulationEnabled = UserDefaults.standard.bool(forKey: Self.simulationModeEnabledDefaultsKey)
        let savedAutoExplorationEnabled: Bool = {
            if UserDefaults.standard.object(forKey: Self.autoExplorationEnabledDefaultsKey) != nil {
                return UserDefaults.standard.bool(forKey: Self.autoExplorationEnabledDefaultsKey)
            }
            return true
        }()
        let savedLandmarkNotificationEnabled: Bool = {
            if UserDefaults.standard.object(forKey: Self.landmarkNotificationEnabledDefaultsKey) != nil {
                return UserDefaults.standard.bool(forKey: Self.landmarkNotificationEnabledDefaultsKey)
            }
            return true
        }()
        let savedRecapNotificationEnabled: Bool = {
            if UserDefaults.standard.object(forKey: Self.recapNotificationEnabledDefaultsKey) != nil {
                return UserDefaults.standard.bool(forKey: Self.recapNotificationEnabledDefaultsKey)
            }
            return true
        }()
        let savedVirtualSpeedKmh: Double = {
            guard UserDefaults.standard.object(forKey: Self.virtualTargetSpeedDefaultsKey) != nil else {
                return VirtualSpeedPreset.jog.kilometersPerHour
            }
            return min(120.0, max(1.0, UserDefaults.standard.double(forKey: Self.virtualTargetSpeedDefaultsKey)))
        }()
        let savedLandmarkDensity = UserDefaults.standard.string(forKey: Self.landmarkDensityDefaultsKey)
            .flatMap(LandmarkDisplayDensity.init(rawValue:)) ?? .smart
        let savedDailyHistoryScope = UserDefaults.standard.string(forKey: Self.dailyHistoryScopeDefaultsKey)
            .flatMap(DailyHistoryScope.init(rawValue:)) ?? .local
        self.appLanguage = savedLanguage
        speechService.preferredLanguage = savedLanguage.resolved
        self.appearanceMode = savedAppearance
        self.themePreset = savedPreset
        self.fogEdgeStyle = savedFogEdge
        self.selectedHistoricalMapLayer = savedHistoricalLayer
        self.historicalMapOpacity = savedHistoricalOpacity
        self.isSimulationModeEnabled = savedSimulationEnabled
        self.isAutoExplorationEnabled = savedAutoExplorationEnabled
        self.isLandmarkNotificationEnabled = savedLandmarkNotificationEnabled
        self.isRecapNotificationEnabled = savedRecapNotificationEnabled
        self.landmarkDisplayDensity = savedLandmarkDensity
        self.dailyHistoryScope = savedDailyHistoryScope
        self.mapStyle = (savedAppearance == .light) ? .lightMuted : .darkMuted

        // Load bundled dual-tier JSON landmarks (50+ real Taiwan & world heritage sites)
        let bundledLandmarks = LandmarkCatalog.loadBundled(from: Bundle.main)

        var loadErrorText: String?
        var restored: ExplorerProgress
        var shouldMigrateLegacyCells = false
        do {
            let merged = try persistence.loadMerged(with: binaryStore)
            restored = merged.progress ?? ExplorerProgress(referenceAreaSquareMeters: configuration.referenceAreaSquareMeters)
            shouldMigrateLegacyCells = merged.didMigrateLegacyCells
        } catch {
            Self.logger.error("Failed to load explorer progress: \(error.localizedDescription, privacy: .public)")
            let backupFileName = Self.preserveCorruptProgressFile(at: persistence.fileURL)
            restored = ExplorerProgress(referenceAreaSquareMeters: configuration.referenceAreaSquareMeters)
            if let backupFileName {
                loadErrorText = "讀取既有探索紀錄失敗（\(error.localizedDescription)），已將損毀原檔備份保留為 \(backupFileName)，並以新狀態啟動。"
            } else {
                loadErrorText = "讀取既有探索紀錄失敗（\(error.localizedDescription)），已暫時以新狀態啟動。"
            }
        }

        let engine = FogOfWarEngine(
            progress: restored,
            landmarks: bundledLandmarks,
            configuration: configuration
        )
        self.fogEngine = engine

        var shouldSaveAfterStartup = shouldMigrateLegacyCells
        if !restored.exploredCells.isEmpty || !restored.routeHistory.isEmpty {
            let backfilledCount = engine.backfillVisitedCountries()
            if backfilledCount > 0 || !engine.progress.pendingGeocodeTiles.isEmpty {
                shouldSaveAfterStartup = true
            }
        }

        let geofence = HeritageGeofenceManager()
        geofence.isArrivalNotificationEnabled = savedLandmarkNotificationEnabled
        self.geofenceManager = geofence

        let virtualPlayer = VirtualPlayerEngine(
            initialRoute: VirtualRouteCatalog.taipeiHeritageExpress,
            baseMetersPerSecond: 1.4,
            speedMultiplier: 5.0
        )
        let service = LocationTrackingService(
            initialMode: savedSimulationEnabled ? .virtual : .gps,
            virtualPlayer: virtualPlayer,
            fogEngine: engine,
            geofenceManager: geofence
        )
        service.setVirtualSpeed(kmh: savedVirtualSpeedKmh)
        if savedSimulationEnabled {
            engine.enterVirtualSandbox()
            service.startVirtualJoystickMode(at: service.currentCoordinate ?? restored.routeHistory.last?.coordinate)
        }
        self.locationService = service

        let initialProgress = engine.progress
        self.progress = initialProgress
        self.unlockedLandmarkIDs = Set(initialProgress.unlockedLandmarks.keys)
        self.persistenceErrorMessage = loadErrorText

        self.cachedRegionReport = RegionExplorationSummary.summarize(progress: initialProgress, landmarks: engine.landmarks)
        self.cachedEraCoverage = RegionExplorationSummary.summarizeEraCoverage(progress: initialProgress, landmarks: engine.landmarks)
        self.cachedTimelineSummary = HistoricalTimelineSummary.build(from: initialProgress, landmarks: engine.landmarks)
        self.cachedTopRevisitedHotspots = engine.topRevisitedHotspots(limit: 5)
        self.cachedTopUpcomingMedals = AchievementEvaluator.topUpcomingMedals(
            from: engine.medals,
            progress: initialProgress,
            landmarks: engine.landmarks,
            limit: 2
        )
        let refCoord = service.currentCoordinate ?? initialProgress.routeHistory.last?.coordinate
        if let refCoord {
            self.cachedNearestLockedLandmarks = engine.nearestLockedLandmarks(from: refCoord, limit: 3)
        }
        self.latestWidgetSnapshot = WidgetSnapshotStore.makeSnapshot(
            from: initialProgress,
            landmarks: engine.landmarks,
            currentCoordinate: refCoord
        )
        self.lastStatsCellCount = initialProgress.exploredCells.count
        self.lastStatsUnlockedCount = initialProgress.unlockedLandmarks.count
        self.lastStatsEarnedMedalsCount = initialProgress.earnedMedals.count
        self.lastStatsMaxVisitCount = initialProgress.maxVisitCount
        self.lastStatsVisitCountsHash = initialProgress.landmarkVisitCounts.hashValue
        self.lastStatsDistanceBucket = Int(initialProgress.totalDistanceMeters / 25.0)

        refreshStoredJourneys()
        archiveUnfinishedFormalJourneyOnLaunchIfNeeded(progress: initialProgress)
        refreshBinaryFileSize()
        bindServices()

        if !initialProgress.pendingGeocodeTiles.isEmpty {
            placeGeocodingService.enqueuePendingTiles(initialProgress.pendingGeocodeTiles)
        }

        refreshRecapsInBackground()
        refreshNotificationAuthorizationStatus()
        scheduleNextRecapNotificationIfNeeded()

        if shouldSaveAfterStartup {
            schedulePersistenceSave()
        }
    }

    // MARK: - Derived Read-Only Properties

    /// Whether the engine is currently running inside an isolated virtual-walk sandbox.
    public var isInVirtualSandbox: Bool {
        fogEngine.isInVirtualSandbox
    }

    /// Lazily derived tile key set (computed on demand rather than rebuilt on every GPS update).
    public var exploredTiles: Set<FogTileKey> {
        progress.exploredTileKeys
    }

    public var landmarks: [HistoricalLandmark] {
        fogEngine.landmarks
    }

    public var medals: [Medal] {
        fogEngine.medals
    }

    public var powerProfile: TrackingPowerProfile {
        locationService.powerProfile
    }

    public var datumConversionMode: CoordinateConverter.DatumConversionMode {
        locationService.datumConversionMode
    }

    public var canUndoErase: Bool {
        fogEngine.canUndoErase
    }

    public var topRevisitedHotspots: [RevisitHotspot] {
        cachedTopRevisitedHotspots
    }

    public var topUpcomingMedals: [MedalProgressItem] {
        cachedTopUpcomingMedals
    }

    public var currentUnlockItem: UnlockCelebrationItem? {
        unlockQueue.first
    }

    public var currentUnlockQueueIndex: Int {
        min(max(1, currentBatchCompleted + 1), max(1, currentBatchTotal))
    }

    public var nearestLockedLandmarkInfo: (landmark: HistoricalLandmark, distanceMeters: Double)? {
        guard let current = locationService.currentCoordinate else { return nil }
        return fogEngine.nearestLockedLandmark(from: current)
    }

    public var formattedExploredArea: String {
        let area = progress.exploredAreaSquareMeters
        if area >= 1_000_000 {
            return String(format: "%.2f km²", area / 1_000_000.0)
        } else if area >= 10_000 {
            return String(format: "%.1fK m²", area / 1_000.0)
        } else {
            return String(format: "%.0f m²", area)
        }
    }

    public var formattedExploredPercentage: String {
        let pct = progress.exploredPercentage
        if pct < 0.01 && pct > 0 {
            return "<0.01%"
        } else if pct < 10 {
            return String(format: "%.2f%%", pct)
        } else {
            return String(format: "%.1f%%", pct)
        }
    }

    public var formattedTotalDistance: String {
        CoordinateConverter.formatDistance(progress.totalDistanceMeters)
    }

    public var formattedLandmarkRatio: String {
        "\(progress.unlockedLandmarks.count) / \(landmarks.count)"
    }

    public var formattedAltitude: String {
        String(format: "%.0f m", locationService.currentAltitudeMeters)
    }

    public var formattedElevationGain: String {
        String(format: "+%.0f m", progress.totalElevationGainMeters)
    }

    public var formattedSpeedKmh: String {
        String(format: "%.1f km/h", locationService.speedKilometersPerHour)
    }

    // MARK: - Theme, Appearance & Fog Style Controls

    public func resolvedPalette(for systemColorScheme: ColorScheme) -> ThemePalette {
        let useDark: Bool
        switch appearanceMode {
        case .dark: useDark = true
        case .light: useDark = false
        case .system: useDark = (systemColorScheme == .dark)
        }
        return themePreset.palette(isDark: useDark)
    }

    public var resolvedLanguage: AppLanguage {
        appLanguage.resolved
    }

    public func setAppLanguage(_ language: AppLanguage) {
        MistTheme.Haptics.lightTap()
        appLanguage = language
        UserDefaults.standard.set(language.rawValue, forKey: Self.appLanguageDefaultsKey)
        speechService.preferredLanguage = language.resolved
    }

    public func setAppearanceMode(_ mode: AppearanceMode) {
        appearanceMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.appearanceDefaultsKey)
        if mapStyle != .satelliteHybrid {
            switch mode {
            case .light: mapStyle = .lightMuted
            case .dark: mapStyle = .darkMuted
            case .system: mapStyle = .standard
            }
        }
    }

    public func setThemePreset(_ preset: AppThemePreset) {
        themePreset = preset
        UserDefaults.standard.set(preset.rawValue, forKey: Self.themePresetDefaultsKey)
    }

    public func setFogEdgeStyle(_ style: FogEdgeStyle) {
        MistTheme.Haptics.lightTap()
        fogEdgeStyle = style
        UserDefaults.standard.set(style.rawValue, forKey: Self.fogEdgeStyleDefaultsKey)
    }

    public func setHistoricalMapLayer(_ layer: HistoricalMapLayer) {
        MistTheme.Haptics.lightTap()
        selectedHistoricalMapLayer = layer
        UserDefaults.standard.set(layer.rawValue, forKey: Self.historicalMapLayerDefaultsKey)
    }

    public func setHistoricalMapOpacity(_ opacity: Double) {
        let clamped = min(1.0, max(0.25, opacity))
        historicalMapOpacity = clamped
        UserDefaults.standard.set(clamped, forKey: Self.historicalMapOpacityDefaultsKey)
    }

    public func toggleQuickDarkLight() {
        MistTheme.Haptics.lightTap()
        setAppearanceMode(appearanceMode == .light ? .dark : .light)
    }

    // MARK: - Era Time-Scrubber & GPS Drift Eraser

    public func selectEraFilter(_ era: HistoricalEra?) {
        MistTheme.Haptics.lightTap()
        selectedEraFilter = era
        if let era, let firstInEra = fogEngine.landmarks(in: era).first {
            isFollowingUser = false
            cameraCommand = .flyToLandmark(firstInEra, spanMeters: 2_600)
        }
    }

    public func toggleEraserMode() {
        MistTheme.Haptics.mediumImpact()
        isEraserMode.toggle()
        if isEraserMode {
            isFollowingUser = false
            if locationService.isTrackingActive {
                locationService.pauseTracking()
            }
            lastEraseSummary = L10n.tr("單指點擊或拖曳塗抹地圖即可擦除 GPS 漂移迷霧（雙指移動地圖）", lang: resolvedLanguage)
        } else {
            fogEngine.endEraseStroke()
            lastEraseSummary = nil
        }
    }

    public func beginEraseStroke() {
        fogEngine.beginEraseStroke()
    }

    public func endEraseStroke() {
        fogEngine.endEraseStroke()
    }

    public func eraseFog(at coordinate: GeoCoordinate) {
        let result = fogEngine.eraseFog(around: coordinate, radiusMeters: eraserRadiusMeters)
        syncSnapshotFromEngine(requiresFullFogRefresh: result.erasedCellCount > 0)
        if result.erasedCellCount > 0 || result.erasedRoutePointCount > 0 {
            MistTheme.Haptics.lightTap()
            if !fogEngine.isInVirtualSandbox && result.erasedRoutePointCount > 0 {
                do {
                    if try journeyStore.applyErasure(around: coordinate, radiusMeters: eraserRadiusMeters, landmarks: landmarks) {
                        refreshStoredJourneys()
                    }
                } catch {
                    Self.logger.error("Failed to synchronize erasure to archived journeys: \(error.localizedDescription, privacy: .public)")
                }
            }
            lastEraseSummary = L10n.fmt("已擦除 %d 格迷霧、%d 個漂移點", lang: resolvedLanguage, result.erasedCellCount, result.erasedRoutePointCount)
            schedulePersistenceSave()
        }
    }

    public func undoLastErase() {
        guard fogEngine.undoLastErase() else { return }
        MistTheme.Haptics.mediumImpact()
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        lastEraseSummary = L10n.tr("已復原上一步擦除操作", lang: resolvedLanguage)
        schedulePersistenceSave()
    }

    // MARK: - Low-Power Heritage Geofencing

    public func setGeofencingEnabled(_ enabled: Bool) {
        MistTheme.Haptics.lightTap()
        geofenceManager.setGeofencingEnabled(
            enabled,
            landmarks: landmarks,
            unlockedStages: progress.landmarkVisitCounts,
            currentCoordinate: locationService.currentCoordinate
        )
    }

    public func openSystemSettings() {
        #if canImport(UIKit)
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
        #endif
    }

    /// Processes a background/foreground geofence entry event for a heritage landmark,
    /// marking a track break first so no spurious straight line is interpolated across the map.
    public func handleGeofenceLandmarkEntry(landmarkID: String) {
        guard let landmark = landmarks.first(where: { $0.id == landmarkID }) else { return }
        fogEngine.markTrackBreak()
        let result = fogEngine.processLocation(landmark.coordinate, timestamp: Date())
        handleRevealResult(result)
    }

    // MARK: - Exploration Controls

    public func toggleExploration() {
        MistTheme.Haptics.mediumImpact()
        if isEraserMode {
            isEraserMode = false
        }
        if locationService.isTrackingActive {
            locationService.pauseTracking()
            finalizeAndArchiveLiveJourneyIfNeeded()
        } else {
            if locationService.trackingMode == .virtual {
                enterVirtualSandboxIfNeeded()
            } else {
                exitVirtualSandboxIfNeeded()
                markFormalJourneyStarted()
            }
            fogEngine.beginJourney()
            isFollowingUser = true
            locationService.startTracking()
        }
    }

    public func finalizeAndArchiveLiveJourneyIfNeeded(explicitTitle: String? = nil) {
        guard !fogEngine.isInVirtualSandbox else { return }
        let source: JourneySource = (locationService.trackingMode == .gps) ? .liveGPS : .virtualWalk
        let defaultTitle = explicitTitle ?? (locationService.trackingMode == .virtual ? locationService.selectedRoute.name : nil)
        if let record = fogEngine.finalizeCurrentJourney(title: defaultTitle, source: source),
           record.routePoints.count >= 2 {
            persistJourneyRecord(record)
        }
        clearFormalJourneyMarker()
    }

    public func setTrackingMode(_ mode: TrackingMode) {
        MistTheme.Haptics.lightTap()
        isVirtualCruiseLocked = false
        if mode == .virtual {
            enterVirtualSandboxIfNeeded()
        } else {
            locationService.updateJoystick(headingDegrees: locationService.headingDegrees, throttle: 0)
            exitVirtualSandboxIfNeeded()
        }
        locationService.setTrackingMode(mode)
        if mode == .virtual {
            isFollowingUser = true
            cameraCommand = .focusPlayer(spanMeters: 750)
        }
    }

    /// Enables or disables the settings-gated simulation sandbox (defaults to `false`).
    /// Enabling enters the isolated virtual sandbox and prepares joystick free roam (standing still until moved);
    /// disabling stops virtual movement, exits the sandbox cleanly, and restores real GPS tracking.
    public func setSimulationModeEnabled(_ enabled: Bool) {
        MistTheme.Haptics.lightTap()
        isSimulationModeEnabled = enabled
        isVirtualCruiseLocked = false
        UserDefaults.standard.set(enabled, forKey: Self.simulationModeEnabledDefaultsKey)

        if enabled {
            if isEraserMode {
                isEraserMode = false
            }
            enterVirtualSandboxIfNeeded()
            locationService.setTrackingMode(.virtual)
            let savedSpeed: Double = {
                guard UserDefaults.standard.object(forKey: Self.virtualTargetSpeedDefaultsKey) != nil else {
                    return locationService.virtualTargetSpeedKmh
                }
                return min(120.0, max(1.0, UserDefaults.standard.double(forKey: Self.virtualTargetSpeedDefaultsKey)))
            }()
            locationService.setVirtualSpeed(kmh: savedSpeed)
            locationService.startVirtualJoystickMode(
                at: locationService.currentCoordinate ?? progress.routeHistory.last?.coordinate
            )
            fogEngine.beginJourney()
            isFollowingUser = true
            cameraCommand = .focusPlayer(spanMeters: 420)
        } else {
            locationService.updateJoystick(headingDegrees: locationService.headingDegrees, throttle: 0)
            locationService.pauseTracking()
            exitVirtualSandboxIfNeeded()
            locationService.setTrackingMode(.gps)
            if isAutoExplorationEnabled {
                startRealGPSExplorationIfNeeded()
            }
        }
    }

    /// Toggles automatic real-GPS exploration recording (defaults to `true`).
    /// Turning it off immediately pauses GPS updates and archives the current journey.
    public func setAutoExplorationEnabled(_ enabled: Bool) {
        MistTheme.Haptics.lightTap()
        isAutoExplorationEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.autoExplorationEnabledDefaultsKey)

        guard !isSimulationModeEnabled else { return }
        if enabled {
            startRealGPSExplorationIfNeeded()
        } else {
            locationService.pauseTracking()
            finalizeAndArchiveLiveJourneyIfNeeded()
        }
    }

    /// Starts real-GPS fog exploration automatically when enabled and not in simulation mode.
    /// Never starts virtual player auto-walking.
    public func startRealGPSExplorationIfNeeded() {
        guard !isSimulationModeEnabled,
              isAutoExplorationEnabled,
              locationService.trackingMode == .gps,
              !locationService.isTrackingActive else {
            return
        }
        exitVirtualSandboxIfNeeded()
        markFormalJourneyStarted()
        fogEngine.beginJourney()
        locationService.startTracking()
    }

    public func switchSimulationToJoystick() {
        guard isSimulationModeEnabled else { return }
        MistTheme.Haptics.lightTap()
        isVirtualCruiseLocked = false
        enterVirtualSandboxIfNeeded()
        locationService.setTrackingMode(.virtual)
        locationService.startVirtualJoystickMode(at: locationService.currentCoordinate)
        isFollowingUser = true
    }

    public func updateVirtualJoystick(headingDegrees: Double, throttle: Double) {
        guard isSimulationModeEnabled else { return }
        if !fogEngine.isInVirtualSandbox {
            enterVirtualSandboxIfNeeded()
        }
        if locationService.trackingMode != .virtual {
            locationService.setTrackingMode(.virtual)
        }
        if !locationService.isJoystickActive {
            locationService.startVirtualJoystickMode(at: locationService.currentCoordinate)
        }
        if throttle > 0.08 {
            isFollowingUser = true
        }
        locationService.updateJoystick(headingDegrees: headingDegrees, throttle: throttle)
    }

    public func setVirtualTargetSpeed(kmh: Double) {
        let clamped = min(120.0, max(1.0, kmh))
        UserDefaults.standard.set(clamped, forKey: Self.virtualTargetSpeedDefaultsKey)
        locationService.setVirtualSpeed(kmh: clamped)
    }

    public func selectVirtualSpeedPreset(_ preset: VirtualSpeedPreset) {
        MistTheme.Haptics.lightTap()
        setVirtualTargetSpeed(kmh: preset.kilometersPerHour)
    }

    public var activeVirtualSpeedPreset: VirtualSpeedPreset? {
        let current = locationService.virtualTargetSpeedKmh
        return VirtualSpeedPreset.allCases.first { abs($0.kilometersPerHour - current) < 0.5 }
    }

    public func setLandmarkDisplayDensity(_ density: LandmarkDisplayDensity) {
        MistTheme.Haptics.lightTap()
        landmarkDisplayDensity = density
        UserDefaults.standard.set(density.rawValue, forKey: Self.landmarkDensityDefaultsKey)
    }

    public func setDailyHistoryScope(_ scope: DailyHistoryScope) {
        MistTheme.Haptics.lightTap()
        dailyHistoryScope = scope
        UserDefaults.standard.set(scope.rawValue, forKey: Self.dailyHistoryScopeDefaultsKey)
    }

    // MARK: - Notification Preferences (Both Default Enabled)

    public func refreshNotificationAuthorizationStatus() {
        Task { @MainActor [weak self] in
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            self?.notificationAuthorizationStatus = settings.authorizationStatus
        }
    }

    public func setLandmarkNotificationEnabled(_ enabled: Bool) {
        MistTheme.Haptics.lightTap()
        isLandmarkNotificationEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.landmarkNotificationEnabledDefaultsKey)
        geofenceManager.isArrivalNotificationEnabled = enabled
        if enabled {
            requestNotificationPermissionIfNeeded()
        } else {
            refreshNotificationAuthorizationStatus()
        }
    }

    public func setRecapNotificationEnabled(_ enabled: Bool) {
        MistTheme.Haptics.lightTap()
        isRecapNotificationEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.recapNotificationEnabledDefaultsKey)
        if enabled {
            requestNotificationPermissionIfNeeded()
            scheduleNextRecapNotificationIfNeeded()
        } else {
            Task { @MainActor [weak self] in
                let center = UNUserNotificationCenter.current()
                let pending = await center.pendingNotificationRequests()
                let recapIDs = pending
                    .map(\.identifier)
                    .filter { $0.hasPrefix("mist_of_eras.recap_opening.") }
                if !recapIDs.isEmpty {
                    center.removePendingNotificationRequests(withIdentifiers: recapIDs)
                }
                self?.refreshNotificationAuthorizationStatus()
            }
        }
    }

    private func requestNotificationPermissionIfNeeded() {
        Task { @MainActor [weak self] in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            }
            let updated = await center.notificationSettings()
            self?.notificationAuthorizationStatus = updated.authorizationStatus
        }
    }

    private func postBackgroundLandmarkUnlockNotificationIfNeeded(for landmark: HistoricalLandmark) {
        guard isLandmarkNotificationEnabled else { return }
        #if canImport(UIKit)
        guard UIApplication.shared.applicationState == .background else { return }
        #endif
        let lang = resolvedLanguage
        let title = L10n.tr("解鎖歷史遺跡", lang: lang)
        let body = L10n.fmt("已親臨「%@」，故事與認證獎狀已收錄至圖鑑。", lang: lang, landmark.localizedName(for: lang))
        let requestID = "mist_of_eras.landmark_unlock.\(landmark.id)"
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                return
            }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let request = UNNotificationRequest(identifier: requestID, content: content, trigger: nil)
            try? await center.add(request)
        }
    }

    // MARK: - Great-Circle Flight Arc Records (Never Clears Fog or Inflates Walking Stats)

    public func addFlight(
        from departure: Airport,
        to arrival: Airport,
        date: Date = Date(),
        flightNumber: String? = nil,
        airline: String? = nil
    ) {
        MistTheme.Haptics.mediumImpact()
        let flight = FlightRecord(
            from: departure,
            to: arrival,
            flightDate: date,
            flightNumber: flightNumber,
            airline: airline
        )
        fogEngine.addFlight(flight)
        syncSnapshotFromEngine()
        refreshRecapsInBackground()
        schedulePersistenceSave()
    }

    @discardableResult
    public func importFlightCSVData(_ data: Data) throws -> Int {
        let parsed = try FlightCSVImporter.importFlights(from: data)
        fogEngine.addFlights(parsed)
        syncSnapshotFromEngine()
        refreshRecapsInBackground()
        schedulePersistenceSave()
        MistTheme.Haptics.mediumImpact()
        return parsed.count
    }

    @discardableResult
    public func importSampleFlightsCSV() -> Int {
        guard let parsed = try? FlightCSVImporter.importFlights(from: FlightCSVImporter.sampleFlightsCSV) else {
            return 0
        }
        fogEngine.addFlights(parsed)
        syncSnapshotFromEngine()
        refreshRecapsInBackground()
        schedulePersistenceSave()
        MistTheme.Haptics.mediumImpact()
        return parsed.count
    }

    public func deleteFlight(id: UUID) {
        MistTheme.Haptics.lightTap()
        fogEngine.deleteFlight(id: id)
        syncSnapshotFromEngine()
        refreshRecapsInBackground()
        schedulePersistenceSave()
    }

    public func setPowerProfile(_ profile: TrackingPowerProfile) {
        MistTheme.Haptics.lightTap()
        locationService.setPowerProfile(profile)
    }

    public func setDatumConversionMode(_ mode: CoordinateConverter.DatumConversionMode) {
        MistTheme.Haptics.lightTap()
        locationService.datumConversionMode = mode
    }

    public func selectRoute(_ route: VirtualRoute) {
        MistTheme.Haptics.lightTap()
        isVirtualCruiseLocked = false
        enterVirtualSandboxIfNeeded()
        if locationService.trackingMode != .virtual {
            locationService.setTrackingMode(.virtual)
        }
        locationService.selectRoute(route)
        isFollowingUser = false
        cameraCommand = .fitRoute(route)
        isRoutePickerPresented = false
    }

    /// Previews a themed walking route on the map for real-world GPS following without switching into virtual mode.
    public func selectGuidedThemedRoute(_ route: VirtualRoute?) {
        MistTheme.Haptics.lightTap()
        activeGuidedRoute = route
        if let route {
            selectedTab = .explore
            isFollowingUser = false
            cameraCommand = .fitRoute(route)
        }
    }

    public func flyToThemedRouteStart(_ route: VirtualRoute) {
        guard let first = route.waypoints.first else { return }
        selectedTab = .explore
        isFollowingUser = false
        cameraCommand = .focusCoordinate(first, spanMeters: 650)
    }

    public func startFreeRoam() {
        MistTheme.Haptics.mediumImpact()
        enterVirtualSandboxIfNeeded()
        fogEngine.beginJourney()
        isFollowingUser = true
        locationService.startFreeRoam(from: locationService.currentCoordinate)
        cameraCommand = .focusPlayer(spanMeters: 650)
        isRoutePickerPresented = false
    }

    private func enterVirtualSandboxIfNeeded() {
        guard !fogEngine.isInVirtualSandbox else { return }
        flushPersistenceNow()
        fogEngine.enterVirtualSandbox()
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
    }

    private func exitVirtualSandboxIfNeeded() {
        guard fogEngine.isInVirtualSandbox else { return }
        fogEngine.exitVirtualSandbox()
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
    }

    private func markFormalJourneyStarted() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.activeFormalJourneyStartDefaultsKey)
    }

    private func clearFormalJourneyMarker() {
        UserDefaults.standard.removeObject(forKey: Self.activeFormalJourneyStartDefaultsKey)
    }

    private func archiveUnfinishedFormalJourneyOnLaunchIfNeeded(progress: ExplorerProgress) {
        guard let startedEpoch = UserDefaults.standard.object(forKey: Self.activeFormalJourneyStartDefaultsKey) as? Double else {
            return
        }
        defer { clearFormalJourneyMarker() }

        let markerDate = Date(timeIntervalSince1970: startedEpoch)
        let latestArchivedEnd = storedJourneys.map(\.endedAt).max() ?? .distantPast
        let cutoff = max(markerDate.addingTimeInterval(-5), latestArchivedEnd.addingTimeInterval(1))
        let unarchivedPoints = progress.routeHistory.filter { $0.timestamp >= cutoff }
        guard unarchivedPoints.count >= 2 else { return }

        let recovered = JourneyAnalyzer.buildJourneyRecord(
            source: .liveGPS,
            routePoints: unarchivedPoints,
            newlyClearedCellCount: 0,
            landmarks: landmarks,
            interpolationStepMeters: fogEngine.configuration.interpolationStepMeters,
            maxSegmentJumpMeters: fogEngine.configuration.maxTrackJumpMeters
        )
        persistJourneyRecord(recovered)
    }

    public func setSpeedMultiplier(_ multiplier: Double) {
        MistTheme.Haptics.lightTap()
        locationService.setSpeedMultiplier(multiplier)
    }

    public func recenterOnPlayer() {
        MistTheme.Haptics.lightTap()
        isFollowingUser = true
        cameraCommand = .focusPlayer(spanMeters: 380)
    }

    public func fitActiveRoute() {
        MistTheme.Haptics.lightTap()
        isFollowingUser = false
        cameraCommand = .fitRoute(locationService.selectedRoute)
    }

    public func cycleMapStyle() {
        MistTheme.Haptics.lightTap()
        let styles = MapAppearanceStyle.allCases
        if let idx = styles.firstIndex(of: mapStyle) {
            mapStyle = styles[(idx + 1) % styles.count]
        }
    }

    // MARK: - Landmarks, Progressive Stage, Journal Notes, Wishlist & Certificates

    public func isWishlisted(_ landmarkID: String) -> Bool {
        progress.wishlistLandmarkIDs.contains(landmarkID)
    }

    public func toggleWishlist(landmarkID: String) {
        MistTheme.Haptics.lightTap()
        _ = fogEngine.toggleWishlist(landmarkID: landmarkID)
        syncSnapshotFromEngine()
        schedulePersistenceSave()
    }

    public func unlockStage(for landmarkID: String) -> LandmarkUnlockStage {
        fogEngine.unlockStage(forLandmark: landmarkID)
    }

    public func visitCount(for landmarkID: String) -> Int {
        fogEngine.visitCount(forLandmark: landmarkID)
    }

    public func note(for landmarkID: String) -> LandmarkNote? {
        fogEngine.note(for: landmarkID)
    }

    public func saveNote(for landmarkID: String, content: String, mood: String) {
        fogEngine.saveNote(for: landmarkID, content: content, mood: mood)
        syncSnapshotFromEngine()
        schedulePersistenceSave()
    }

    public func deleteNote(for landmarkID: String) {
        fogEngine.deleteNote(for: landmarkID)
        syncSnapshotFromEngine()
        schedulePersistenceSave()
    }

    public func openLandmarkStory(_ landmark: HistoricalLandmark) {
        selectedStoryLandmark = landmark
    }

    public func flyToLandmark(_ landmark: HistoricalLandmark) {
        selectedTab = .explore
        isFollowingUser = false
        cameraCommand = .flyToLandmark(landmark, spanMeters: 520)
    }

    public func flyToCoordinate(_ coordinate: GeoCoordinate) {
        selectedTab = .explore
        isFollowingUser = false
        cameraCommand = .focusCoordinate(coordinate, spanMeters: 550)
    }

    public func openCertificate(_ certificate: Certificate) {
        selectedCertificate = certificate
    }

    public func certificate(forLandmarkID landmarkID: String) -> Certificate? {
        progress.certificates.first { $0.landmarkID == landmarkID }
    }

    public func updateExplorerName(_ newName: String) {
        fogEngine.setExplorerName(newName)
        syncSnapshotFromEngine()
        schedulePersistenceSave()
    }

    public func deleteStoredJourney(id: UUID) {
        do {
            try journeyStore.deleteJourney(id: id)
            refreshStoredJourneys()
        } catch {
            Self.logger.error("Failed to delete SwiftData journey: \(error.localizedDescription, privacy: .public)")
            persistenceErrorMessage = "刪除旅程紀錄失敗：\(error.localizedDescription)"
        }
    }

    // MARK: - GPX / CSV Import & Export / Local Backup

    public func importSampleTaipeiGPX() {
        do {
            let report = try GPXCodec.importGPX(GPXCodec.sampleTaipeiTourGPX, into: fogEngine)
            handleImportReport(report)
            if let northGate = landmarks.first(where: { $0.id == "taipei-north-gate" }) {
                isFollowingUser = false
                cameraCommand = .flyToLandmark(northGate, spanMeters: 1_900)
            }
        } catch {
            Self.logger.error("Sample GPX import failed: \(error.localizedDescription, privacy: .public)")
            persistenceErrorMessage = "匯入範例 GPX 失敗：\(error.localizedDescription)"
        }
    }

    public func importGPXData(_ data: Data) throws {
        let report = try GPXCodec.importGPX(data: data, into: fogEngine)
        handleImportReport(report)
        focusOnLatestRoutePointIfAvailable()
    }

    public func importCSVData(_ data: Data) throws {
        let report = try CSVTrackImporter.importCSV(data: data, into: fogEngine)
        handleImportReport(report)
        focusOnLatestRoutePointIfAvailable()
    }

    /// Imports Google Maps Timeline JSON (`semanticSegments`, Takeout `Records.json`,
    /// `Semantic Location History`) or `.kml`, archiving ground journeys to SwiftData
    /// while keeping air legs as great-circle flight arcs.
    @discardableResult
    public func importGoogleTimelineData(_ data: Data, fileName: String? = nil) throws -> GoogleTimelineImportReport {
        exitVirtualSandboxIfNeeded()
        let report = try GoogleTimelineImporter.importData(data, fileName: fileName, into: fogEngine)
        lastGoogleTimelineReport = report

        for journey in report.journeys {
            persistJourneyRecord(journey)
        }

        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        if !progress.pendingGeocodeTiles.isEmpty {
            placeGeocodingService.enqueuePendingTiles(progress.pendingGeocodeTiles)
        }
        refreshRecapsInBackground()
        flushPersistenceNow()
        MistTheme.Haptics.celebration()

        if !report.newlyUnlockedLandmarks.isEmpty {
            enqueueUnlockCelebrations(
                landmarks: report.newlyUnlockedLandmarks,
                certificates: report.newlyIssuedCertificates
            )
        }
        if let firstMedal = report.newlyEarnedMedals.first {
            showMedalToast(firstMedal)
        }
        if report.importedGroundPoints > 0 {
            focusOnLatestRoutePointIfAvailable()
        } else if let firstFlight = report.importedFlights.first {
            isFollowingUser = false
            cameraCommand = .focusCoordinate(firstFlight.arrivalCoordinate, spanMeters: 15_000)
        }
        return report
    }

    @discardableResult
    public func importSampleGoogleTimeline() -> GoogleTimelineImportReport? {
        do {
            let data = Data(GoogleTimelineImporter.sampleTimelineJSON.utf8)
            return try importGoogleTimelineData(data, fileName: "sample-timeline.json")
        } catch {
            Self.logger.error("Sample Google Timeline import failed: \(error.localizedDescription, privacy: .public)")
            persistenceErrorMessage = "匯入範例 Google 時間軸失敗：\(error.localizedDescription)"
            return nil
        }
    }

    /// Imports recent walking/running/hiking/cycling routes from Apple HealthKit through the
    /// standard `FogOfWarEngine` + `JourneyAnalyzer` + SwiftData pipeline.
    public func importHealthKitWorkouts(days: Int = 90) async {
        let (routes, _) = await healthKitImporter.fetchNewWorkoutRoutes(days: days)
        guard !routes.isEmpty else { return }

        exitVirtualSandboxIfNeeded()
        var allUnlocked: [HistoricalLandmark] = []
        var allCerts: [Certificate] = []
        var allMedals: [Medal] = []
        var totalClearedCells = 0
        var totalPoints = 0

        for route in routes where !route.points.isEmpty {
            fogEngine.markTrackBreak()
            fogEngine.beginJourney()
            var routeCleared = 0
            for point in route.points {
                let res = fogEngine.processLocation(
                    point.coordinate,
                    timestamp: point.timestamp,
                    accuracy: point.horizontalAccuracy,
                    altitudeMeters: point.altitudeMeters,
                    speedMetersPerSecond: point.speedMetersPerSecond
                )
                routeCleared += res.newlyClearedCells.count
                allUnlocked.append(contentsOf: res.newlyUnlockedLandmarks)
                allCerts.append(contentsOf: res.newlyIssuedCertificates)
                allMedals.append(contentsOf: res.newlyEarnedMedals)
            }
            totalClearedCells += routeCleared
            totalPoints += route.points.count

            let journey = JourneyAnalyzer.buildJourneyRecord(
                title: "健康 App · \(route.activityName)",
                source: .gpxImport,
                routePoints: route.points,
                newlyClearedCellCount: routeCleared,
                landmarks: landmarks,
                interpolationStepMeters: fogEngine.configuration.interpolationStepMeters,
                maxSegmentJumpMeters: fogEngine.configuration.maxTrackJumpMeters
            )
            persistJourneyRecord(journey)
        }

        fogEngine.markTrackBreak()
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        if !progress.pendingGeocodeTiles.isEmpty {
            placeGeocodingService.enqueuePendingTiles(progress.pendingGeocodeTiles)
        }
        flushPersistenceNow()
        MistTheme.Haptics.celebration()

        if !allUnlocked.isEmpty {
            enqueueUnlockCelebrations(landmarks: allUnlocked, certificates: allCerts)
        }
        if let firstMedal = allMedals.first {
            showMedalToast(firstMedal)
        }
        if totalPoints > 0 {
            focusOnLatestRoutePointIfAvailable()
        }
        lastImportReport = ImportReport(
            importedPointCount: totalPoints,
            segmentCount: routes.count,
            newlyClearedCellCount: totalClearedCells,
            addedDistanceMeters: 0,
            addedAreaSquareMeters: 0,
            newlyUnlockedLandmarks: allUnlocked,
            newlyEarnedMedals: allMedals,
            newlyIssuedCertificates: allCerts,
            warnings: []
        )
    }

    /// Performs a safe bidirectional iCloud Drive backup merge + Key-Value Store preferences sync.
    public func syncWithICloudNow() async {
        exitVirtualSandboxIfNeeded()
        _ = cloudSyncManager.syncPreferences(
            explorerName: progress.explorerName,
            themePresetRawValue: themePreset.rawValue
        )

        _ = await cloudSyncManager.syncBackup { [weak self] remoteData in
            guard let self else { return Data() }
            if let remoteData {
                let existingJourneys = (try? self.journeyStore.fetchAllJourneyRecords()) ?? []
                let merged = try BackupManager.restore(
                    from: remoteData,
                    into: self.fogEngine,
                    mode: .mergeSafely,
                    existingJourneys: existingJourneys
                )
                try self.journeyStore.replaceAllJourneys(merged.resultingJourneys)
                self.refreshStoredJourneys()
                self.syncSnapshotFromEngine(requiresFullFogRefresh: true)
                self.flushPersistenceNow()
            }
            let latestJourneys = (try? self.journeyStore.fetchAllJourneyRecords()) ?? []
            return try BackupManager.exportData(from: self.progress, journeys: latestJourneys)
        }
    }

    public func exportCurrentGPX() -> String {
        GPXCodec.exportGPX(from: progress)
    }

    public func exportBackupJSONData() throws -> Data {
        let journeys = (try? journeyStore.fetchAllJourneyRecords()) ?? []
        return try BackupManager.exportData(from: progress, journeys: journeys)
    }

    public func restoreBackupData(_ data: Data, mode: BackupRestoreMode) throws -> BackupRestoreResult {
        exitVirtualSandboxIfNeeded()
        let existingJourneys = (try? journeyStore.fetchAllJourneyRecords()) ?? []
        let result = try BackupManager.restore(
            from: data,
            into: fogEngine,
            mode: mode,
            existingJourneys: existingJourneys
        )
        try journeyStore.replaceAllJourneys(result.resultingJourneys)
        refreshStoredJourneys()
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        if !progress.pendingGeocodeTiles.isEmpty {
            placeGeocodingService.enqueuePendingTiles(progress.pendingGeocodeTiles)
        }
        schedulePersistenceSave()
        MistTheme.Haptics.celebration()
        return result
    }

    private func handleImportReport(_ report: ImportReport) {
        exitVirtualSandboxIfNeeded()
        lastImportReport = report
        if let journeyRecord = report.journeyRecord {
            persistJourneyRecord(journeyRecord)
        }
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        if !progress.pendingGeocodeTiles.isEmpty {
            placeGeocodingService.enqueuePendingTiles(progress.pendingGeocodeTiles)
        }
        schedulePersistenceSave()
        MistTheme.Haptics.celebration()

        if !report.newlyUnlockedLandmarks.isEmpty {
            enqueueUnlockCelebrations(
                landmarks: report.newlyUnlockedLandmarks,
                certificates: report.newlyIssuedCertificates
            )
        }
        if let firstMedal = report.newlyEarnedMedals.first {
            showMedalToast(firstMedal)
        }
    }

    private func focusOnLatestRoutePointIfAvailable() {
        if let lastCoord = progress.routeHistory.last?.coordinate {
            isFollowingUser = false
            cameraCommand = .focusCoordinate(lastCoord, spanMeters: 1_600)
        }
    }

    // MARK: - Celebration Queue Management

    public func dismissCurrentUnlock() {
        guard !unlockQueue.isEmpty else { return }
        unlockQueue.removeFirst()
        currentBatchCompleted += 1
        if unlockQueue.isEmpty {
            currentBatchTotal = 0
            currentBatchCompleted = 0
        }
    }

    public func readStoryFromCurrentUnlock() {
        guard let item = unlockQueue.first else { return }
        dismissCurrentUnlock()
        selectedStoryLandmark = item.landmark
    }

    public func viewCertificateFromCurrentUnlock() {
        guard let item = unlockQueue.first, let cert = item.certificate else {
            dismissCurrentUnlock()
            return
        }
        dismissCurrentUnlock()
        selectedCertificate = cert
    }

    // MARK: - Reset & Automated Verification / Demo Showcase

    public func resetAllProgress() {
        MistTheme.Haptics.mediumImpact()
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        clearFormalJourneyMarker()
        placeGeocodingService.clearPendingQueue()
        locationService.resetTracking()
        fogEngine.resetAllProgress(explorerName: progress.explorerName)
        unlockQueue.removeAll()
        currentBatchTotal = 0
        currentBatchCompleted = 0
        activeMedalToast = nil
        lastImportReport = nil
        lastEraseSummary = nil
        isEraserMode = false
        hidesPreviewRouteForShowcase = false
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        do {
            try journeyStore.deleteAllJourneys()
            refreshStoredJourneys()
            persistenceErrorMessage = nil
        } catch {
            Self.logger.error("Failed to delete SwiftData journeys: \(error.localizedDescription, privacy: .public)")
            persistenceErrorMessage = "清除旅程紀錄時發生錯誤：\(error.localizedDescription)"
        }
        let writer = persistenceWriter
        Task.detached(priority: .utility) { [weak self] in
            do {
                try await writer.deleteAll()
                await MainActor.run { [weak self] in
                    self?.binaryFogFileSizeBytes = 0
                }
            } catch {
                Self.logger.error("Failed to delete persisted progress: \(error.localizedDescription, privacy: .public)")
                await MainActor.run { [weak self] in
                    self?.persistenceErrorMessage = "清除本機存檔時發生錯誤：\(error.localizedDescription)"
                }
            }
        }
        cameraCommand = .focusPlayer(spanMeters: 1_400)
    }

    /// Runs a rapid simulated Taipei heritage walk that clears fog, unlocks North Gate &
    /// Futai Street Mansion, records elevation gain, and archives a SwiftData journey.
    public func runShowcaseDemo() {
        MistTheme.Haptics.celebration()
        exitVirtualSandboxIfNeeded()
        fogEngine.beginJourney()
        if locationService.trackingMode != .virtual {
            locationService.setTrackingMode(.virtual)
        }
        locationService.selectRoute(VirtualRouteCatalog.taipeiHeritageExpress)
        locationService.setSpeedMultiplier(10.0)
        locationService.startTracking()

        for _ in 0..<18 {
            locationService.stepVirtualPlayer(deltaTime: 1.0)
        }
        locationService.pauseTracking()
        finalizeAndArchiveLiveJourneyIfNeeded(explicitTitle: "臺北府城古蹟巡禮示範")
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        flushPersistenceNow()
        isFollowingUser = false
        if let northGate = landmarks.first(where: { $0.id == "taipei-north-gate" }) {
            cameraCommand = .flyToLandmark(northGate, spanMeters: 900)
        }
    }

    /// Runs a deterministic 4-corridor showcase near Taipei North Gate demonstrating all four
    /// `VisitDepthLevel` tiers (1x first visit, 3x familiar, 6x well-trodden, 10x legendary regular)
    /// through the real `FogOfWarEngine` with proper track breaks and >120s revisit cooldowns.
    public func runVisitDepthShowcase() {
        exitVirtualSandboxIfNeeded()
        let westLon = 121.50945
        let eastLon = 121.51295 // ~353 m West-to-East corridor length at 25.05°N
        let corridorSpecs: [(latitude: Double, passes: Int)] = [
            (25.05000, 1),  // Row 1 (North): 1x 初探 — pure cleared map
            (25.04845, 3),  // Row 2: 3x 熟悉 — subtle warmth (~172 m south)
            (25.04690, 6),  // Row 3: 6x 熟門熟路 — medium warmth (~172 m south)
            (25.04535, 10)  // Row 4 (South): 10x 傳奇常客 — deepest warmth (~172 m south)
        ]

        // Start timestamps far enough in the past so every pass advances by 180s (> 120s cooldown)
        // and finishes near current time.
        var cursorTime = Date().addingTimeInterval(-7_200)
        let revisitInterval: TimeInterval = 180.0
        let walkDuration: TimeInterval = 20.0

        for spec in corridorSpecs {
            let west = GeoCoordinate(latitude: spec.latitude, longitude: westLon)
            let east = GeoCoordinate(latitude: spec.latitude, longitude: eastLon)

            for _ in 0..<spec.passes {
                fogEngine.markTrackBreak()
                fogEngine.processLocation(west, timestamp: cursorTime)
                fogEngine.processLocation(east, timestamp: cursorTime.addingTimeInterval(walkDuration))
                cursorTime = cursorTime.addingTimeInterval(revisitInterval)
            }
        }

        fogEngine.markTrackBreak()
        syncSnapshotFromEngine(requiresFullFogRefresh: true)

        // Suppress unlock popups / medal toasts and dashed preview route for clean visual inspection.
        unlockQueue.removeAll()
        currentBatchTotal = 0
        currentBatchCompleted = 0
        activeMedalToast = nil
        showsVisitDepthHeat = true
        hidesPreviewRouteForShowcase = true
        isFollowingUser = false

        // Center slightly south of geometric midpoint (25.047675) to balance bottom tab/CTA chrome,
        // with 920m span (~0.0083° lat × 0.0091° lon) framing all 4 parallel corridors in the center.
        let showcaseCenter = GeoCoordinate(latitude: 25.04740, longitude: 121.51120)
        cameraCommand = .focusCoordinate(showcaseCenter, spanMeters: 920, animated: false)
    }

    // MARK: - Recap Exhibition Cache, Local Notification & Showcase

    public func openRecapExhibition(_ entry: RecapPeriodEntry) {
        MistTheme.Haptics.lightTap()
        recapInitialGalleryNumber = nil
        UserDefaults.standard.set(entry.id, forKey: Self.lastViewedRecapIDDefaultsKey)
        if let latestEligible = recapEntries.first(where: { $0.summary.isEligible }), latestEligible.id == entry.id {
            hasUnreadRecap = false
        }
        presentedRecapEntry = entry
    }

    /// Computes current quarterly and annual exhibition recaps off-main and caches results per period.
    public func refreshRecapsInBackground() {
        recapComputeTask?.cancel()
        let snapshot = progress
        let allLandmarks = landmarks
        let allMedals = medals
        let allJourneys = (try? journeyStore.fetchAllJourneyRecords()) ?? []
        let periods = Self.defaultRecapPeriods(referenceDate: Date())
        let lastViewedID = UserDefaults.standard.string(forKey: Self.lastViewedRecapIDDefaultsKey)

        recapComputeTask = Task.detached(priority: .utility) { [weak self] in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            var computed: [RecapPeriodEntry] = []
            computed.reserveCapacity(periods.count)

            for period in periods {
                if Task.isCancelled { return }
                let summary = RecapBuilder.build(
                    journeys: allJourneys,
                    progress: snapshot,
                    landmarks: allLandmarks,
                    medals: allMedals,
                    interval: period.interval,
                    calendar: calendar
                )
                computed.append(RecapPeriodEntry(id: period.id, summary: summary))
            }

            let unread: Bool = {
                guard let latestEligible = computed.first(where: { $0.summary.isEligible }) else {
                    return false
                }
                return latestEligible.id != lastViewedID
            }()

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.recapEntries = computed
                self.hasUnreadRecap = unread
            }
        }
    }

    /// Safely schedules a 09:00 local reminder on the morning after the current quarter ends (no duplicate requests).
    public func scheduleNextRecapNotificationIfNeeded() {
        guard isRecapNotificationEnabled else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = Date()
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)
        let quarter = ((month - 1) / 3) + 1
        let nextQuarterStartMonth = (quarter * 3) + 1
        let targetYear = nextQuarterStartMonth > 12 ? year + 1 : year
        let targetMonth = nextQuarterStartMonth > 12 ? 1 : nextQuarterStartMonth

        var triggerComponents = DateComponents()
        triggerComponents.year = targetYear
        triggerComponents.month = targetMonth
        triggerComponents.day = 1
        triggerComponents.hour = 9
        triggerComponents.minute = 0

        let requestID = "mist_of_eras.recap_opening.\(year)_Q\(quarter)"
        let seasonKey = ["春季", "夏季", "秋季", "冬季"][min(max(0, quarter - 1), 3)]
        let lang = resolvedLanguage
        let seasonLabel = L10n.tr(seasonKey, lang: lang)
        let scheduledComponents = triggerComponents

        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                return
            }
            let requests = await center.pendingNotificationRequests()
            guard !requests.contains(where: { $0.identifier == requestID }) else { return }

            let content = UNMutableNotificationContent()
            content.title = L10n.fmt("%lld %@探索特展已開幕", lang: lang, Int64(year), seasonLabel)
            content.body = L10n.tr("打開《時代迷霧》獎章獎狀館，漫步你的 11 展廳歷史探索回顧特展。", lang: lang)
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: scheduledComponents, repeats: false)
            let request = UNNotificationRequest(identifier: requestID, content: content, trigger: trigger)
            do {
                try await center.add(request)
            } catch {
                Self.logger.error("Failed to schedule recap notification: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private static func defaultRecapPeriods(referenceDate: Date) -> [(id: String, interval: DateInterval)] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let year = calendar.component(.year, from: referenceDate)
        let month = calendar.component(.month, from: referenceDate)
        let currentQuarter = ((month - 1) / 3) + 1

        var periods: [(String, DateInterval)] = []

        // Current quarter first, then previous 3 quarters
        var qYear = year
        var q = currentQuarter
        for _ in 0..<4 {
            let startMonth = (q - 1) * 3 + 1
            if let start = calendar.date(from: DateComponents(year: qYear, month: startMonth, day: 1)),
               let end = calendar.date(byAdding: DateComponents(month: 3, second: -1), to: start) {
                periods.append(("\(qYear)-Q\(q)", DateInterval(start: start, end: end)))
            }
            q -= 1
            if q < 1 {
                q = 4
                qYear -= 1
            }
        }

        // Annual exhibitions: this year, plus last year so it stays viewable after New Year
        for annualYear in [year, year - 1] {
            if let yearStart = calendar.date(from: DateComponents(year: annualYear, month: 1, day: 1)),
               let yearEnd = calendar.date(byAdding: DateComponents(year: 1, second: -1), to: yearStart) {
                periods.append(("\(annualYear)-ANNUAL", DateInterval(start: yearStart, end: yearEnd)))
            }
        }
        return periods
    }

    /// Generates a rich 1-year showcase dataset (multiple countries, cities, eras, landmarks, notes, medals)
    /// and immediately opens the 11-gallery Annual Recap Exhibition for testing and presentation.
    public func runRecapShowcase(period: String = "annual", presentExhibition: Bool = true) {
        exitVirtualSandboxIfNeeded()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei") ?? .current
        let year = calendar.component(.year, from: Date())

        let spots: [(month: Int, day: Int, hour: Int, tz: String, title: String, city: String, iso: String, coord: GeoCoordinate, endCoord: GeoCoordinate, altGain: Double)] = [
            (1, 18, 16, "Asia/Taipei", "大稻埕迪化街歷史漫步", "臺北市", "TW",
             GeoCoordinate(latitude: 25.05560, longitude: 121.50960),
             GeoCoordinate(latitude: 25.05980, longitude: 121.50910), 15),
            (2, 14, 9, "Asia/Taipei", "臺北府城北門晨間巡禮", "臺北市", "TW",
             GeoCoordinate(latitude: 25.04775, longitude: 121.51120),
             GeoCoordinate(latitude: 25.04680, longitude: 121.51050), 28),
            (3, 21, 15, "Asia/Taipei", "臺南赤崁樓午後漫步", "臺南市", "TW",
             GeoCoordinate(latitude: 22.99748, longitude: 120.20254),
             GeoCoordinate(latitude: 22.99990, longitude: 120.16060), 42),
            (5, 10, 10, "Asia/Tokyo", "京都清水寺古道健行", "京都市", "JP",
             GeoCoordinate(latitude: 34.99486, longitude: 135.78505),
             GeoCoordinate(latitude: 35.00200, longitude: 135.77850), 185),
            (7, 4, 18, "Asia/Taipei", "淡水紅毛城夕陽散步", "新北市", "TW",
             GeoCoordinate(latitude: 25.17545, longitude: 121.43292),
             GeoCoordinate(latitude: 25.17120, longitude: 121.43890), 65),
            (9, 18, 14, "Europe/Paris", "羅浮宮塞納河岸探索", "巴黎", "FR",
             GeoCoordinate(latitude: 48.86061, longitude: 2.33764),
             GeoCoordinate(latitude: 48.85300, longitude: 2.34990), 54),
            (11, 2, 8, "Asia/Taipei", "鹿港龍山寺古城踏查", "彰化縣", "TW",
             GeoCoordinate(latitude: 24.05320, longitude: 120.43680),
             GeoCoordinate(latitude: 24.05690, longitude: 120.43240), 19)
        ]

        var builtJourneys: [JourneyRecord] = []
        for spot in spots {
            var localCal = Calendar(identifier: .gregorian)
            let tz = TimeZone(identifier: spot.tz) ?? .current
            localCal.timeZone = tz
            let startDate = localCal.date(from: DateComponents(year: year, month: spot.month, day: spot.day, hour: spot.hour, minute: 15)) ?? Date()

            fogEngine.markTrackBreak()
            fogEngine.beginJourney()
            fogEngine.processLocation(spot.coord, timestamp: startDate, altitudeMeters: 15)
            fogEngine.processLocation(spot.endCoord, timestamp: startDate.addingTimeInterval(1_800), altitudeMeters: 15 + spot.altGain)
            let tileKey = CoarsePlaceGrid.tileKey(for: spot.coord)
            fogEngine.recordResolvedCity(
                tileKey: tileKey,
                countryCode: spot.iso,
                adminArea: spot.city,
                city: spot.city,
                coordinate: spot.coord,
                visitedAt: startDate,
                timeZone: tz
            )

            if let record = fogEngine.finalizeCurrentJourney(title: spot.title, source: .liveGPS) {
                let tzRecord = JourneyRecord(
                    id: record.id,
                    title: spot.title,
                    startedAt: record.startedAt,
                    endedAt: record.endedAt,
                    source: .liveGPS,
                    distanceMeters: max(record.distanceMeters, 2_400),
                    elevationGainMeters: max(record.elevationGainMeters, spot.altGain),
                    newlyClearedCellCount: max(record.newlyClearedCellCount, 18),
                    visitedLandmarkIDs: record.visitedLandmarkIDs,
                    eraCounts: record.eraCounts,
                    autoSummary: record.autoSummary,
                    routePoints: record.routePoints,
                    timeZoneIdentifier: spot.tz,
                    activeDurationSeconds: 1_800
                )
                builtJourneys.append(tzRecord)
                persistJourneyRecord(tzRecord)
            }
        }

        let noteDate1 = calendar.date(from: DateComponents(year: year, month: 2, day: 14, hour: 10)) ?? Date()
        let noteDate2 = calendar.date(from: DateComponents(year: year, month: 5, day: 10, hour: 12)) ?? Date()
        fogEngine.saveNote(
            for: "taipei-north-gate",
            content: "清晨微霧裡的承恩門紅磚特別溫潤，沿著忠孝西路慢跑撥開第一片迷霧。",
            mood: "🌅 夕陽時刻",
            updatedAt: noteDate1
        )
        fogEngine.saveNote(
            for: "world-kiyomizu",
            content: "站在清水舞台遠望京都盆地，數百年木造工藝令人屏息。",
            mood: "🏛️ 感動巡禮",
            updatedAt: noteDate2
        )

        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        unlockQueue.removeAll()
        currentBatchTotal = 0
        currentBatchCompleted = 0
        activeMedalToast = nil

        let yearStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? Date()
        let yearEnd = calendar.date(byAdding: DateComponents(year: 1, second: -1), to: yearStart) ?? Date()
        let annualInterval = DateInterval(start: yearStart, end: yearEnd)
        let annualSummary = RecapBuilder.build(
            journeys: builtJourneys,
            progress: progress,
            landmarks: landmarks,
            medals: medals,
            interval: annualInterval,
            calendar: calendar
        )
        let entry = RecapPeriodEntry(id: "\(year)-ANNUAL", summary: annualSummary)
        let q1Start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? Date()
        let q1End = calendar.date(byAdding: DateComponents(month: 3, second: -1), to: q1Start) ?? Date()
        let q1Summary = RecapBuilder.build(
            journeys: builtJourneys,
            progress: progress,
            landmarks: landmarks,
            medals: medals,
            interval: DateInterval(start: q1Start, end: q1End),
            calendar: calendar
        )
        let springEntry = RecapPeriodEntry(id: "\(year)-Q1", summary: q1Summary)
        recapEntries = [entry, springEntry]
        hasUnreadRecap = false
        selectedTab = .achievements
        if presentExhibition {
            presentedRecapEntry = (period == "quarter") ? springEntry : entry
        } else {
            presentedRecapEntry = nil
        }
    }

    /// Processes optional simulator launch arguments for automated verification and screenshots.
    public func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains("-resetProgress") {
            resetAllProgress()
        }
        if let fogIdx = arguments.firstIndex(of: "-fogStyle"),
           fogIdx + 1 < arguments.count,
           let style = FogEdgeStyle.allCases.first(where: { $0.rawValue.lowercased() == arguments[fogIdx + 1].lowercased() }) {
            setFogEdgeStyle(style)
        }
        if let histIdx = arguments.firstIndex(of: "-historicalMap"),
           histIdx + 1 < arguments.count,
           let layer = HistoricalMapLayer.allCases.first(where: { $0.rawValue.lowercased() == arguments[histIdx + 1].lowercased() }) {
            setHistoricalMapLayer(layer)
        }
        if arguments.contains("-speed10x") {
            locationService.setSpeedMultiplier(10.0)
        }
        if let galIdx = arguments.firstIndex(of: "-recapGallery"),
           galIdx + 1 < arguments.count,
           let galNum = Int(arguments[galIdx + 1]) {
            recapInitialGalleryNumber = galNum
        }
        if arguments.contains("-recapShowcase") {
            let period: String = {
                if let pIdx = arguments.firstIndex(of: "-recapPeriod"), pIdx + 1 < arguments.count {
                    return arguments[pIdx + 1].lowercased()
                }
                return "annual"
            }()
            let presentExhibition = !arguments.contains("-recapEntranceOnly")
            runRecapShowcase(period: period, presentExhibition: presentExhibition)
        } else if arguments.contains("-visitDepthShowcase") {
            runVisitDepthShowcase()
        } else if arguments.contains("-importSampleGPX") {
            importSampleTaipeiGPX()
            if arguments.contains("-dismissUnlock") {
                unlockQueue.removeAll()
                currentBatchTotal = 0
                currentBatchCompleted = 0
            }
        } else if arguments.contains("-demoShowcase") {
            runShowcaseDemo()
            if arguments.contains("-dismissUnlock") {
                unlockQueue.removeAll()
                currentBatchTotal = 0
                currentBatchCompleted = 0
            }
            if arguments.contains("-openStory"),
               let northGate = landmarks.first(where: { $0.id == "taipei-north-gate" }) {
                // Support demonstrating progressive revisit stages (e.g. -revisitNorthGate: leave + 5h/10h return)
                if arguments.contains("-revisitNorthGate") {
                    let awayCoord = GeoCoordinate(latitude: northGate.coordinate.latitude + 0.0018, longitude: northGate.coordinate.longitude)
                    fogEngine.markTrackBreak()
                    fogEngine.processLocation(awayCoord, timestamp: Date().addingTimeInterval(3_600))
                    fogEngine.markTrackBreak()
                    fogEngine.processLocation(northGate.coordinate, timestamp: Date().addingTimeInterval(18_000))
                    fogEngine.markTrackBreak()
                    fogEngine.processLocation(awayCoord, timestamp: Date().addingTimeInterval(21_600))
                    fogEngine.markTrackBreak()
                    fogEngine.processLocation(northGate.coordinate, timestamp: Date().addingTimeInterval(36_000))
                    fogEngine.saveNote(for: northGate.id, content: "夕陽下的紅磚承恩門格外莊嚴，沿著延平南路漫步至撫臺街洋樓彷彿穿越百年臺北城！", mood: "🌅 夕陽時刻")
                    syncSnapshotFromEngine(requiresFullFogRefresh: true)
                }
                unlockQueue.removeAll()
                selectedStoryLandmark = northGate
            }
            if arguments.contains("-openCertificate"),
               let firstCert = progress.certificates.first {
                unlockQueue.removeAll()
                selectedCertificate = firstCert
            }
        } else if arguments.contains("-autoStartVirtual") {
            fogEngine.beginJourney()
            locationService.setTrackingMode(.virtual)
            locationService.startTracking()
        }

        if arguments.contains("-openEraserDemo") {
            if progress.exploredCells.isEmpty {
                runShowcaseDemo()
                unlockQueue.removeAll()
            }
            isEraserMode = true
            isFollowingUser = false
            // Erase one sample drift spot near Futai Street to showcase Undo readiness
            eraseFog(at: GeoCoordinate(latitude: 25.04715, longitude: 121.51065))
        }

        if let eraIdx = arguments.firstIndex(of: "-eraFilter"),
           eraIdx + 1 < arguments.count,
           let era = HistoricalEra.allCases.first(where: { $0.rawValue.lowercased() == arguments[eraIdx + 1].lowercased() }) {
            isEraScrubberVisible = true
            selectEraFilter(era)
        }

        if arguments.contains("-enableSimulation") {
            setSimulationModeEnabled(true)
        }
        if let densityIdx = arguments.firstIndex(of: "-landmarkDensity"),
           densityIdx + 1 < arguments.count,
           let density = LandmarkDisplayDensity.allCases.first(where: { $0.rawValue.lowercased() == arguments[densityIdx + 1].lowercased() }) {
            setLandmarkDisplayDensity(density)
        }
        if arguments.contains("-importSampleGoogleTimeline") {
            _ = importSampleGoogleTimeline()
            if arguments.contains("-dismissUnlock") {
                unlockQueue.removeAll()
                currentBatchTotal = 0
                currentBatchCompleted = 0
            }
        }
        if arguments.contains("-importSampleFlights") {
            importSampleFlightsCSV()
        }
        if arguments.contains("-openFlightLog") {
            isFlightLogPresented = true
        }
        if arguments.contains("-enableGeofence") {
            setGeofencingEnabled(true)
        }
        if arguments.contains("-openDataSheet") {
            selectedTab = .settings
        }
        if arguments.contains("-openThemeStudio") {
            isThemeStudioPresented = true
        }
        if let langIdx = arguments.firstIndex(of: "-appLanguage"),
           langIdx + 1 < arguments.count,
           let lang = AppLanguage(rawValue: arguments[langIdx + 1]) {
            setAppLanguage(lang)
        }
        if let appearanceIdx = arguments.firstIndex(of: "-appearance"),
           appearanceIdx + 1 < arguments.count,
           let mode = AppearanceMode(rawValue: arguments[appearanceIdx + 1].lowercased()) {
            setAppearanceMode(mode)
        }
        if let themeIdx = arguments.firstIndex(of: "-theme"),
           themeIdx + 1 < arguments.count,
           let preset = AppThemePreset.allCases.first(where: { $0.rawValue.lowercased() == arguments[themeIdx + 1].lowercased() }) {
            setThemePreset(preset)
        }
        if let secIdx = arguments.firstIndex(of: "-atlasSection"),
           secIdx + 1 < arguments.count {
            switch arguments[secIdx + 1].lowercased() {
            case "compendium", "history":
                atlasInitialSection = .compendium
            case "regions", "stats", "timeline":
                atlasInitialSection = .regions
            case "journeys":
                atlasInitialSection = .journeys
            default:
                atlasInitialSection = .catalog
            }
        }
        if let tabArgIndex = arguments.firstIndex(of: "-openTab"),
           tabArgIndex + 1 < arguments.count {
            let tabValue = arguments[tabArgIndex + 1].lowercased()
            if let tab = AppTab(rawValue: tabValue) {
                selectedTab = tab
            }
        }

        // Auto-start real GPS exploration by default on normal launches (never auto-walks virtual player).
        let isShowcaseLaunch = arguments.contains("-demoShowcase")
            || arguments.contains("-visitDepthShowcase")
            || arguments.contains("-recapShowcase")
            || arguments.contains("-autoStartVirtual")
            || arguments.contains("-enableSimulation")
            || arguments.contains("-openEraserDemo")
        if !isShowcaseLaunch && !isSimulationModeEnabled && isAutoExplorationEnabled {
            startRealGPSExplorationIfNeeded()
        }
    }

    // MARK: - Private Wiring & Persistence

    private func bindServices() {
        locationService.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        geofenceManager.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        placeGeocodingService.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        speechService.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        cloudSyncManager.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        healthKitImporter.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        placeGeocodingService.onResolvedPlace = { [weak self] tileKey, countryCode, adminArea, city, coordinate in
            guard let self, !self.fogEngine.isInVirtualSandbox else { return }
            let earnedMedals = self.fogEngine.recordResolvedCity(
                tileKey: tileKey,
                countryCode: countryCode,
                adminArea: adminArea,
                city: city,
                coordinate: coordinate
            )
            self.syncSnapshotFromEngine()
            if let firstMedal = earnedMedals.first {
                self.showMedalToast(firstMedal)
            }
            self.schedulePersistenceSave()
        }

        locationService.revealPublisher
            .sink { [weak self] result in
                self?.handleRevealResult(result)
            }
            .store(in: &cancellables)

        geofenceManager.onEnterLandmarkRegion = { [weak self] landmarkID in
            self?.handleGeofenceLandmarkEntry(landmarkID: landmarkID)
        }
    }

    private func handleRevealResult(_ result: FogRevealResult) {
        syncSnapshotFromEngine(incrementalCells: result.updatedCells)

        if let archivedJourney = result.autoArchivedJourney, !fogEngine.isInVirtualSandbox {
            persistJourneyRecord(archivedJourney)
        }

        if !result.newlyUnlockedLandmarks.isEmpty {
            enqueueUnlockCelebrations(
                landmarks: result.newlyUnlockedLandmarks,
                certificates: result.newlyIssuedCertificates
            )
            if let firstUnlocked = result.newlyUnlockedLandmarks.first {
                postBackgroundLandmarkUnlockNotificationIfNeeded(for: firstUnlocked)
                if speechService.autoSpeakOnUnlock {
                    speechService.speak(landmark: firstUnlocked, includeFullStory: false)
                }
            }
        }

        if let firstMedal = result.newlyEarnedMedals.first {
            showMedalToast(firstMedal)
        }

        if let firstOrigin = result.newlyDiscoveredPlaceOrigins.first {
            showPlaceOriginToast(firstOrigin)
        }

        if !fogEngine.isInVirtualSandbox {
            if !progress.pendingGeocodeTiles.isEmpty {
                placeGeocodingService.enqueuePendingTiles(progress.pendingGeocodeTiles)
            }
            if !result.updatedCells.isEmpty
                || !result.newlyUnlockedLandmarks.isEmpty
                || !result.newlyEarnedMedals.isEmpty
                || !result.newlyDiscoveredPlaceOrigins.isEmpty {
                schedulePersistenceSave()
            }
        }
    }

    private func enqueueUnlockCelebrations(landmarks: [HistoricalLandmark], certificates: [Certificate]) {
        let newItems: [UnlockCelebrationItem] = landmarks.map { landmark in
            let matchedCert = certificates.first { $0.landmarkID == landmark.id }
                ?? progress.certificates.first { $0.landmarkID == landmark.id }
            return UnlockCelebrationItem(landmark: landmark, certificate: matchedCert)
        }

        if unlockQueue.isEmpty {
            currentBatchCompleted = 0
            currentBatchTotal = newItems.count
        } else {
            currentBatchTotal += newItems.count
        }
        unlockQueue.append(contentsOf: newItems)
    }

    private func syncSnapshotFromEngine(
        incrementalCells: [ExploredCell] = [],
        requiresFullFogRefresh: Bool = false
    ) {
        let snapshot = fogEngine.progress
        progress = snapshot

        let newUnlockedIDs = Set(snapshot.unlockedLandmarks.keys)
        if newUnlockedIDs != unlockedLandmarkIDs {
            unlockedLandmarkIDs = newUnlockedIDs
        }

        if requiresFullFogRefresh {
            fogIncrementalCells = []
            fogFullRefreshRevision &+= 1
        } else if !incrementalCells.isEmpty {
            fogIncrementalCells = incrementalCells
            fogIncrementalRevision &+= 1
        }

        refreshCachedStats(for: snapshot, forceAll: requiresFullFogRefresh)
    }

    private func refreshCachedStats(for snapshot: ExplorerProgress, forceAll: Bool) {
        let cellCount = snapshot.exploredCells.count
        let unlockedCount = snapshot.unlockedLandmarks.count
        let medalsCount = snapshot.earnedMedals.count
        let maxVisit = snapshot.maxVisitCount
        let visitCountsHash = snapshot.landmarkVisitCounts.hashValue
        let distanceBucket = Int(snapshot.totalDistanceMeters / 25.0)

        let landmarksOrVisitsChanged = forceAll
            || unlockedCount != lastStatsUnlockedCount
            || visitCountsHash != lastStatsVisitCountsHash

        let areaOrMedalsChanged = landmarksOrVisitsChanged
            || cellCount != lastStatsCellCount
            || medalsCount != lastStatsEarnedMedalsCount
            || maxVisit != lastStatsMaxVisitCount
            || distanceBucket != lastStatsDistanceBucket

        if landmarksOrVisitsChanged {
            cachedEraCoverage = RegionExplorationSummary.summarizeEraCoverage(progress: snapshot, landmarks: landmarks)
            cachedTimelineSummary = HistoricalTimelineSummary.build(from: snapshot, landmarks: landmarks)
        }

        if areaOrMedalsChanged {
            cachedRegionReport = RegionExplorationSummary.summarize(progress: snapshot, landmarks: landmarks)
            cachedTopRevisitedHotspots = fogEngine.topRevisitedHotspots(limit: 5)
            cachedTopUpcomingMedals = AchievementEvaluator.topUpcomingMedals(
                from: medals,
                progress: snapshot,
                landmarks: landmarks,
                limit: 2
            )
            let refCoord = locationService.currentCoordinate ?? snapshot.routeHistory.last?.coordinate
            if let refCoord {
                cachedNearestLockedLandmarks = fogEngine.nearestLockedLandmarks(from: refCoord, limit: 3)
            }
            latestWidgetSnapshot = WidgetSnapshotStore.makeSnapshot(
                from: snapshot,
                landmarks: landmarks,
                currentCoordinate: refCoord
            )
        }

        lastStatsCellCount = cellCount
        lastStatsUnlockedCount = unlockedCount
        lastStatsEarnedMedalsCount = medalsCount
        lastStatsMaxVisitCount = maxVisit
        lastStatsVisitCountsHash = visitCountsHash
        lastStatsDistanceBucket = distanceBucket
    }

    private func showMedalToast(_ medal: Medal) {
        medalToastDismissTask?.cancel()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            activeMedalToast = medal
        }
        medalToastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                self?.activeMedalToast = nil
            }
        }
    }

    private func showPlaceOriginToast(_ origin: PlaceNameOrigin) {
        placeOriginToastDismissTask?.cancel()
        MistTheme.Haptics.lightTap()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            activePlaceOriginToast = origin
        }
        placeOriginToastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                self?.activePlaceOriginToast = nil
            }
        }
    }

    private func persistJourneyRecord(_ record: JourneyRecord) {
        do {
            try journeyStore.saveJourneyRecord(record)
            refreshStoredJourneys()
            refreshRecapsInBackground()
        } catch {
            Self.logger.error("Failed to save SwiftData journey record: \(error.localizedDescription, privacy: .public)")
            persistenceErrorMessage = "封存旅程足跡至 SwiftData 失敗：\(error.localizedDescription)"
        }
    }

    private func refreshStoredJourneys() {
        do {
            storedJourneys = try journeyStore.fetchAllJourneys()
        } catch {
            Self.logger.error("Failed to fetch SwiftData journeys: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func refreshBinaryFileSize() {
        let path = binaryStore.fileURL.path
        if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
           let size = attrs[.size] as? Int {
            binaryFogFileSizeBytes = size
        } else {
            binaryFogFileSizeBytes = 0
        }
    }

    /// Immediately cancels any pending throttled save and persists the latest progress snapshot off-main,
    /// requesting an iOS background task so background transitions finish writing cleanly.
    /// Skipped while inside a virtual-walk sandbox so virtual trials never pollute formal progress.
    public func flushPersistenceNow() {
        guard !fogEngine.isInVirtualSandbox else { return }
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        persistSnapshotOffMain(progress, useBackgroundTask: true)
    }

    /// Immediately saves current progress and LZFSE binary fog store, reporting any disk error instead of swallowing it.
    public func retrySaveProgress() {
        flushPersistenceNow()
    }

    public func dismissPersistenceError() {
        persistenceErrorMessage = nil
    }

    /// Throttles persistence saves to at most once every 800ms without endlessly postponing under continuous updates.
    private func schedulePersistenceSave() {
        guard !fogEngine.isInVirtualSandbox else { return }
        guard pendingSaveTask == nil else { return }
        pendingSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard let self else { return }
            self.pendingSaveTask = nil
            guard !Task.isCancelled, !self.fogEngine.isInVirtualSandbox else { return }
            self.persistSnapshotOffMain(self.progress, useBackgroundTask: false)
        }
    }

    private static func preserveCorruptProgressFile(at sourceURL: URL) -> String? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: sourceURL.path) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let backupName = "explorer_progress.corrupt-\(formatter.string(from: Date())).json"
        let destinationURL = sourceURL.deletingLastPathComponent().appendingPathComponent(backupName)
        do {
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: sourceURL, to: destinationURL)
            Self.logger.notice("Preserved corrupt progress file at \(backupName, privacy: .public)")
            return backupName
        } catch {
            Self.logger.error("Failed to rename corrupt progress file: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func persistSnapshotOffMain(_ snapshotToSave: ExplorerProgress, useBackgroundTask: Bool) {
        let writer = persistenceWriter
        let widgetSnap = WidgetSnapshotStore.makeSnapshot(
            from: snapshotToSave,
            landmarks: landmarks,
            currentCoordinate: locationService.currentCoordinate ?? snapshotToSave.routeHistory.last?.coordinate
        )
        latestWidgetSnapshot = widgetSnap
        #if canImport(UIKit)
        final class BackgroundTaskHolder: @unchecked Sendable {
            private let lock = NSLock()
            var id: UIBackgroundTaskIdentifier = .invalid

            func take() -> UIBackgroundTaskIdentifier {
                lock.lock()
                defer { lock.unlock() }
                let current = id
                id = .invalid
                return current
            }

            func set(_ newID: UIBackgroundTaskIdentifier) {
                lock.lock()
                id = newID
                lock.unlock()
            }
        }

        let taskHolder = BackgroundTaskHolder()
        if useBackgroundTask {
            let startedID = UIApplication.shared.beginBackgroundTask(withName: "MistOfEras.FlushPersistence") {
                let expiredID = taskHolder.take()
                if expiredID != .invalid {
                    Task { @MainActor in
                        UIApplication.shared.endBackgroundTask(expiredID)
                    }
                }
            }
            taskHolder.set(startedID)
        }
        #endif

        Task.detached(priority: .utility) { [weak self] in
            do {
                let binarySize = try await writer.write(snapshot: snapshotToSave, widgetSnapshot: widgetSnap)
                await MainActor.run { [weak self] in
                    self?.binaryFogFileSizeBytes = binarySize
                    if self?.persistenceErrorMessage != nil {
                        self?.persistenceErrorMessage = nil
                    }
                    #if canImport(UIKit)
                    let pendingID = taskHolder.take()
                    if pendingID != .invalid {
                        UIApplication.shared.endBackgroundTask(pendingID)
                    }
                    #endif
                }
            } catch {
                Self.logger.error("Failed to persist explorer progress: \(error.localizedDescription, privacy: .public)")
                await MainActor.run { [weak self] in
                    self?.persistenceErrorMessage = "探索進度存檔失敗（可能因儲存空間不足或權限異常）：\(error.localizedDescription)"
                    #if canImport(UIKit)
                    let pendingID = taskHolder.take()
                    if pendingID != .invalid {
                        UIApplication.shared.endBackgroundTask(pendingID)
                    }
                    #endif
                }
            }
        }
    }
}
