import MistCore
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// 設定、外觀主題、地理圍欄、省電精度、GPX / CSV 匯入匯出與本機備份管理 Sheet（克制博物館單層卡片＋Divider 分隔）
public struct DataManagementSheet: View {
    @ObservedObject var viewModel: AppViewModel
    let isEmbeddedInTab: Bool
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    @State private var isImportingTrackFile: Bool = false
    @State private var isImportingGoogleTimeline: Bool = false
    @State private var isImportingBackupFile: Bool = false
    @State private var selectedRestoreMode: BackupRestoreMode = .mergeSafely
    @State private var exportShareURL: URL?
    @State private var isShowingShareSheet: Bool = false
    @State private var feedbackError: String?
    @State private var lastBackupRestoreResult: BackupRestoreResult?
    @State private var showResetAlert: Bool = false

    public init(viewModel: AppViewModel, isEmbeddedInTab: Bool = false) {
        self.viewModel = viewModel
        self.isEmbeddedInTab = isEmbeddedInTab
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Space.xl) {
                        explorationRecordingSection
                        powerProfileSection
                        appearanceAndThemeEntryCard
                        languageSection
                        simulationModeSection
                        notificationSettingsSection
                        audioGuideSection
                        geofencingSection
                        cityGeocodingPrivacySection
                        trackImportSection
                        iCloudSyncSection
                        backupAndExportSection
                        datumConversionSection
                        widgetSnapshotPreviewSection
                        dataSourcesSection

                        if let feedbackError {
                            HStack(spacing: Space.s) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(palette.sealColor)
                                Text(feedbackError)
                                    .font(MistType.body)
                                    .foregroundStyle(palette.primaryText)
                                Spacer()
                            }
                            .padding(Space.l)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .fill(palette.sealColor.opacity(0.14))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .strokeBorder(palette.sealColor.opacity(0.40), lineWidth: 0.5)
                            )
                        }
                    }
                    .padding(.horizontal, Space.l)
                    .padding(.top, Space.m)
                    .padding(.bottom, isEmbeddedInTab ? 108 : Space.xl)
                }
            }
            .navigationTitle(L10n.tr(isEmbeddedInTab ? "設定" : "設定與資料管理", lang: lang))
            .navigationBarTitleDisplayMode(isEmbeddedInTab ? .large : .inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                if !isEmbeddedInTab {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.tr("完成", lang: lang)) { dismiss() }
                            .foregroundStyle(palette.accent)
                            .fontWeight(.semibold)
                            .accessibilityIdentifier("data_mgmt_done_button")
                    }
                }
            }
            .fileImporter(
                isPresented: $isImportingTrackFile,
                allowedContentTypes: [.xml, .commaSeparatedText, .plainText, .data],
                allowsMultipleSelection: false
            ) { result in
                handleTrackFileImport(result)
            }
            .fileImporter(
                isPresented: $isImportingGoogleTimeline,
                allowedContentTypes: [.json, .xml, .plainText, .data],
                allowsMultipleSelection: false
            ) { result in
                handleGoogleTimelineImport(result)
            }
            .fileImporter(
                isPresented: $isImportingBackupFile,
                allowedContentTypes: [.json, .data],
                allowsMultipleSelection: false
            ) { result in
                handleBackupFileRestore(result)
            }
            .sheet(isPresented: $isShowingShareSheet) {
                if let exportShareURL {
                    ExportShareSheet(items: [exportShareURL])
                }
            }
            .alert(L10n.tr("重設探索進度？", lang: lang), isPresented: $showResetAlert) {
                Button(L10n.tr("取消", lang: lang), role: .cancel) {}
                Button(L10n.tr("全部清除", lang: lang), role: .destructive) {
                    viewModel.resetAllProgress()
                }
            } message: {
                Text(L10n.tr("將會清除所有已消除的迷霧格點、探索軌跡、解鎖遺跡、獎章、獎狀與旅程紀錄，且無法復原。", lang: lang))
            }
        }
    }

    // MARK: - Exploration Recording Master Switch (Auto-Start Real GPS by Default)

    private var explorationRecordingSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("探索記錄控制", lang: lang), icon: "location.circle.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.isAutoExplorationEnabled },
                    set: { viewModel.setAutoExplorationEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("自動探索記錄", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.tr("開啟 App 時自動透過真實 GPS 撥開迷霧並記錄足跡；停留 30 分鐘或跨日時自動分段歸檔旅程，想暫停時於此關閉即可。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_auto_exploration_toggle")

                Divider().overlay(palette.subtleBorder)

                HStack(spacing: Space.s) {
                    Circle()
                        .fill(recordingStatusColor)
                        .frame(width: 7, height: 7)
                    Text(recordingStatusText)
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    Spacer()
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    private var recordingStatusColor: Color {
        if viewModel.isSimulationModeEnabled { return palette.accent }
        return viewModel.isAutoExplorationEnabled ? palette.secondaryAccent : palette.mutedText
    }

    private var recordingStatusText: String {
        if viewModel.isSimulationModeEnabled {
            return L10n.tr("目前正使用模擬沙盒模式（關閉模擬後自動依此設定運作）", lang: lang)
        }
        if viewModel.isAutoExplorationEnabled {
            return L10n.tr("探索記錄運作中 · 移動時自動撥開迷霧與解鎖古蹟", lang: lang)
        }
        return L10n.tr("已暫停 GPS 探索記錄 · 隨時可在此重新開啟", lang: lang)
    }

    // MARK: - Appearance & Theme Studio Entry

    private var appearanceAndThemeEntryCard: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("外觀與主題配色", lang: lang), icon: "paintpalette.fill")

            VStack(spacing: Space.m) {
                HStack(spacing: Space.xs) {
                    ForEach(AppearanceMode.allCases) { mode in
                        let selected = viewModel.appearanceMode == mode
                        Button {
                            MistTheme.Haptics.lightTap()
                            withAnimation(.snappy) { viewModel.setAppearanceMode(mode) }
                        } label: {
                            HStack(spacing: Space.xs) {
                                Image(systemName: mode.symbolName)
                                    .font(.caption.weight(.semibold))
                                Text(mode.displayName(for: lang))
                                    .font(MistType.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .fill(selected ? palette.accent : palette.elevatedSurface)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings_appearance_\(mode.rawValue)")
                    }
                }

                Divider().overlay(palette.subtleBorder)

                Button {
                    MistTheme.Haptics.lightTap()
                    if isEmbeddedInTab {
                        viewModel.isThemeStudioPresented = true
                    } else {
                        dismiss()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            viewModel.isThemeStudioPresented = true
                        }
                    }
                } label: {
                    HStack(spacing: Space.m) {
                        HStack(spacing: Space.xs) {
                            ForEach(Array(palette.swatchColors.enumerated()), id: \.offset) { _, swatch in
                                Circle()
                                    .fill(swatch)
                                    .frame(width: 14, height: 14)
                                    .overlay(Circle().strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.fmt("目前主題：%@", lang: lang, viewModel.themePreset.displayName(for: lang)))
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                            Text(L10n.tr("點此開啟 6 套博物館成套主題工坊", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings_open_theme_studio_button")
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Language Selection

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("語言設定", lang: lang), icon: "globe")

            VStack(alignment: .leading, spacing: Space.m) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.xs) {
                    ForEach(AppLanguage.allCases) { option in
                        let selected = viewModel.appLanguage == option
                        Button {
                            withAnimation(.snappy) {
                                viewModel.setAppLanguage(option)
                            }
                        } label: {
                            HStack(spacing: Space.xs) {
                                Text(option.displayName(in: lang))
                                    .font(MistType.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption2.weight(.semibold))
                                }
                            }
                            .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .fill(selected ? palette.accent : palette.elevatedSurface)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings_language_\(option.rawValue)")
                    }
                }

                Divider().overlay(palette.subtleBorder)

                HStack(spacing: Space.s) {
                    Circle()
                        .fill(palette.secondaryAccent)
                        .frame(width: 7, height: 7)
                    Text(L10n.fmt("目前顯示語言：%@（即時切換，免重開）", lang: lang, lang.displayName(in: lang)))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    Spacer()
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Settings-Gated Simulation Mode (Virtual Joystick & Speed Sandbox)

    private var simulationModeSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("模擬探索模式", lang: lang), icon: "gamecontroller.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.isSimulationModeEnabled },
                    set: { viewModel.setSimulationModeEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("模擬探索模式（虛擬搖桿）", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.tr("開啟後可於探索地圖使用方向搖桿與速度面板自由漫遊；全程採沙盒隔離，不會污染真實 GPS 足跡與旅程紀錄。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_simulation_mode_toggle")

                Divider().overlay(palette.subtleBorder)

                HStack(spacing: Space.s) {
                    Circle()
                        .fill(viewModel.isSimulationModeEnabled ? palette.accent : palette.mutedText)
                        .frame(width: 7, height: 7)
                    if viewModel.isSimulationModeEnabled {
                        Text(L10n.fmt("模擬沙盒已開啟 · 目前速度 %d km/h（返回地圖即可搖桿移動）", lang: lang, Int(viewModel.locationService.virtualTargetSpeedKmh.rounded())))
                            .font(MistType.caption)
                            .foregroundStyle(palette.primaryText)
                    } else {
                        Text(L10n.tr("預設關閉 · 使用真實 GPS 記錄正式探索足跡", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                    }
                    Spacer()
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Notification Preferences (Landmark Alerts & Recap Exhibitions)

    private var notificationSettingsSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("通知設定", lang: lang), icon: "bell.badge.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.isLandmarkNotificationEnabled },
                    set: { viewModel.setLandmarkNotificationEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("路過古蹟提醒", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.tr("於背景靠近或解鎖歷史遺跡時發送本機推播提醒。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_landmark_notification_toggle")

                Divider().overlay(palette.subtleBorder)

                Toggle(isOn: Binding(
                    get: { viewModel.isRecapNotificationEnabled },
                    set: { viewModel.setRecapNotificationEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("季度與年度回顧開幕通知", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.tr("於每季初與年初上午 09:00 提醒開啟全新 11 展廳回顧特展。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_recap_notification_toggle")

                Divider().overlay(palette.subtleBorder)

                HStack(spacing: Space.s) {
                    Circle()
                        .fill(notificationPermissionDotColor)
                        .frame(width: 7, height: 7)
                    Text(notificationPermissionStatusText)
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    Spacer()
                    if viewModel.notificationAuthorizationStatus == .denied {
                        Button(L10n.tr("前往系統設定開啟", lang: lang)) {
                            MistTheme.Haptics.lightTap()
                            viewModel.openSystemSettings()
                        }
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityIdentifier("settings_notifications_open_system_button")
                    }
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
            .onAppear {
                viewModel.refreshNotificationAuthorizationStatus()
            }
        }
    }

    private var notificationPermissionDotColor: Color {
        switch viewModel.notificationAuthorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return palette.secondaryAccent
        case .denied:
            return palette.sealColor
        default:
            return palette.mutedText
        }
    }

    private var notificationPermissionStatusText: String {
        switch viewModel.notificationAuthorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return L10n.tr("系統通知權限已允許", lang: lang)
        case .denied:
            return L10n.tr("系統通知權限已關閉，無法接收提醒", lang: lang)
        default:
            return L10n.tr("首次排程提醒時將向系統請求通知權限", lang: lang)
        }
    }

    // MARK: - Low-Power Heritage Geofencing (20-Region iOS Monitoring)

    private var geofencingSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("省電古蹟靠近通知（地理圍欄）", lang: lang), icon: "dot.radiowaves.left.and.right")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.geofenceManager.isGeofencingEnabled },
                    set: { viewModel.setGeofencingEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("系統低耗電古蹟靠近監測", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.fmt("透過 iOS 地理圍欄與大幅位置變更自動輪替監測最近 %d 座古蹟，幾乎不耗電。", lang: lang, HeritageGeofenceManager.maxMonitoredRegions))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_geofence_toggle")

                Divider().overlay(palette.subtleBorder)

                if viewModel.geofenceManager.isGeofencingEnabled && viewModel.geofenceManager.hasAlwaysAuthorization {
                    HStack(spacing: Space.s) {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 7, height: 7)
                        Text(L10n.fmt("監測中 %1$d / %2$d 座古蹟", lang: lang, viewModel.geofenceManager.monitoredRegionCount, HeritageGeofenceManager.maxMonitoredRegions))
                            .font(MistType.metricCompact)
                            .foregroundStyle(palette.primaryText)
                        Spacer()
                        if let statusMsg = viewModel.geofenceManager.lastStatusMessage {
                            Text(statusMsg)
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                                .lineLimit(1)
                        }
                    }
                } else if viewModel.geofenceManager.isGeofencingEnabled {
                    HStack(spacing: Space.s) {
                        Circle()
                            .fill(palette.accent)
                            .frame(width: 7, height: 7)
                        Text(L10n.tr("需「永遠允許」定位權限才能背景監測", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Button(L10n.tr("前往設定", lang: lang)) {
                            MistTheme.Haptics.lightTap()
                            viewModel.openSystemSettings()
                        }
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityIdentifier("settings_geofence_open_settings_button")
                    }
                } else {
                    HStack(spacing: Space.s) {
                        Circle()
                            .fill(palette.mutedText)
                            .frame(width: 7, height: 7)
                        Text(L10n.tr("尚未啟用背景古蹟圍欄", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Spacer()
                    }
                }

                if viewModel.locationService.isReducedAccuracy {
                    Divider().overlay(palette.subtleBorder)
                    HStack(spacing: Space.s) {
                        Image(systemName: "location.slash")
                            .font(MistType.caption)
                            .foregroundStyle(palette.accent)
                        Text(L10n.tr("精確位置目前關閉，建議於系統設定開啟以準確消霧", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Button(L10n.tr("前往設定", lang: lang)) {
                            MistTheme.Haptics.lightTap()
                            viewModel.openSystemSettings()
                        }
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityIdentifier("settings_accuracy_open_settings_button")
                    }
                }

                if viewModel.locationService.isSystemLocationPaused {
                    Divider().overlay(palette.subtleBorder)
                    HStack(spacing: Space.s) {
                        Image(systemName: "pause.circle")
                            .font(MistType.caption)
                            .foregroundStyle(palette.accent)
                        Text(L10n.tr("系統目前因省電暫停定位更新，移動後將自動恢復", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                    }
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - City Reverse-Geocoding Privacy Toggle (Offline Countries Always Recorded)

    private var cityGeocodingPrivacySection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("足跡國家與城市辨識（隱私設定）", lang: lang), icon: "globe.asia.australia.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.placeGeocodingService.isCityGeocodingEnabled },
                    set: { viewModel.placeGeocodingService.isCityGeocodingEnabled = $0 }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("城市反查定位（傳送座標至 Apple 辨識城市）", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.tr("走入新區域（約 5 公里粗網格）時每分鐘最多查詢 1 次以辨識縣市。關閉後完全不外送座標，且仍會離線記錄造訪國家。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_city_geocoding_toggle")

                Divider().overlay(palette.subtleBorder)

                HStack(spacing: Space.s) {
                    Circle()
                        .fill(viewModel.progress.visitedCountryCount > 0 ? palette.secondaryAccent : palette.mutedText)
                        .frame(width: 7, height: 7)
                    Text(L10n.fmt("已記錄 %1$d 國 · %2$d 城", lang: lang, viewModel.progress.visitedCountryCount, viewModel.progress.visitedCityCount))
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.primaryText)
                    Spacer()
                    if viewModel.placeGeocodingService.pendingCount > 0 {
                        Text(L10n.fmt("待反查 %d 格", lang: lang, viewModel.placeGeocodingService.pendingCount))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                    } else if let lastCity = viewModel.placeGeocodingService.lastResolvedCityName {
                        Text(L10n.fmt("最近：%@", lang: lang, lastCity))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                    }
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Audio Guide Narration on Arrival

    private var audioGuideSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("古蹟語音導覽", lang: lang), icon: "headphones")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.speechService.autoSpeakOnUnlock },
                    set: { viewModel.speechService.autoSpeakOnUnlock = $0 }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("抵達古蹟自動語音導覽", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.tr("解鎖新古蹟時自動以目前語言朗讀景點名稱、年代與簡介，並溫柔壓低背景音樂不中斷播放。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_auto_speak_toggle")
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Data Sources

    private var dataSourcesSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("資料來源與授權", lang: lang), icon: "doc.text")

            VStack(alignment: .leading, spacing: Space.s) {
                ForEach([
                    L10n.tr("臺灣文化資產：文化部國家文化資產網開放資料（政府資料開放授權條款第 1 版）", lang: lang),
                    L10n.tr("世界遺產：UNESCO 世界遺產中心、Wikidata（CC0）", lang: lang),
                    L10n.tr("國界：Natural Earth（公有領域）", lang: lang),
                    L10n.tr("城市名稱：Apple 地圖反查", lang: lang),
                    L10n.tr("地圖：Apple Maps", lang: lang),
                ], id: \.self) { line in
                    Text(line)
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - iCloud Sync

    private var iCloudSyncSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("iCloud 跨裝置同步", lang: lang), icon: "icloud.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.cloudSyncManager.isCloudSyncEnabled },
                    set: { viewModel.cloudSyncManager.isCloudSyncEnabled = $0 }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.tr("啟用 iCloud 雲端備份與同步", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.tr("透過您的專屬 iCloud Drive 容器安全同步探索迷霧、足跡旅程與外觀偏好，換機資料仍在。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.accent)
                .accessibilityIdentifier("settings_icloud_sync_toggle")

                Divider().overlay(palette.subtleBorder)

                HStack(spacing: Space.s) {
                    Circle()
                        .fill(viewModel.cloudSyncManager.isCloudContainerAvailable ? palette.secondaryAccent : palette.mutedText)
                        .frame(width: 7, height: 7)
                    Text(viewModel.cloudSyncManager.statusMessage)
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }

                if let lastSync = viewModel.cloudSyncManager.lastSyncedAt {
                    Text(L10n.fmt("最後同步：%@", lang: lang, lastSync.formatted(date: .abbreviated, time: .shortened)))
                        .font(MistType.mono)
                        .foregroundStyle(palette.mutedText)
                }

                Button {
                    MistTheme.Haptics.lightTap()
                    Task {
                        await viewModel.syncWithICloudNow()
                    }
                } label: {
                    HStack(spacing: Space.s) {
                        if viewModel.cloudSyncManager.isSyncing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath.icloud")
                        }
                        Text(viewModel.cloudSyncManager.isSyncing ? L10n.tr("同步中…", lang: lang) : L10n.tr("立即與 iCloud 同步", lang: lang))
                            .font(MistType.body.weight(.semibold))
                    }
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.m)
                    .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.elevatedSurface))
                    .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .disabled(viewModel.cloudSyncManager.isSyncing)
                .accessibilityIdentifier("settings_icloud_sync_now_button")
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Power & Precision Profile (Single Flat Card + Dividers)

    private var powerProfileSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("定位省電與記錄精度", lang: lang), icon: "battery.100.bolt")

            VStack(spacing: 0) {
                ForEach(Array(TrackingPowerProfile.allCases.enumerated()), id: \.element.id) { idx, profile in
                    let isSelected = viewModel.powerProfile == profile
                    Button {
                        MistTheme.Haptics.lightTap()
                        viewModel.setPowerProfile(profile)
                    } label: {
                        HStack(alignment: .top, spacing: Space.m) {
                            Image(systemName: profile.symbolName)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(isSelected ? palette.accentForeground : palette.accent)
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle().fill(isSelected ? palette.accent : palette.elevatedSurface)
                                )

                            VStack(alignment: .leading, spacing: Space.xs) {
                                HStack {
                                    Text(profile.displayName(for: lang))
                                        .font(MistType.headline)
                                        .foregroundStyle(palette.primaryText)
                                    Spacer()
                                    if isSelected {
                                        HStack(spacing: Space.xs) {
                                            Circle()
                                                .fill(palette.secondaryAccent)
                                                .frame(width: 6, height: 6)
                                            Text(L10n.tr("使用中", lang: lang))
                                                .font(MistType.caption.weight(.semibold))
                                                .foregroundStyle(palette.accent)
                                        }
                                    }
                                }

                                Text(profile.subtitle(for: lang))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.secondaryText)
                                    .multilineTextAlignment(.leading)

                                Text(profile.batteryHint(for: lang))
                                    .font(MistType.metricCompact)
                                    .foregroundStyle(palette.accent)
                            }
                        }
                        .padding(.vertical, Space.m)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("power_profile_\(profile.rawValue)")

                    if idx < TrackingPowerProfile.allCases.count - 1 {
                        Divider().overlay(palette.subtleBorder)
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Datum Conversion (GCJ-02)

    private var datumConversionSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("跨區座標基準（WGS-84 / GCJ-02）", lang: lang), icon: "globe.badge.chevron.backward")

            VStack(alignment: .leading, spacing: Space.m) {
                Text(L10n.tr("系統核心皆以標準 WGS-84 儲存探索格網。若在中國大陸區域匯入或比對火星座標（GCJ-02），可切換自動修正（自動排除臺港澳地區）。", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                    .lineSpacing(3.5)

                HStack(spacing: Space.xs) {
                    ForEach(CoordinateConverter.DatumConversionMode.allCases) { mode in
                        let selected = viewModel.datumConversionMode == mode
                        Button {
                            MistTheme.Haptics.lightTap()
                            viewModel.setDatumConversionMode(mode)
                        } label: {
                            Text(shortDatumTitle(mode))
                                .font(MistType.caption.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                        .fill(selected ? palette.accent : palette.elevatedSurface)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("datum_\(mode.rawValue)")
                    }
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - GPX / CSV Import

    private var trackImportSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("時間軸、GPX 與軌跡匯入", lang: lang), icon: "square.and.arrow.down.on.square.fill")

            VStack(spacing: Space.m) {
                // Featured: Google Maps Timeline JSON / KML Importer
                VStack(alignment: .leading, spacing: Space.s) {
                    Button {
                        feedbackError = nil
                        isImportingGoogleTimeline = true
                    } label: {
                        HStack(spacing: Space.m) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.headline)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("匯入 Google Maps 時間軸（JSON / KML）", lang: lang))
                                    .font(MistType.headline)
                                Text(L10n.tr("自動支援 2024+ 本機 JSON、Takeout 與 KML，飛行段自動分離為大圓航弧", lang: lang))
                                    .font(MistType.caption)
                                    .opacity(0.90)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .padding(Space.m)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(palette.accent)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("import_google_timeline_button")

                    Text(L10n.tr("匯出路徑：Google Maps › 你的時間軸 › 位置與隱私設定 › 匯出時間軸資料", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        feedbackError = nil
                        _ = viewModel.importSampleGoogleTimeline()
                    } label: {
                        HStack(spacing: Space.s) {
                            Image(systemName: "airplane.departure")
                                .foregroundStyle(palette.accent)
                            Text(L10n.tr("匯入範例 Google 時間軸（臺北步行＋飛往東京）", lang: lang))
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Spacer()
                            Image(systemName: "sparkles")
                                .font(.caption2)
                                .foregroundStyle(palette.accent)
                        }
                        .padding(.horizontal, Space.m)
                        .padding(.vertical, Space.s + 2)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("import_sample_google_timeline_button")

                    if let timelineReport = viewModel.lastGoogleTimelineReport {
                        googleTimelineReportCard(timelineReport)
                    }
                }

                Divider().overlay(palette.subtleBorder)

                Button {
                    feedbackError = nil
                    viewModel.importSampleTaipeiGPX()
                } label: {
                    HStack(spacing: Space.m) {
                        Image(systemName: "sparkles")
                            .font(.headline)
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.tr("一鍵匯入範例 GPX 歷史路線", lang: lang))
                                .font(MistType.body.weight(.semibold))
                                .foregroundStyle(palette.primaryText)
                            Text(L10n.tr("臺北北門→大稻埕＋總統府→小南門（2 分段自動消霧並解鎖遺跡）", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.mutedText)
                    }
                    .padding(Space.m)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(palette.elevatedSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("import_sample_gpx_button")

                Button {
                    feedbackError = nil
                    isImportingTrackFile = true
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "folder.badge.plus")
                        Text(L10n.tr("從檔案匯入 GPX 或 CSV 軌跡", lang: lang))
                            .font(MistType.body.weight(.semibold))
                    }
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.m)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(palette.elevatedSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("import_track_file_button")

                Button {
                    MistTheme.Haptics.lightTap()
                    if isEmbeddedInTab {
                        viewModel.isFlightLogPresented = true
                    } else {
                        dismiss()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            viewModel.isFlightLogPresented = true
                        }
                    }
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "airplane")
                            .foregroundStyle(palette.accent)
                        Text(L10n.fmt("飛行大圓航線記錄與 CSV 匯入（%d 趟）", lang: lang, viewModel.progress.flights.count))
                            .font(MistType.body.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.m)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(palette.elevatedSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings_open_flight_log_button")

                Button {
                    feedbackError = nil
                    MistTheme.Haptics.lightTap()
                    Task {
                        await viewModel.importHealthKitWorkouts(days: 90)
                    }
                } label: {
                    HStack(spacing: Space.s) {
                        if viewModel.healthKitImporter.isImporting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "heart.text.square.fill")
                                .foregroundStyle(palette.accent)
                        }
                        Text(viewModel.healthKitImporter.isImporting ? L10n.tr("正在讀取健康 App 路線…", lang: lang) : L10n.tr("從 Apple 健康 App 匯入路線（近 90 天）", lang: lang))
                            .font(MistType.body.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.m)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(palette.elevatedSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .disabled(viewModel.healthKitImporter.isImporting)
                .accessibilityIdentifier("import_healthkit_workouts_button")

                if let hkSummary = viewModel.healthKitImporter.lastSummary {
                    Text(hkSummary.statusMessage)
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let report = viewModel.lastImportReport {
                    Divider().overlay(palette.subtleBorder)
                    importReportSummary(report)
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    private func importReportSummary(_ report: ImportReport) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                Circle()
                    .fill(palette.secondaryAccent)
                    .frame(width: 7, height: 7)
                Text(L10n.tr("最近一次軌跡匯入報告", lang: lang))
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.s) {
                reportMetric(label: L10n.tr("匯入座標點", lang: lang), value: L10n.fmt("%d 點", lang: lang, report.importedPointCount))
                reportMetric(label: L10n.tr("軌跡分段數", lang: lang), value: L10n.fmt("%d 段", lang: lang, report.segmentCount))
                reportMetric(label: L10n.tr("新消除迷霧", lang: lang), value: L10n.fmt("%d 格", lang: lang, report.newlyClearedCellCount))
                reportMetric(label: L10n.tr("新解鎖遺跡", lang: lang), value: L10n.fmt("%d 座", lang: lang, report.newlyUnlockedLandmarks.count))
            }

            if !report.newlyUnlockedLandmarks.isEmpty {
                let names = report.newlyUnlockedLandmarks.map { $0.localizedName(for: lang) }.joined(separator: "、")
                Text(L10n.fmt("本次解鎖：%@", lang: lang, names))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !report.warnings.isEmpty {
                Text(L10n.fmt("提示：%@", lang: lang, report.warnings.prefix(2).joined(separator: "；")))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }
        }
        .accessibilityIdentifier("import_report_card")
    }

    private func googleTimelineReportCard(_ report: GoogleTimelineImportReport) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                Circle()
                    .fill(palette.secondaryAccent)
                    .frame(width: 7, height: 7)
                Text(L10n.fmt("已匯入 Google 時間軸：清開 %1$d 格迷霧、補解鎖 %2$d 座古蹟、分離 %3$d 條跨海飛行航線！", lang: lang, report.newlyClearedCellCount, report.newlyUnlockedLandmarks.count, report.importedFlights.count))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(L10n.fmt("辨識格式：%@", lang: lang, L10n.tr(report.detectedFormat.displayName, lang: lang)))
                .font(MistType.caption)
                .foregroundStyle(palette.mutedText)

            HStack(spacing: Space.s) {
                reportMetric(label: L10n.tr("地面軌跡點", lang: lang), value: "\(report.importedGroundPoints)")
                reportMetric(label: L10n.tr("自動分離航線", lang: lang), value: L10n.fmt("%d 趟", lang: lang, report.importedFlights.count))
                reportMetric(label: L10n.tr("新清迷霧", lang: lang), value: L10n.fmt("%d 格", lang: lang, report.newlyClearedCellCount))
                reportMetric(label: L10n.tr("補解鎖古蹟", lang: lang), value: L10n.fmt("%d 座", lang: lang, report.newlyUnlockedLandmarks.count))
            }

            if !report.importedFlights.isEmpty {
                let labels = report.importedFlights.map(\.routeLabel).joined(separator: " · ")
                Text(L10n.fmt("大圓飛行航弧：%@", lang: lang, labels))
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
            }

            if !report.newlyUnlockedLandmarks.isEmpty {
                let names = report.newlyUnlockedLandmarks.map { $0.localizedName(for: lang) }.joined(separator: "、")
                Text(L10n.fmt("本次解鎖：%@", lang: lang, names))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !report.warnings.isEmpty {
                Text(L10n.fmt("提示：%@", lang: lang, report.warnings.prefix(2).joined(separator: "；")))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }
        }
        .padding(Space.m)
        .background(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .fill(palette.elevatedSurface.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
        .accessibilityIdentifier("google_timeline_import_report_card")
    }

    private func reportMetric(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(MistType.caption)
                .foregroundStyle(palette.mutedText)
            Text(value)
                .font(MistType.metricCompact)
                .foregroundStyle(palette.primaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Space.xs)
    }

    // MARK: - Export & Local Backup

    private var backupAndExportSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("匯出軌跡與本機安全備份", lang: lang), icon: "externaldrive.fill.badge.checkmark")

            VStack(spacing: Space.m) {
                // Storage Engine Diagnostics
                HStack(spacing: Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("LZFSE 壓縮迷霧檔", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(viewModel.binaryFogFileSizeBytes > 0
                             ? L10n.fmt("%1$d bytes（%2$d 格）", lang: lang, viewModel.binaryFogFileSizeBytes, viewModel.progress.exploredCellCount)
                             : L10n.tr("尚無格點封存", lang: lang))
                            .font(MistType.mono)
                            .foregroundStyle(palette.primaryText)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(L10n.tr("SwiftData 旅程封存", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(L10n.fmt("%d 趟完整足跡", lang: lang, viewModel.storedJourneys.count))
                            .font(MistType.metricCompact)
                            .foregroundStyle(palette.accent)
                    }
                }

                Divider().overlay(palette.subtleBorder)

                HStack(spacing: Space.m) {
                    Button {
                        exportGPXFile()
                    } label: {
                        VStack(spacing: Space.xs) {
                            Image(systemName: "doc.text.fill")
                                .font(.title3)
                                .foregroundStyle(palette.accent)
                            Text(L10n.tr("匯出 GPX 軌跡", lang: lang))
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.primaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.m)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("export_gpx_button")

                    Button {
                        exportJSONBackupFile()
                    } label: {
                        VStack(spacing: Space.xs) {
                            Image(systemName: "arrow.up.doc.fill")
                                .font(.title3)
                                .foregroundStyle(palette.accent)
                            Text(L10n.tr("匯出 JSON 備份", lang: lang))
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.primaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.m)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("export_backup_json_button")
                }

                Divider().overlay(palette.subtleBorder)

                VStack(alignment: .leading, spacing: Space.s) {
                    Text(L10n.tr("從本機 JSON 備份還原策略", lang: lang))
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryText)

                    HStack(spacing: Space.s) {
                        ForEach(BackupRestoreMode.allCases, id: \.rawValue) { mode in
                            let selected = selectedRestoreMode == mode
                            Button {
                                selectedRestoreMode = mode
                            } label: {
                                Text(L10n.tr(mode.displayName, lang: lang))
                                    .font(MistType.caption.weight(.semibold))
                                    .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                            .fill(selected ? palette.accent : palette.elevatedSurface)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        feedbackError = nil
                        isImportingBackupFile = true
                    } label: {
                        HStack(spacing: Space.s) {
                            Image(systemName: "arrow.down.doc.fill")
                            Text(L10n.fmt("選擇備份檔執行「%@」", lang: lang, L10n.tr(selectedRestoreMode.displayName, lang: lang)))
                                .font(MistType.body.weight(.semibold))
                        }
                        .foregroundStyle(palette.primaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.m)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("restore_backup_button")
                }

                if let restore = lastBackupRestoreResult {
                    Divider().overlay(palette.subtleBorder)
                    HStack(spacing: Space.s) {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 7, height: 7)
                        Text(L10n.fmt("已完成%1$@：現有 %2$d 格迷霧、%3$d 座遺跡、%4$d 張獎狀、%5$d 趟旅程。", lang: lang, L10n.tr(restore.mode.displayName, lang: lang), restore.resultingCellCount, restore.resultingLandmarkCount, restore.resultingCertificateCount, restore.resultingJourneys.count))
                            .font(MistType.caption)
                            .foregroundStyle(palette.primaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider().overlay(palette.subtleBorder)

                Button(role: .destructive) {
                    MistTheme.Haptics.lightTap()
                    showResetAlert = true
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "trash")
                        Text(L10n.tr("重設所有探索與迷霧", lang: lang))
                            .font(MistType.body.weight(.medium))
                    }
                    .foregroundStyle(palette.sealColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.s)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings_reset_all_progress_button")
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
        }
    }

    // MARK: - Home Screen Widget Snapshot Preview

    private var widgetSnapshotPreviewSection: some View {
        let snap = viewModel.latestWidgetSnapshot
        return VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle(L10n.tr("桌面小工具共享快照預覽", lang: lang), icon: "rectangle.grid.2x2.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snap.explorerName)
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text(L10n.fmt("已撥開 %1$@ · %2$d 國 %3$d 城", lang: lang, String(format: "%.2f%%", snap.exploredPercentage), snap.visitedCountryCount, snap.visitedCityCount))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                    Spacer()
                    Text("\(snap.unlockedLandmarkCount)/\(snap.totalLandmarkCount)")
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.accent)
                }

                Divider().overlay(palette.subtleBorder)

                HStack {
                    if let nearestName = snap.nearestLockedName, let dist = snap.nearestLockedDistanceMeters {
                        Label(L10n.fmt("最近未解鎖：%1$@（%2$@）", lang: lang, nearestName, CoordinateConverter.formatDistance(dist)), systemImage: "safari")
                            .font(MistType.caption)
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                    } else {
                        Text(L10n.tr("每次探索存檔自動同步至 App Group 共享快照供小工具讀取。", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                    }
                    Spacer()
                }
            }
            .padding(Space.l)
            .background(flatCardBackground)
            .overlay(flatCardBorder)
            .accessibilityIdentifier("settings_widget_snapshot_preview")
        }
    }

    // MARK: - Helpers

    private var flatCardBackground: some View {
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            .fill(palette.surface)
    }

    private var flatCardBorder: some View {
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.accent)
            Text(title)
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)
            Spacer()
        }
    }

    private func shortDatumTitle(_ mode: CoordinateConverter.DatumConversionMode) -> String {
        switch mode {
        case .wgs84: return L10n.tr("標準 WGS-84", lang: lang)
        case .autoRegional: return L10n.tr("大陸自動 GCJ-02", lang: lang)
        case .alwaysGCJ02: return L10n.tr("強制 GCJ-02", lang: lang)
        }
    }

    private func exportGPXFile() {
        feedbackError = nil
        let gpxString = viewModel.exportCurrentGPX()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MistOfEras_Track.gpx")
        do {
            try gpxString.write(to: url, atomically: true, encoding: .utf8)
            exportShareURL = url
            isShowingShareSheet = true
        } catch {
            feedbackError = L10n.fmt("GPX 匯出失敗：%@", lang: lang, error.localizedDescription)
        }
    }

    private func exportJSONBackupFile() {
        feedbackError = nil
        do {
            let data = try viewModel.exportBackupJSONData()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("MistOfEras_Backup.json")
            try data.write(to: url, options: [.atomic])
            exportShareURL = url
            isShowingShareSheet = true
        } catch {
            feedbackError = L10n.fmt("JSON 備份匯出失敗：%@", lang: lang, error.localizedDescription)
        }
    }

    private func handleGoogleTimelineImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            feedbackError = L10n.fmt("選擇 Google 時間軸檔案失敗：%@", lang: lang, error.localizedDescription)
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                _ = try viewModel.importGoogleTimelineData(data, fileName: url.lastPathComponent)
                feedbackError = nil
            } catch {
                feedbackError = L10n.fmt("匯入 Google 時間軸失敗：%@", lang: lang, error.localizedDescription)
            }
        }
    }

    private func handleTrackFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            feedbackError = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let ext = url.pathExtension.lowercased()
                if ext == "csv" {
                    try viewModel.importCSVData(data)
                } else {
                    try viewModel.importGPXData(data)
                }
            } catch {
                feedbackError = error.localizedDescription
            }
        }
    }

    private func handleBackupFileRestore(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            feedbackError = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let restoreResult = try viewModel.restoreBackupData(data, mode: selectedRestoreMode)
                lastBackupRestoreResult = restoreResult
            } catch {
                feedbackError = error.localizedDescription
            }
        }
    }
}

#if canImport(UIKit)
private struct ExportShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
