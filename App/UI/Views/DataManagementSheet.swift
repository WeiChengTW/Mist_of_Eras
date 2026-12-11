import MistCore
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// 設定、外觀主題、省電精度、GPX / CSV 匯入匯出與版本化本機備份管理 Sheet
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
                palette.backgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        appearanceAndThemeEntryCard
                        geofencingSection
                        powerProfileSection
                        datumConversionSection
                        trackImportSection
                        backupAndExportSection

                        if let feedbackError {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(palette.sealColor)
                                Text(feedbackError)
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.primaryText)
                                Spacer()
                            }
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 14).fill(palette.sealColor.opacity(0.20)))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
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
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("外觀與主題配色", icon: "paintpalette.fill")

            VStack(spacing: 12) {
                // Quick 3-way appearance mode switcher inline
                HStack(spacing: 6) {
                    ForEach(AppearanceMode.allCases) { mode in
                        let selected = viewModel.appearanceMode == mode
                        Button {
                            MistTheme.Haptics.lightTap()
                            withAnimation(.snappy) { viewModel.setAppearanceMode(mode) }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode.symbolName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(mode.displayName)
                                    .font(.system(size: 12.5, weight: .bold))
                            }
                            .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(selected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.elevatedSurface))
                            )
                        }
                        .accessibilityIdentifier("settings_appearance_\(mode.rawValue)")
                    }
                }

                // Open full Theme Studio with 6 presets
                Button {
                    MistTheme.Haptics.lightTap()
                    dismiss()
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        viewModel.isThemeStudioPresented = true
                    }
                } label: {
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            ForEach(Array(palette.swatchColors.enumerated()), id: \.offset) { _, swatch in
                                Circle()
                                    .fill(swatch)
                                    .frame(width: 14, height: 14)
                                    .overlay(Circle().strokeBorder(palette.border.opacity(0.5), lineWidth: 0.8))
                            }
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("目前主題：\(viewModel.themePreset.displayName)")
                                .font(MistTheme.serifTitle(14.5, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                            Text("點此開啟 6 套博物館成套主題工坊")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.secondaryText)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(palette.accent)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(palette.elevatedSurface))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(palette.border.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings_open_theme_studio_button")
            }
            .padding(14)
            .cartographyGlass(cornerRadius: 18, borderOpacity: 0.34)
        }
    }

    // MARK: - Low-Power Heritage Geofencing (20-Region iOS Monitoring)

    private var geofencingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("省電古蹟靠近通知（地理圍欄）", icon: "dot.radiowaves.left.and.right")

            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: Binding(
                    get: { viewModel.geofenceManager.isGeofencingEnabled },
                    set: { viewModel.setGeofencingEnabled($0) }
                )) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("系統低耗電古蹟靠近監測")
                            .font(MistTheme.serifTitle(14.5, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                        Text("透過 iOS 地理圍欄與大幅位置變更自動輪替監測最近 \(HeritageGeofenceManager.maxMonitoredRegions) 座古蹟，幾乎不耗電。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                .tint(palette.secondaryAccent)
                .accessibilityIdentifier("settings_geofence_toggle")

                HStack(spacing: 8) {
                    EraPillBadge(
                        title: "監測中 \(viewModel.geofenceManager.monitoredRegionCount) / \(HeritageGeofenceManager.maxMonitoredRegions) 座古蹟",
                        color: viewModel.geofenceManager.isGeofencingEnabled ? palette.secondaryAccent : palette.mutedText,
                        icon: "mappin.and.ellipse"
                    )
                    Spacer()
                    if let statusMsg = viewModel.geofenceManager.lastStatusMessage {
                        Text(statusMsg)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.mutedText)
                            .lineLimit(1)
                    }
                }
            }
            .padding(14)
            .cartographyGlass(cornerRadius: 18, borderOpacity: 0.34)
        }
    }

    // MARK: - Power & Precision Profile

    private var powerProfileSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("定位省電與記錄精度", icon: "battery.100.bolt")

            VStack(spacing: 10) {
                ForEach(TrackingPowerProfile.allCases) { profile in
                    let isSelected = viewModel.powerProfile == profile
                    Button {
                        MistTheme.Haptics.lightTap()
                        viewModel.setPowerProfile(profile)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: profile.symbolName)
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(isSelected ? palette.accentForeground : palette.accent)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle().fill(
                                        isSelected
                                            ? AnyShapeStyle(palette.accentButtonGradient)
                                            : AnyShapeStyle(palette.elevatedSurface)
                                    )
                                )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(profile.displayName)
                                        .font(MistTheme.serifTitle(15.5, weight: .bold))
                                        .foregroundStyle(palette.primaryText)
                                    Spacer()
                                    if isSelected {
                                        Label("使用中", systemImage: "checkmark.circle.fill")
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundStyle(palette.secondaryAccent)
                                    }
                                }

                                Text(profile.subtitle)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(palette.secondaryText)
                                    .multilineTextAlignment(.leading)

                                Text(profile.batteryHint)
                                    .font(MistTheme.metric(11, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.secondaryAccent : palette.border.opacity(0.28),
                                    lineWidth: isSelected ? 1.6 : 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("power_profile_\(profile.rawValue)")
                }
            }
        }
    }

    // MARK: - Datum Conversion (GCJ-02)

    private var datumConversionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("跨區座標基準（WGS-84 / GCJ-02）", icon: "globe.badge.chevron.backward")

            VStack(alignment: .leading, spacing: 10) {
                Text("系統核心皆以標準 WGS-84 儲存探索格網。若在中國大陸區域匯入或比對火星座標（GCJ-02），可切換自動修正（自動排除臺港澳地區）。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.secondaryText)
                    .lineSpacing(3.5)

                HStack(spacing: 6) {
                    ForEach(CoordinateConverter.DatumConversionMode.allCases) { mode in
                        let selected = viewModel.datumConversionMode == mode
                        Button {
                            MistTheme.Haptics.lightTap()
                            viewModel.setDatumConversionMode(mode)
                        } label: {
                            Text(shortDatumTitle(mode))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(selected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.elevatedSurface))
                                )
                        }
                        .accessibilityIdentifier("datum_\(mode.rawValue)")
                    }
                }
            }
            .padding(14)
            .cartographyGlass(cornerRadius: 16, borderOpacity: 0.30)
        }
    }

    // MARK: - GPX / CSV Import

    private var trackImportSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("GPX / CSV 軌跡匯入", icon: "square.and.arrow.down.on.square.fill")

            VStack(spacing: 12) {
                Button {
                    feedbackError = nil
                    viewModel.importSampleTaipeiGPX()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 17, weight: .bold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("一鍵匯入範例 GPX 歷史路線")
                                .font(.system(size: 14.5, weight: .bold))
                            Text("臺北北門→大稻埕＋總統府→小南門（2 分段自動消霧並解鎖遺跡）")
                                .font(.system(size: 11))
                                .opacity(0.88)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(palette.accentButtonGradient)
                    )
                }
                .accessibilityIdentifier("import_sample_gpx_button")

                Button {
                    feedbackError = nil
                    isImportingTrackFile = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.badge.plus")
                        Text("從檔案匯入 GPX 或 CSV 軌跡")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12.5)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(palette.elevatedSurface))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(palette.border.opacity(0.36), lineWidth: 1))
                }
                .accessibilityIdentifier("import_track_file_button")

                if let report = viewModel.lastImportReport {
                    importReportCard(report)
                }
            }
            .padding(14)
            .cartographyGlass(cornerRadius: 18, borderOpacity: 0.34)
        }
    }

    private func importReportCard(_ report: ImportReport) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("最近一次軌跡匯入報告", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.secondaryAccent)
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                reportMetric(label: "匯入座標點", value: "\(report.importedPointCount) 點")
                reportMetric(label: "軌跡分段數", value: "\(report.segmentCount) 段")
                reportMetric(label: "新消除迷霧", value: "\(report.newlyClearedCellCount) 格")
                reportMetric(label: "新解鎖遺跡", value: "\(report.newlyUnlockedLandmarks.count) 座")
            }

            if !report.newlyUnlockedLandmarks.isEmpty {
                Text("本次解鎖：\(report.newlyUnlockedLandmarks.map(\.name).joined(separator: "、"))")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !report.warnings.isEmpty {
                Text("提示：\(report.warnings.prefix(2).joined(separator: "；"))")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.mutedText)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(palette.secondaryAccent.opacity(0.45), lineWidth: 1))
        .accessibilityIdentifier("import_report_card")
    }

    private func reportMetric(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.mutedText)
            Text(value)
                .font(MistTheme.metric(14, weight: .bold))
                .foregroundStyle(palette.primaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 9).fill(palette.elevatedSurface))
    }

    // MARK: - Export & Local Backup

    private var backupAndExportSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("匯出軌跡與本機安全備份", icon: "externaldrive.fill.badge.checkmark")

            VStack(spacing: 12) {
                // Storage Engine Diagnostics (LZFSE binary fog + SwiftData journeys)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LZFSE 壓縮迷霧檔")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.mutedText)
                        Text(viewModel.binaryFogFileSizeBytes > 0
                             ? "\(viewModel.binaryFogFileSizeBytes) bytes（\(viewModel.progress.exploredCellCount) 格）"
                             : "尚無格點封存")
                            .font(MistTheme.mono(11, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("SwiftData 旅程封存")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.mutedText)
                        Text("\(viewModel.storedJourneys.count) 趟完整足跡")
                            .font(MistTheme.metric(12, weight: .bold))
                            .foregroundStyle(palette.accent)
                    }
                }
                .padding(11)
                .background(RoundedRectangle(cornerRadius: 11).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(palette.subtleBorder.opacity(0.35), lineWidth: 1))

                HStack(spacing: 10) {
                    Button {
                        exportGPXFile()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "doc.text.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(palette.accent)
                            Text("匯出 GPX 軌跡")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.elevatedSurface))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(palette.border.opacity(0.35), lineWidth: 1))
                    }
                    .accessibilityIdentifier("export_gpx_button")

                    Button {
                        exportJSONBackupFile()
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "arrow.up.doc.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(palette.secondaryAccent)
                            Text("匯出 JSON 備份")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.elevatedSurface))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(palette.secondaryAccent.opacity(0.38), lineWidth: 1))
                    }
                    .accessibilityIdentifier("export_backup_json_button")
                }

                Divider().overlay(palette.border.opacity(0.24))

                VStack(alignment: .leading, spacing: 8) {
                    Text("從本機 JSON 備份還原策略")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)

                    HStack(spacing: 8) {
                        ForEach(BackupRestoreMode.allCases, id: \.rawValue) { mode in
                            let selected = selectedRestoreMode == mode
                            Button {
                                selectedRestoreMode = mode
                            } label: {
                                Text(mode.displayName)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(selected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.elevatedSurface))
                                    )
                            }
                        }
                    }

                    Button {
                        feedbackError = nil
                        isImportingBackupFile = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.down.doc.fill")
                            Text("選擇備份檔執行「\(selectedRestoreMode.displayName)」")
                                .font(.system(size: 13.5, weight: .semibold))
                        }
                        .foregroundStyle(palette.primaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 13).fill(palette.elevatedSurface))
                        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(palette.border.opacity(0.36), lineWidth: 1))
                    }
                    .accessibilityIdentifier("restore_backup_button")
                }

                if let restore = lastBackupRestoreResult {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.secondaryAccent)
                        Text("已完成\(restore.mode.displayName)：現有 \(restore.resultingCellCount) 格迷霧、\(restore.resultingLandmarkCount) 座遺跡、\(restore.resultingCertificateCount) 張獎狀。")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.primaryText)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 11).fill(palette.secondaryAccent.opacity(0.16)))
                }
            }
            .padding(14)
            .cartographyGlass(cornerRadius: 18, borderOpacity: 0.34)
        }
    }

    // MARK: - Helpers

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(palette.accent)
            Text(title)
                .font(MistTheme.serifTitle(16.5, weight: .bold))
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
