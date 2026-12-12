import Combine
import Foundation
import MistCore
import os
import SwiftUI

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

/// Central `@MainActor` state coordinator connecting `MistCore` (50+ bundled JSON landmarks,
/// `FogOfWarEngine`, `FogBinaryStore` LZFSE binary persistence, `GPXCodec`, `CSVTrackImporter`,
/// `BackupManager`, `JourneyAnalyzer`), `JourneySwiftDataStore` (SwiftData), and `App/Map`
/// (`LocationTrackingService`, `HeritageGeofenceManager`, `ExplorationMapView`).
@MainActor
public final class AppViewModel: ObservableObject {

    // MARK: - Core Engines & Services

    public let fogEngine: FogOfWarEngine
    public let persistence: ProgressPersistence
    public let journeyStore: JourneySwiftDataStore
    public let geofenceManager: HeritageGeofenceManager
    public let locationService: LocationTrackingService

    // MARK: - Published Exploration Snapshot

    @Published public private(set) var progress: ExplorerProgress
    @Published public private(set) var exploredTiles: Set<FogTileKey>
    @Published public private(set) var routeCoordinates: [GeoCoordinate]
    @Published public private(set) var unlockedLandmarkIDs: Set<String>
    @Published public private(set) var storedJourneys: [StoredJourneySnapshot] = []
    @Published public private(set) var binaryFogFileSizeBytes: Int = 0

    // MARK: - UI, Theme, Fog Style, Era Filter & Eraser State

    private static let appearanceDefaultsKey = "mist_of_eras.appearance_mode"
    private static let themePresetDefaultsKey = "mist_of_eras.theme_preset"
    private static let fogEdgeStyleDefaultsKey = "mist_of_eras.fog_edge_style"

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

    private static let logger = Logger(subsystem: "com.mistoferas.app", category: "Persistence")
    private var cancellables: Set<AnyCancellable> = []
    private var pendingSaveTask: Task<Void, Never>?
    private var medalToastDismissTask: Task<Void, Never>?

    // MARK: - Initialization

    public init(
        persistence: ProgressPersistence = ProgressPersistence(),
        journeyStore: JourneySwiftDataStore = JourneySwiftDataStore(),
        configuration: FogConfiguration = .default
    ) {
        self.persistence = persistence
        self.journeyStore = journeyStore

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
        do {
            restored = try persistence.load() ?? ExplorerProgress(referenceAreaSquareMeters: configuration.referenceAreaSquareMeters)
        } catch {
            Self.logger.error("Failed to load explorer progress JSON: \(error.localizedDescription, privacy: .public)")
            let backupFileName = Self.preserveCorruptProgressFile(at: persistence.fileURL)
            restored = ExplorerProgress(referenceAreaSquareMeters: configuration.referenceAreaSquareMeters)
            if let backupFileName {
                loadErrorText = "讀取既有探索紀錄失敗（\(error.localizedDescription)），已將損毀原檔備份保留為 \(backupFileName)，並以新狀態啟動。"
            } else {
                loadErrorText = "讀取既有探索紀錄失敗（\(error.localizedDescription)），已暫時以新狀態啟動。"
            }
        }

        // Load LZFSE-compressed binary fog cells if available (reconciling highest visit counts)
        do {
            if let binaryCells = try FogBinaryStore.load(), !binaryCells.isEmpty {
                var mergedCells = restored.exploredCells
                for (key, cell) in binaryCells {
                    if let existing = mergedCells[key] {
                        mergedCells[key] = ExploredCell(
                            key: key,
                            firstExploredAt: min(existing.firstExploredAt, cell.firstExploredAt),
                            visitCount: max(existing.visitCount, cell.visitCount),
                            lastVisitedAt: max(existing.lastVisitedAt, cell.lastVisitedAt)
                        )
                    } else {
                        mergedCells[key] = cell
                    }
                }
                restored.exploredCells = mergedCells
                restored.exploredAreaSquareMeters = mergedCells.keys.reduce(0.0) { partial, key in
                    partial + WebMercatorProjection.cellAreaSquareMeters(for: key)
                }
            }
        } catch {
            Self.logger.error("Failed to load LZFSE binary fog store: \(error.localizedDescription, privacy: .public)")
            if loadErrorText == nil {
                loadErrorText = "讀取二進位迷霧檔案時發生錯誤（\(error.localizedDescription)），已回退使用 JSON 紀錄。"
            }
        }

        let engine = FogOfWarEngine(
            progress: restored,
            landmarks: bundledLandmarks,
            configuration: configuration
        )
        self.fogEngine = engine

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
        self.exploredTiles = initialProgress.exploredTileKeys
        self.routeCoordinates = initialProgress.routeHistory.map(\.coordinate)
        self.unlockedLandmarkIDs = Set(initialProgress.unlockedLandmarks.keys)
        self.persistenceErrorMessage = loadErrorText

        refreshStoredJourneys()
        refreshBinaryFileSize()
        bindServices()
    }

    // MARK: - Derived Read-Only Properties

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
        fogEngine.topRevisitedHotspots(limit: 5)
    }

    public var topUpcomingMedals: [MedalProgressItem] {
        AchievementEvaluator.topUpcomingMedals(
            from: medals,
            progress: progress,
            landmarks: landmarks,
            limit: 2
        )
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
        syncSnapshotFromEngine()
        if result.erasedCellCount > 0 || result.erasedRoutePointCount > 0 {
            MistTheme.Haptics.lightTap()
            lastEraseSummary = "已擦除 \(result.erasedCellCount) 格迷霧、\(result.erasedRoutePointCount) 個漂移點"
            schedulePersistenceSave()
        }
    }

    public func undoLastErase() {
        guard fogEngine.undoLastErase() else { return }
        MistTheme.Haptics.mediumImpact()
        syncSnapshotFromEngine()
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
            fogEngine.beginJourney()
            isFollowingUser = true
            locationService.startTracking()
        }
    }

    public func finalizeAndArchiveLiveJourneyIfNeeded(explicitTitle: String? = nil) {
        let source: JourneySource = (locationService.trackingMode == .gps) ? .liveGPS : .virtualWalk
        let defaultTitle = explicitTitle ?? (locationService.trackingMode == .virtual ? locationService.selectedRoute.name : nil)
        if let record = fogEngine.finalizeCurrentJourney(title: defaultTitle, source: source),
           record.routePoints.count >= 2 {
            persistJourneyRecord(record)
        }
    }

    public func setTrackingMode(_ mode: TrackingMode) {
        MistTheme.Haptics.lightTap()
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
        fogEngine.beginJourney()
        isFollowingUser = true
        locationService.startFreeRoam(from: locationService.currentCoordinate)
        cameraCommand = .focusPlayer(spanMeters: 650)
        isRoutePickerPresented = false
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
        try BackupManager.exportData(from: progress)
    }

    public func restoreBackupData(_ data: Data, mode: BackupRestoreMode) throws -> BackupRestoreResult {
        let result = try BackupManager.restore(from: data, into: fogEngine, mode: mode)
        syncSnapshotFromEngine()
        schedulePersistenceSave()
        MistTheme.Haptics.celebration()
        return result
    }

    private func handleImportReport(_ report: ImportReport) {
        lastImportReport = report
        if let journeyRecord = report.journeyRecord {
            persistJourneyRecord(journeyRecord)
        }
        syncSnapshotFromEngine()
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
        syncSnapshotFromEngine()
        do {
            try persistence.delete()
            if FileManager.default.fileExists(atPath: FogBinaryStore.defaultFileURL.path) {
                try FileManager.default.removeItem(at: FogBinaryStore.defaultFileURL)
            }
            try journeyStore.deleteAllJourneys()
            refreshStoredJourneys()
            refreshBinaryFileSize()
            persistenceErrorMessage = nil
        } catch {
            Self.logger.error("Failed to delete persisted progress: \(error.localizedDescription, privacy: .public)")
            persistenceErrorMessage = "清除本機存檔時發生錯誤：\(error.localizedDescription)"
        }
        cameraCommand = .focusPlayer(spanMeters: 1_400)
    }

    /// Runs a rapid simulated Taipei heritage walk that clears fog, unlocks North Gate &
    /// Futai Street Mansion, records elevation gain, and archives a SwiftData journey.
    public func runShowcaseDemo() {
        MistTheme.Haptics.celebration()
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
        isFollowingUser = false
        if let northGate = landmarks.first(where: { $0.id == "taipei-north-gate" }) {
            cameraCommand = .flyToLandmark(northGate, spanMeters: 900)
        }
    }

    /// Runs a deterministic 4-corridor showcase near Taipei North Gate demonstrating all four
    /// `VisitDepthLevel` tiers (1x first visit, 3x familiar, 6x well-trodden, 10x legendary regular)
    /// through the real `FogOfWarEngine` with proper track breaks and >120s revisit cooldowns.
    public func runVisitDepthShowcase() {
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
        syncSnapshotFromEngine()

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
                    syncSnapshotFromEngine()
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
            if exploredTiles.isEmpty {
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

        locationService.revealPublisher
            .sink { [weak self] result in
                self?.handleRevealResult(result)
            }
            .store(in: &cancellables)
    }

    private func handleRevealResult(_ result: FogRevealResult) {
        syncSnapshotFromEngine()

        if !result.newlyUnlockedLandmarks.isEmpty {
            enqueueUnlockCelebrations(
                landmarks: result.newlyUnlockedLandmarks,
                certificates: result.newlyIssuedCertificates
            )
        }

        if let firstMedal = result.newlyEarnedMedals.first {
            showMedalToast(firstMedal)
        }

        if !result.newlyClearedCells.isEmpty || !result.newlyUnlockedLandmarks.isEmpty || !result.newlyEarnedMedals.isEmpty {
            schedulePersistenceSave()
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

    private func syncSnapshotFromEngine() {
        let snapshot = fogEngine.progress
        progress = snapshot
        exploredTiles = snapshot.exploredTileKeys
        routeCoordinates = snapshot.routeHistory.map(\.coordinate)
        unlockedLandmarkIDs = Set(snapshot.unlockedLandmarks.keys)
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
            try journeyStore.saveJourney(
                id: record.id,
                title: record.title,
                startedAt: record.startedAt,
                endedAt: record.endedAt,
                sourceRawValue: record.source.rawValue,
                distanceMeters: record.distanceMeters,
                elevationGainMeters: record.elevationGainMeters,
                newlyClearedCellCount: record.newlyClearedCellCount,
                visitedLandmarkIDs: record.visitedLandmarkIDs,
                eraCounts: record.eraCounts,
                autoSummary: record.autoSummary,
                routePoints: record.routePoints
            )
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
        let path = FogBinaryStore.defaultFileURL.path
        if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
           let size = attrs[.size] as? Int {
            binaryFogFileSizeBytes = size
        } else {
            binaryFogFileSizeBytes = 0
        }
    }

    /// Immediately cancels any pending throttled save and persists the latest progress snapshot.
    public func flushPersistenceNow() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        persistSnapshot(progress)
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
        guard pendingSaveTask == nil else { return }
        pendingSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard let self else { return }
            self.pendingSaveTask = nil
            guard !Task.isCancelled else { return }
            self.persistSnapshot(self.progress)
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

    private func persistSnapshot(_ snapshotToSave: ExplorerProgress) {
        do {
            try persistence.save(snapshotToSave)
            try FogBinaryStore.save(snapshotToSave.exploredCells)
            refreshBinaryFileSize()
            if persistenceErrorMessage != nil {
                persistenceErrorMessage = nil
            }
        } catch {
            Self.logger.error("Failed to persist explorer progress: \(error.localizedDescription, privacy: .public)")
            persistenceErrorMessage = "探索進度存檔失敗（可能因儲存空間不足或權限異常）：\(error.localizedDescription)"
        }
    }
}
