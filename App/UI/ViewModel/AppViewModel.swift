import Combine
import Foundation
import MistCore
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

/// Central `@MainActor` state coordinator connecting `MistCore` (`FogOfWarEngine`, `ProgressPersistence`,
/// `GPXCodec`, `CSVTrackImporter`, `BackupManager`, `RegionExplorationSummary`)
/// with `App/Map` (`LocationTrackingService`, `ExplorationMapView`) and all SwiftUI screens.
@MainActor
public final class AppViewModel: ObservableObject {

    // MARK: - Core Engines

    public let fogEngine: FogOfWarEngine
    public let persistence: ProgressPersistence
    public let locationService: LocationTrackingService

    // MARK: - Published Exploration Snapshot

    @Published public private(set) var progress: ExplorerProgress
    @Published public private(set) var exploredTiles: Set<FogTileKey>
    @Published public private(set) var routeCoordinates: [GeoCoordinate]
    @Published public private(set) var unlockedLandmarkIDs: Set<String>

    // MARK: - UI, Theme & Map Navigation State

    private static let appearanceDefaultsKey = "mist_of_eras.appearance_mode"
    private static let themePresetDefaultsKey = "mist_of_eras.theme_preset"

    @Published public var selectedTab: AppTab = .explore
    @Published public var appearanceMode: AppearanceMode
    @Published public var themePreset: AppThemePreset
    @Published public var isFollowingUser: Bool = true
    @Published public var cameraCommand: MapCameraCommand?
    @Published public var mapStyle: MapAppearanceStyle = .darkMuted
    @Published public var showsVisitDepthHeat: Bool = true
    @Published public var isUpcomingMedalsExpanded: Bool = true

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

    private var cancellables: Set<AnyCancellable> = []
    private var pendingSaveTask: Task<Void, Never>?
    private var medalToastDismissTask: Task<Void, Never>?

    // MARK: - Initialization

    public init(
        persistence: ProgressPersistence = ProgressPersistence(),
        configuration: FogConfiguration = .default
    ) {
        self.persistence = persistence
        let savedAppearance = UserDefaults.standard.string(forKey: Self.appearanceDefaultsKey)
            .flatMap(AppearanceMode.init(rawValue:)) ?? .dark
        let savedPreset = UserDefaults.standard.string(forKey: Self.themePresetDefaultsKey)
            .flatMap(AppThemePreset.init(rawValue:)) ?? .archivalGold
        self.appearanceMode = savedAppearance
        self.themePreset = savedPreset
        self.mapStyle = (savedAppearance == .light) ? .lightMuted : .darkMuted

        let restored = (try? persistence.load()) ?? ExplorerProgress(referenceAreaSquareMeters: configuration.referenceAreaSquareMeters)
        let engine = FogOfWarEngine(progress: restored, configuration: configuration)
        self.fogEngine = engine

        let virtualPlayer = VirtualPlayerEngine(
            initialRoute: VirtualRouteCatalog.taipeiHeritageExpress,
            baseMetersPerSecond: 1.4,
            speedMultiplier: 5.0
        )
        let service = LocationTrackingService(
            initialMode: .virtual,
            virtualPlayer: virtualPlayer,
            fogEngine: engine
        )
        self.locationService = service

        let initialProgress = engine.progress
        self.progress = initialProgress
        self.exploredTiles = initialProgress.exploredTileKeys
        self.routeCoordinates = initialProgress.routeHistory.map(\.coordinate)
        self.unlockedLandmarkIDs = Set(initialProgress.unlockedLandmarks.keys)

        bindLocationService()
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

    // MARK: - Theme & Appearance Controls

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

    public func toggleQuickDarkLight() {
        MistTheme.Haptics.lightTap()
        setAppearanceMode(appearanceMode == .light ? .dark : .light)
    }

    // MARK: - Exploration Controls

    public func toggleExploration() {
        MistTheme.Haptics.mediumImpact()
        if locationService.isTrackingActive {
            locationService.pauseTracking()
        } else {
            isFollowingUser = true
            locationService.startTracking()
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

    public func cyclePowerProfile() {
        let all = TrackingPowerProfile.allCases
        if let idx = all.firstIndex(of: powerProfile) {
            setPowerProfile(all[(idx + 1) % all.count])
        }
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

    // MARK: - Landmarks, Wishlist, Stories & Certificates

    public func isWishlisted(_ landmarkID: String) -> Bool {
        progress.wishlistLandmarkIDs.contains(landmarkID)
    }

    public func toggleWishlist(landmarkID: String) {
        MistTheme.Haptics.lightTap()
        _ = fogEngine.toggleWishlist(landmarkID: landmarkID)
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

    // MARK: - GPX / CSV Import & Export / Local Backup

    public func importSampleTaipeiGPX() {
        do {
            let report = try GPXCodec.importGPX(GPXCodec.sampleTaipeiTourGPX, into: fogEngine)
            handleImportReport(report)
            if let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate") {
                isFollowingUser = false
                cameraCommand = .flyToLandmark(northGate, spanMeters: 1_900)
            }
        } catch {
            // Built-in sample is validated by unit tests; keep safe fallback.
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
        syncSnapshotFromEngine()
        try? persistence.delete()
        cameraCommand = .focusPlayer(spanMeters: 1_400)
    }

    /// Runs a rapid simulated Taipei heritage walk (~250m) that clears fog and unlocks
    /// North Gate & Futai Street Mansion + Bronze medals & certificates for instant preview / QA.
    public func runShowcaseDemo() {
        MistTheme.Haptics.celebration()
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
        isFollowingUser = false
        if let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate") {
            cameraCommand = .flyToLandmark(northGate, spanMeters: 900)
        }
    }

    /// Processes optional simulator launch arguments for automated verification and screenshots.
    public func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains("-resetProgress") {
            resetAllProgress()
        }
        if arguments.contains("-speed10x") {
            locationService.setSpeedMultiplier(10.0)
        }
        if arguments.contains("-importSampleGPX") {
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
               let northGate = LandmarkCatalog.landmark(id: "taipei-north-gate") {
                unlockQueue.removeAll()
                selectedStoryLandmark = northGate
            }
            if arguments.contains("-openCertificate"),
               let firstCert = progress.certificates.first {
                unlockQueue.removeAll()
                selectedCertificate = firstCert
            }
        } else if arguments.contains("-autoStartVirtual") {
            locationService.setTrackingMode(.virtual)
            locationService.startTracking()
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
        if let tabArgIndex = arguments.firstIndex(of: "-openTab"),
           tabArgIndex + 1 < arguments.count {
            let tabValue = arguments[tabArgIndex + 1].lowercased()
            if let tab = AppTab(rawValue: tabValue) {
                selectedTab = tab
            }
        }
    }

    // MARK: - Private Wiring

    private func bindLocationService() {
        locationService.objectWillChange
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

    private func schedulePersistenceSave() {
        pendingSaveTask?.cancel()
        let snapshotToSave = progress
        let store = persistence
        pendingSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            try? store.save(snapshotToSave)
        }
    }
}
