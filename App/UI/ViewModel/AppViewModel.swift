import Combine
import Foundation
import MistCore
import os
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Primary application navigation tabs.
public enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case explore
    case atlas
    case achievements

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .explore: return "探索地圖"
        case .atlas: return "遺跡圖鑑"
        case .achievements: return "獎章獎狀"
        }
    }

    public var iconName: String {
        switch self {
        case .explore: return "map.fill"
        case .atlas: return "books.vertical.fill"
        case .achievements: return "medal.fill"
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

/// Serialized off-main persistence actor that writes compact stripped JSON metadata
/// plus LZFSE-compressed binary fog cells without blocking the UI thread.
private actor PersistenceWriter {
    private let persistence: ProgressPersistence
    private let binaryStore: FogBinaryStore

    init(persistence: ProgressPersistence, binaryStore: FogBinaryStore) {
        self.persistence = persistence
        self.binaryStore = binaryStore
    }

    func write(snapshot: ExplorerProgress) throws -> Int {
        try persistence.save(snapshot, stripExploredCells: true)
        try binaryStore.save(snapshot.exploredCells)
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

    private var lastStatsCellCount: Int = -1
    private var lastStatsUnlockedCount: Int = -1
    private var lastStatsEarnedMedalsCount: Int = -1
    private var lastStatsMaxVisitCount: Int = -1
    private var lastStatsVisitCountsHash: Int = -1
    private var lastStatsDistanceBucket: Int = -1

    // MARK: - UI, Theme, Fog Style, Era Filter & Eraser State

    private static let appearanceDefaultsKey = "mist_of_eras.appearance_mode"
    private static let themePresetDefaultsKey = "mist_of_eras.theme_preset"
    private static let fogEdgeStyleDefaultsKey = "mist_of_eras.fog_edge_style"
    private static let activeFormalJourneyStartDefaultsKey = "mist_of_eras.active_formal_journey_started_at"

    @Published public var selectedTab: AppTab = .explore
    @Published public var atlasInitialSection: HeritageAtlasView.AtlasSection = .catalog
    @Published public var appearanceMode: AppearanceMode
    @Published public var themePreset: AppThemePreset
    @Published public var fogEdgeStyle: FogEdgeStyle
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

    @Published public var selectedStoryLandmark: HistoricalLandmark?
    @Published public var selectedCertificate: Certificate?
    @Published public var isRoutePickerPresented: Bool = false
    @Published public var isDataManagementPresented: Bool = false
    @Published public var isThemeStudioPresented: Bool = false
    @Published public private(set) var lastImportReport: ImportReport?
    @Published public var persistenceErrorMessage: String?

    private nonisolated static let logger = Logger(subsystem: "com.mistoferas.app", category: "Persistence")
    private var cancellables: Set<AnyCancellable> = []
    private var pendingSaveTask: Task<Void, Never>?
    private var medalToastDismissTask: Task<Void, Never>?

    // MARK: - Initialization

    public init(
        persistence: ProgressPersistence = ProgressPersistence(),
        binaryStore: FogBinaryStore = FogBinaryStore(),
        journeyStore: JourneySwiftDataStore = JourneySwiftDataStore(),
        placeGeocodingService: PlaceGeocodingService = PlaceGeocodingService(),
        configuration: FogConfiguration = .default
    ) {
        self.persistence = persistence
        self.binaryStore = binaryStore
        self.journeyStore = journeyStore
        self.placeGeocodingService = placeGeocodingService
        self.persistenceWriter = PersistenceWriter(persistence: persistence, binaryStore: binaryStore)

        let savedAppearance = UserDefaults.standard.string(forKey: Self.appearanceDefaultsKey)
            .flatMap(AppearanceMode.init(rawValue:)) ?? .dark
        let savedPreset = UserDefaults.standard.string(forKey: Self.themePresetDefaultsKey)
            .flatMap(AppThemePreset.init(rawValue:)) ?? .archivalGold
        let savedFogEdge = UserDefaults.standard.string(forKey: Self.fogEdgeStyleDefaultsKey)
            .flatMap(FogEdgeStyle.init(rawValue:)) ?? .stippledDotMatrix
        self.appearanceMode = savedAppearance
        self.themePreset = savedPreset
        self.fogEdgeStyle = savedFogEdge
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
        self.geofenceManager = geofence

        let virtualPlayer = VirtualPlayerEngine(
            initialRoute: VirtualRouteCatalog.taipeiHeritageExpress,
            baseMetersPerSecond: 1.4,
            speedMultiplier: 5.0
        )
        let service = LocationTrackingService(
            initialMode: .virtual,
            virtualPlayer: virtualPlayer,
            fogEngine: engine,
            geofenceManager: geofence
        )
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
            lastEraseSummary = "單指點擊或拖曳塗抹地圖即可擦除 GPS 漂移迷霧（雙指移動地圖）"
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
            lastEraseSummary = "已擦除 \(result.erasedCellCount) 格迷霧、\(result.erasedRoutePointCount) 個漂移點"
            schedulePersistenceSave()
        }
    }

    public func undoLastErase() {
        guard fogEngine.undoLastErase() else { return }
        MistTheme.Haptics.mediumImpact()
        syncSnapshotFromEngine(requiresFullFogRefresh: true)
        lastEraseSummary = "已復原上一步擦除操作"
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
        if mode == .virtual {
            enterVirtualSandboxIfNeeded()
        } else {
            exitVirtualSandboxIfNeeded()
        }
        locationService.setTrackingMode(mode)
        if mode == .virtual {
            isFollowingUser = true
            cameraCommand = .focusPlayer(spanMeters: 750)
        }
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
        if locationService.trackingMode != .virtual {
            locationService.setTrackingMode(.virtual)
        }
        locationService.selectRoute(route)
        isFollowingUser = false
        cameraCommand = .fitRoute(route)
        isRoutePickerPresented = false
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
        cameraCommand = .focusPlayer(spanMeters: 600)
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
        if arguments.contains("-speed10x") {
            locationService.setSpeedMultiplier(10.0)
        }
        if arguments.contains("-visitDepthShowcase") {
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
                // Support demonstrating progressive revisit stages (e.g. -revisitNorthGate)
                if arguments.contains("-revisitNorthGate") {
                    fogEngine.markTrackBreak()
                    fogEngine.processLocation(northGate.coordinate, timestamp: Date().addingTimeInterval(120))
                    fogEngine.markTrackBreak()
                    fogEngine.processLocation(northGate.coordinate, timestamp: Date().addingTimeInterval(240))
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

        if arguments.contains("-enableGeofence") {
            setGeofencingEnabled(true)
        }
        if arguments.contains("-openDataSheet") {
            isDataManagementPresented = true
        }
        if arguments.contains("-openThemeStudio") {
            isThemeStudioPresented = true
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

        if !result.newlyUnlockedLandmarks.isEmpty {
            enqueueUnlockCelebrations(
                landmarks: result.newlyUnlockedLandmarks,
                certificates: result.newlyIssuedCertificates
            )
        }

        if let firstMedal = result.newlyEarnedMedals.first {
            showMedalToast(firstMedal)
        }

        if !fogEngine.isInVirtualSandbox {
            if !progress.pendingGeocodeTiles.isEmpty {
                placeGeocodingService.enqueuePendingTiles(progress.pendingGeocodeTiles)
            }
            if !result.updatedCells.isEmpty || !result.newlyUnlockedLandmarks.isEmpty || !result.newlyEarnedMedals.isEmpty {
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

    private func persistJourneyRecord(_ record: JourneyRecord) {
        do {
            try journeyStore.saveJourneyRecord(record)
            refreshStoredJourneys()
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
                let binarySize = try await writer.write(snapshot: snapshotToSave)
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
