import MistCore
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// 設定、外觀主題、地理圍欄、省電精度、GPX / CSV 匯入匯出與本機備份管理 Sheet（克制博物館單層卡片＋Divider 分隔）
public struct DataManagementSheet: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var isImportingTrackFile: Bool = false
    @State private var isImportingBackupFile: Bool = false
    @State private var selectedRestoreMode: BackupRestoreMode = .mergeSafely
    @State private var exportShareURL: URL?
    @State private var isShowingShareSheet: Bool = false
    @State private var feedbackError: String?
    @State private var lastBackupRestoreResult: BackupRestoreResult?

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Space.xl) {
                        appearanceAndThemeEntryCard
                        geofencingSection
                        cityGeocodingPrivacySection
                        audioGuideSection
                        iCloudSyncSection
                        powerProfileSection
                        datumConversionSection
                        trackImportSection
                        backupAndExportSection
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
                    .padding(.bottom, Space.xl)
                }
            }
            .navigationTitle("設定與資料管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(palette.accent)
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("data_mgmt_done_button")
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
        }
    }

    // MARK: - Appearance & Theme Studio Entry

    private var appearanceAndThemeEntryCard: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle("外觀與主題配色", icon: "paintpalette.fill")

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
                                Text(mode.displayName)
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
                    dismiss()
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        viewModel.isThemeStudioPresented = true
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
                            Text("目前主題：\(viewModel.themePreset.displayName)")
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                            Text("點此開啟 6 套博物館成套主題工坊")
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

    // MARK: - Low-Power Heritage Geofencing (20-Region iOS Monitoring)

    private var geofencingSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            sectionTitle("省電古蹟靠近通知（地理圍欄）", icon: "dot.radiowaves.left.and.right")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.geofenceManager.isGeofencingEnabled },
                    set: { viewModel.setGeofencingEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("系統低耗電古蹟靠近監測")
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text("透過 iOS 地理圍欄與大幅位置變更自動輪替監測最近 \(HeritageGeofenceManager.maxMonitoredRegions) 座古蹟，幾乎不耗電。")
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
                        Text("監測中 \(viewModel.geofenceManager.monitoredRegionCount) / \(HeritageGeofenceManager.maxMonitoredRegions) 座古蹟")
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
                        Text("需「永遠允許」定位權限才能背景監測")
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Button("前往設定") {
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
                        Text("尚未啟用背景古蹟圍欄")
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
                        Text("精確位置目前關閉，建議於系統設定開啟以準確消霧")
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Button("前往設定") {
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
                        Text("系統目前因省電暫停定位更新，移動後將自動恢復")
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
            sectionTitle("足跡國家與城市辨識（隱私設定）", icon: "globe.asia.australia.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.placeGeocodingService.isCityGeocodingEnabled },
                    set: { viewModel.placeGeocodingService.isCityGeocodingEnabled = $0 }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("城市反查定位（傳送座標至 Apple 辨識城市）")
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text("走入新區域（約 5 公里粗網格）時每分鐘最多查詢 1 次以辨識縣市。關閉後完全不外送座標，且仍會離線記錄造訪國家。")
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
                    Text("已記錄 \(viewModel.progress.visitedCountryCount) 國 · \(viewModel.progress.visitedCityCount) 城")
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.primaryText)
                    Spacer()
                    if viewModel.placeGeocodingService.pendingCount > 0 {
                        Text("待反查 \(viewModel.placeGeocodingService.pendingCount) 格")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                    } else if let lastCity = viewModel.placeGeocodingService.lastResolvedCityName {
                        Text("最近：\(lastCity)")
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
            sectionTitle("古蹟語音導覽", icon: "headphones")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.speechService.autoSpeakOnUnlock },
                    set: { viewModel.speechService.autoSpeakOnUnlock = $0 }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("抵達古蹟自動語音導覽")
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text("解鎖新古蹟時以繁體中文自動朗讀景點名稱、年代與簡介，並溫柔壓低背景音樂不中斷播放。")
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
            sectionTitle("資料來源與授權", icon: "doc.text")

            VStack(alignment: .leading, spacing: Space.s) {
                ForEach([
                    "臺灣文化資產：文化部國家文化資產網開放資料（政府資料開放授權條款第 1 版）",
                    "世界遺產：Wikidata（CC0）",
                    "國界：Natural Earth（公有領域）",
                    "城市名稱：Apple 地圖反查",
                    "地圖：Apple Maps",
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
            sectionTitle("iCloud 跨裝置同步", icon: "icloud.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                Toggle(isOn: Binding(
                    get: { viewModel.cloudSyncManager.isCloudSyncEnabled },
                    set: { viewModel.cloudSyncManager.isCloudSyncEnabled = $0 }
                )) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("啟用 iCloud 雲端備份與同步")
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text("透過您的專屬 iCloud Drive 容器安全同步探索迷霧、足跡旅程與外觀偏好，換機資料仍在。")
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
                    Text("最後同步：\(lastSync.formatted(date: .abbreviated, time: .shortened))")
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
                        Text(viewModel.cloudSyncManager.isSyncing ? "同步中…" : "立即與 iCloud 同步")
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
            sectionTitle("定位省電與記錄精度", icon: "battery.100.bolt")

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
                                    Text(profile.displayName)
                                        .font(MistType.headline)
                                        .foregroundStyle(palette.primaryText)
                                    Spacer()
                                    if isSelected {
                                        HStack(spacing: Space.xs) {
                                            Circle()
                                                .fill(palette.secondaryAccent)
                                                .frame(width: 6, height: 6)
                                            Text("使用中")
                                                .font(MistType.caption.weight(.semibold))
                                                .foregroundStyle(palette.accent)
                                        }
                                    }
                                }

                                Text(profile.subtitle)
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.secondaryText)
                                    .multilineTextAlignment(.leading)

                                Text(profile.batteryHint)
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
            sectionTitle("跨區座標基準（WGS-84 / GCJ-02）", icon: "globe.badge.chevron.backward")

            VStack(alignment: .leading, spacing: Space.m) {
                Text("系統核心皆以標準 WGS-84 儲存探索格網。若在中國大陸區域匯入或比對火星座標（GCJ-02），可切換自動修正（自動排除臺港澳地區）。")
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
            sectionTitle("GPX / CSV 軌跡匯入", icon: "square.and.arrow.down.on.square.fill")

            VStack(spacing: Space.m) {
                Button {
                    feedbackError = nil
                    viewModel.importSampleTaipeiGPX()
                } label: {
                    HStack(spacing: Space.m) {
                        Image(systemName: "sparkles")
                            .font(.headline)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("一鍵匯入範例 GPX 歷史路線")
                                .font(MistType.headline)
                            Text("臺北北門→大稻埕＋總統府→小南門（2 分段自動消霧並解鎖遺跡）")
                                .font(MistType.caption)
                                .opacity(0.88)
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
                .accessibilityIdentifier("import_sample_gpx_button")

                Button {
                    feedbackError = nil
                    isImportingTrackFile = true
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "folder.badge.plus")
                        Text("從檔案匯入 GPX 或 CSV 軌跡")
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
                        Text(viewModel.healthKitImporter.isImporting ? "正在讀取健康 App 路線…" : "從 Apple 健康 App 匯入路線（近 90 天）")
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
                Text("最近一次軌跡匯入報告")
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.s) {
                reportMetric(label: "匯入座標點", value: "\(report.importedPointCount) 點")
                reportMetric(label: "軌跡分段數", value: "\(report.segmentCount) 段")
                reportMetric(label: "新消除迷霧", value: "\(report.newlyClearedCellCount) 格")
                reportMetric(label: "新解鎖遺跡", value: "\(report.newlyUnlockedLandmarks.count) 座")
            }

            if !report.newlyUnlockedLandmarks.isEmpty {
                Text("本次解鎖：\(report.newlyUnlockedLandmarks.map(\.name).joined(separator: "、"))")
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !report.warnings.isEmpty {
                Text("提示：\(report.warnings.prefix(2).joined(separator: "；"))")
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }
        }
        .accessibilityIdentifier("import_report_card")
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
            sectionTitle("匯出軌跡與本機安全備份", icon: "externaldrive.fill.badge.checkmark")

            VStack(spacing: Space.m) {
                // Storage Engine Diagnostics
                HStack(spacing: Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LZFSE 壓縮迷霧檔")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(viewModel.binaryFogFileSizeBytes > 0
                             ? "\(viewModel.binaryFogFileSizeBytes) bytes（\(viewModel.progress.exploredCellCount) 格）"
                             : "尚無格點封存")
                            .font(MistType.mono)
                            .foregroundStyle(palette.primaryText)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("SwiftData 旅程封存")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text("\(viewModel.storedJourneys.count) 趟完整足跡")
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
                            Text("匯出 GPX 軌跡")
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
                            Text("匯出 JSON 備份")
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
                    Text("從本機 JSON 備份還原策略")
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryText)

                    HStack(spacing: Space.s) {
                        ForEach(BackupRestoreMode.allCases, id: \.rawValue) { mode in
                            let selected = selectedRestoreMode == mode
                            Button {
                                selectedRestoreMode = mode
                            } label: {
                                Text(mode.displayName)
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
                            Text("選擇備份檔執行「\(selectedRestoreMode.displayName)」")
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
                        Text("已完成\(restore.mode.displayName)：現有 \(restore.resultingCellCount) 格迷霧、\(restore.resultingLandmarkCount) 座遺跡、\(restore.resultingCertificateCount) 張獎狀、\(restore.resultingJourneys.count) 趟旅程。")
                            .font(MistType.caption)
                            .foregroundStyle(palette.primaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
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
            sectionTitle("桌面小工具共享快照預覽", icon: "rectangle.grid.2x2.fill")

            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snap.explorerName)
                            .font(MistType.headline)
                            .foregroundStyle(palette.primaryText)
                        Text("已撥開 \(String(format: "%.2f%%", snap.exploredPercentage)) · \(snap.visitedCountryCount) 國 \(snap.visitedCityCount) 城")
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
                        Label("最近未解鎖：\(nearestName)（\(CoordinateConverter.formatDistance(dist))）", systemImage: "safari")
                            .font(MistType.caption)
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                    } else {
                        Text("每次探索存檔自動同步至 App Group 共享快照供小工具讀取。")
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
        case .wgs84: return "標準 WGS-84"
        case .autoRegional: return "大陸自動 GCJ-02"
        case .alwaysGCJ02: return "強制 GCJ-02"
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
            feedbackError = "GPX 匯出失敗：\(error.localizedDescription)"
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
            feedbackError = "JSON 備份匯出失敗：\(error.localizedDescription)"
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
