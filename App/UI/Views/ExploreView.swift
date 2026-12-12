import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 主探索地圖頁（克制博物館 · 地圖優先設計：地圖露出 ≥ 70%，畫面僅保留頂部狀態膠囊、右側單一工具列、底部主按鈕＋上拉詳細面板）
public struct ExploreView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @State private var showResetAlert: Bool = false
    @State private var isDetailSheetPresented: Bool = false

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    private var activePreviewRoute: VirtualRoute? {
        guard !viewModel.hidesPreviewRouteForShowcase else {
            return nil
        }
        if let guided = viewModel.activeGuidedRoute {
            return guided
        }
        guard viewModel.locationService.trackingMode == .virtual,
              viewModel.locationService.virtualSnapshot.mode == .guidedRoute else {
            return nil
        }
        return viewModel.locationService.selectedRoute
    }

    private var effectiveMapStyle: MapAppearanceStyle {
        switch viewModel.mapStyle {
        case .satelliteHybrid:
            return .satelliteHybrid
        case .standard:
            return .standard
        case .darkMuted, .lightMuted:
            return palette.isDark ? .darkMuted : .lightMuted
        }
    }

    private var activeRegionSummary: String {
        if let era = viewModel.selectedEraFilter {
            return era.displayName
        }
        if viewModel.isEraserMode {
            return "橡皮擦 · \(Int(viewModel.eraserRadiusMeters))m"
        }
        if viewModel.selectedHistoricalMapLayer != .modern {
            return viewModel.selectedHistoricalMapLayer.displayName
        }
        if viewModel.locationService.trackingMode == .virtual {
            return viewModel.locationService.selectedRoute.region
        }
        return "即時探索"
    }

    public var body: some View {
        ZStack {
            // Full-screen interactive Fog of War Map
            ExplorationMapView(
                exploredTiles: [],
                exploredCells: viewModel.progress.exploredCells,
                fogIncrementalRevision: viewModel.fogIncrementalRevision,
                fogIncrementalCells: viewModel.fogIncrementalCells,
                fogFullRefreshRevision: viewModel.fogFullRefreshRevision,
                showsVisitDepthHeat: viewModel.showsVisitDepthHeat,
                fogEdgeStyle: viewModel.fogEdgeStyle,
                routePoints: viewModel.progress.routeHistory,
                landmarks: viewModel.landmarks,
                unlockedLandmarkIDs: viewModel.unlockedLandmarkIDs,
                playerCoordinate: viewModel.locationService.currentCoordinate,
                playerHeadingDegrees: viewModel.locationService.headingDegrees,
                previewRoute: activePreviewRoute,
                isFollowingUser: $viewModel.isFollowingUser,
                cameraCommand: $viewModel.cameraCommand,
                mapStyle: effectiveMapStyle,
                historicalMapLayer: viewModel.selectedHistoricalMapLayer,
                historicalMapOpacity: viewModel.historicalMapOpacity,
                fogColor: palette.mapFogUIColor,
                trailColor: palette.mapTrailUIColor,
                visitHeatTintColor: palette.mapHeatTintUIColor,
                accentColor: palette.mapAccentUIColor,
                themePalette: palette.isDark ? .archivalDark : .archivalLight,
                selectedEraFilter: viewModel.selectedEraFilter,
                isEraserMode: viewModel.isEraserMode,
                eraserRadiusMeters: viewModel.eraserRadiusMeters,
                onBeginEraseStroke: {
                    viewModel.beginEraseStroke()
                },
                onEraseCoordinate: { coord in
                    viewModel.eraseFog(at: coord)
                },
                onEndEraseStroke: {
                    viewModel.endEraseStroke()
                },
                onSelectLandmark: { landmark in
                    MistTheme.Haptics.lightTap()
                    viewModel.openLandmarkStory(landmark)
                }
            )
            .ignoresSafeArea()

            // Restrained 3-element Map-First Chrome
            VStack(spacing: Space.s) {
                // 1. Top compact status capsule (tap to expand Era Time-Scrubber)
                topStatusCapsule

                if viewModel.locationService.trackingMode == .gps && viewModel.locationService.isReducedAccuracy {
                    locationAccuracyNoticeBanner
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if viewModel.locationService.isSystemLocationPaused {
                    systemLocationPausedBanner
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if viewModel.isEraScrubberVisible {
                    eraTimeScrubberCard
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                Spacer(minLength: Space.m)

                // 2. Right-side single vertical glass toolbar (Map Style / Eraser / Recenter)
                HStack {
                    Spacer()
                    rightVerticalToolbar
                }

                // 3. Bottom primary Start/Pause CTA + Details sheet trigger (or compact Eraser bar)
                if viewModel.isEraserMode {
                    eraserBottomBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    bottomActionRow
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.s)
            .padding(.bottom, 84)
            .animation(.snappy(duration: 0.24), value: viewModel.isEraScrubberVisible)
            .animation(.snappy(duration: 0.24), value: viewModel.isEraserMode)
        }
        .sheet(isPresented: $isDetailSheetPresented) {
            ExploreDetailSheet(
                viewModel: viewModel,
                onOpenRoutePicker: {
                    isDetailSheetPresented = false
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(220))
                        viewModel.isRoutePickerPresented = true
                    }
                }
            )
            .environment(\.mistPalette, palette)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
            .presentationDetents([.height(120), .medium, .large])
            .presentationBackgroundInteraction(.enabled)
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $viewModel.isRoutePickerPresented) {
            VirtualRoutePickerSheet(
                routes: viewModel.locationService.availableRoutes,
                selectedRouteID: viewModel.locationService.virtualSnapshot.mode == .guidedRoute
                    ? viewModel.locationService.selectedRoute.id
                    : nil,
                isFreeRoamActive: viewModel.locationService.virtualSnapshot.mode == .freeRoam,
                onSelectRoute: { route in
                    viewModel.selectRoute(route)
                },
                onSelectFreeRoam: {
                    viewModel.startFreeRoam()
                }
            )
            .environment(\.mistPalette, palette)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .alert("重設探索進度？", isPresented: $showResetAlert) {
            Button("取消", role: .cancel) {}
            Button("全部清除", role: .destructive) {
                viewModel.resetAllProgress()
            }
        } message: {
            Text("將會清除所有已消除的迷霧格點、探索軌跡、解鎖遺跡、獎章、獎狀與旅程紀錄，且無法復原。")
        }
    }

    // MARK: - 1. Top Compact Status Capsule

    private var topStatusCapsule: some View {
        HStack(spacing: Space.m) {
            Button {
                MistTheme.Haptics.lightTap()
                withAnimation(.snappy(duration: 0.24)) {
                    viewModel.isEraScrubberVisible.toggle()
                }
            } label: {
                HStack(spacing: Space.s) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 8, height: 8)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Space.xs) {
                            Text(activeRegionSummary)
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)

                            Image(systemName: viewModel.isEraScrubberVisible ? "chevron.up" : "chevron.down")
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                        }

                        HStack(spacing: Space.s) {
                            Text(viewModel.formattedExploredPercentage)
                                .font(MistType.metricCompact)
                                .foregroundStyle(palette.accent)
                            Text("·")
                                .foregroundStyle(palette.mutedText)
                            Text(viewModel.formattedTotalDistance)
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                            Text("·")
                                .foregroundStyle(palette.mutedText)
                            Text(viewModel.formattedLandmarkRatio)
                                .font(MistType.caption.monospacedDigit())
                                .foregroundStyle(palette.secondaryText)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("切換時代篩選，目前為\(activeRegionSummary)")
            .accessibilityIdentifier("explore_era_scrubber_button")

            Spacer(minLength: Space.xs)

            Menu {
                Button {
                    viewModel.isThemeStudioPresented = true
                } label: {
                    Label("外觀與主題工坊（\(viewModel.themePreset.displayName)）", systemImage: "paintpalette")
                }

                Button {
                    viewModel.isThemedRoutesPresented = true
                } label: {
                    Label("主題散步路線（\(VirtualRouteCatalog.all.count) 條）", systemImage: "figure.walk")
                }

                Button {
                    viewModel.isFootprintPosterPresented = true
                } label: {
                    Label("生成 9:16 典藏足跡海報", systemImage: "photo.artframe")
                }

                Button {
                    viewModel.isDataManagementPresented = true
                } label: {
                    Label("設定、圍欄、GPX 匯入與備份", systemImage: "slider.horizontal.3")
                }

                Button {
                    viewModel.setFogEdgeStyle(viewModel.fogEdgeStyle == .stippledDotMatrix ? .softFeathered : .stippledDotMatrix)
                } label: {
                    Label("迷霧筆觸：\(viewModel.fogEdgeStyle.displayName)", systemImage: "circle.grid.3x3")
                }

                Divider()

                Button {
                    viewModel.runShowcaseDemo()
                } label: {
                    Label("一鍵體驗：臺北古蹟巡禮示範", systemImage: "sparkles")
                }

                Button {
                    viewModel.importSampleTaipeiGPX()
                } label: {
                    Label("一鍵匯入範例 GPX 歷史路線", systemImage: "square.and.arrow.down")
                }

                Button {
                    viewModel.showsVisitDepthHeat.toggle()
                } label: {
                    Label(
                        viewModel.showsVisitDepthHeat ? "隱藏道路重訪熱度" : "顯示道路重訪熱度",
                        systemImage: "flame"
                    )
                }

                Divider()

                Button(role: .destructive) {
                    showResetAlert = true
                } label: {
                    Label("重設所有探索與迷霧", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("更多探索選項")
            .accessibilityIdentifier("explore_tools_menu")
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .cartographyGlass(cornerRadius: Radius.card)
    }

    private var locationAccuracyNoticeBanner: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "location.slash")
                .font(MistType.caption)
                .foregroundStyle(palette.accent)

            Text("精確位置已關閉，建議開啟以準確消霧與解鎖古蹟")
                .font(MistType.caption)
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)

            Spacer(minLength: Space.xs)

            Button("前往設定") {
                MistTheme.Haptics.lightTap()
                viewModel.openSystemSettings()
            }
            .font(MistType.caption.weight(.semibold))
            .foregroundStyle(palette.accentForeground)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs + 2)
            .background(Capsule().fill(palette.accent))
            .accessibilityIdentifier("explore_open_settings_accuracy_button")
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .cartographyGlass(cornerRadius: Radius.control)
        .accessibilityIdentifier("explore_reduced_accuracy_banner")
    }

    private var systemLocationPausedBanner: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "pause.circle")
                .font(MistType.caption)
                .foregroundStyle(palette.accent)

            Text("系統已省電暫停定位，移動後將自動恢復記錄")
                .font(MistType.caption)
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .cartographyGlass(cornerRadius: Radius.control)
        .accessibilityIdentifier("explore_system_paused_banner")
    }

    private var statusDotColor: Color {
        if viewModel.isEraserMode { return palette.sealColor }
        switch viewModel.locationService.trackingStatus {
        case .active, .completed: return palette.secondaryAccent
        case .paused: return palette.accent
        case .idle: return palette.mutedText
        }
    }

    // MARK: - Expandable Era Time-Scrubber

    private var eraTimeScrubberCard: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    eraScrubberChip(title: "全部年代", isSelected: viewModel.selectedEraFilter == nil) {
                        viewModel.selectEraFilter(nil)
                    }
                    ForEach(HistoricalEra.allCases.sorted(by: { $0.chronologicalOrder < $1.chronologicalOrder })) { era in
                        eraScrubberChip(title: era.shortTitle, isSelected: viewModel.selectedEraFilter == era) {
                            viewModel.selectEraFilter(era)
                        }
                    }
                }
            }

            if let selectedEra = viewModel.selectedEraFilter {
                Divider()
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("\(selectedEra.displayName) · \(selectedEra.timeSpanDescription)")
                        .font(MistType.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.primaryText)
                    Text(selectedEra.eraGuideSummary)
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(2)
                }
            }
        }
        .padding(Space.m)
        .cartographyGlass(cornerRadius: Radius.card)
        .accessibilityIdentifier("era_time_scrubber_card")
    }

    private func eraScrubberChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(MistType.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
                .padding(.horizontal, Space.m)
                .padding(.vertical, Space.s)
                .background(
                    Capsule()
                        .fill(isSelected ? palette.accent : palette.elevatedSurface.opacity(0.6))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. Right-Side Single Vertical Glass Toolbar

    private var rightVerticalToolbar: some View {
        VStack(spacing: 0) {
            Button {
                viewModel.cycleMapStyle()
            } label: {
                Image(systemName: mapStyleIcon)
                    .font(MistType.body)
                    .foregroundStyle(palette.primaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("切換地圖樣式，目前為\(effectiveMapStyle.displayName)")
            .accessibilityIdentifier("explore_map_style_button")

            Divider()
                .frame(width: 24)

            Button {
                viewModel.toggleEraserMode()
            } label: {
                Image(systemName: "eraser.fill")
                    .font(MistType.body)
                    .foregroundStyle(viewModel.isEraserMode ? palette.sealColor : palette.primaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(viewModel.isEraserMode ? "關閉迷霧橡皮擦" : "開啟迷霧橡皮擦")
            .accessibilityIdentifier("explore_eraser_toggle_button")

            Divider()
                .frame(width: 24)

            Button {
                viewModel.recenterOnPlayer()
            } label: {
                Image(systemName: viewModel.isFollowingUser ? "location.fill" : "location")
                    .font(MistType.body)
                    .foregroundStyle(viewModel.isFollowingUser ? palette.accent : palette.primaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("回到目前位置")
            .accessibilityIdentifier("explore_recenter_button")
        }
        .cartographyGlass(cornerRadius: Radius.control)
    }

    private var mapStyleIcon: String {
        switch effectiveMapStyle {
        case .darkMuted: return "moon.stars"
        case .lightMuted: return "map"
        case .standard: return "map.fill"
        case .satelliteHybrid: return "globe.asia.australia"
        }
    }

    // MARK: - 3. Bottom Primary CTA + Pull-Up Details Trigger

    private var bottomActionRow: some View {
        HStack(spacing: Space.s) {
            Button {
                viewModel.toggleExploration()
            } label: {
                HStack(spacing: Space.s) {
                    Image(systemName: viewModel.locationService.isTrackingActive ? "pause.fill" : "play.fill")
                        .font(MistType.headline)
                    Text(primaryActionTitle)
                        .font(MistType.headline)
                }
                .foregroundStyle(palette.accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.m)
                .background(
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .fill(palette.accent)
                )
            }
            .accessibilityIdentifier("explore_start_pause_button")

            Button {
                MistTheme.Haptics.lightTap()
                isDetailSheetPresented = true
            } label: {
                HStack(spacing: Space.xs) {
                    Image(systemName: "slider.horizontal.below.rectangle")
                        .font(MistType.body)
                    Text("詳細")
                        .font(MistType.body)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.primaryText)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
                .cartographyGlass(cornerRadius: Radius.control)
            }
            .accessibilityLabel("展開探索詳細設定")
            .accessibilityIdentifier("explore_details_sheet_button")
        }
    }

    private var primaryActionTitle: String {
        switch viewModel.locationService.trackingStatus {
        case .active: return "暫停探索"
        case .paused: return "繼續探索"
        case .completed: return "重新巡禮"
        case .idle: return "開始探索"
        }
    }

    // MARK: - Compact Eraser Bottom Bar (Same 3-block restraint)

    private var eraserBottomBar: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if let summary = viewModel.lastEraseSummary {
                Text(summary)
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }

            HStack(spacing: Space.s) {
                HStack(spacing: Space.xs) {
                    ForEach([40.0, 70.0, 120.0], id: \.self) { radius in
                        let selected = abs(viewModel.eraserRadiusMeters - radius) < 1
                        Button {
                            MistTheme.Haptics.lightTap()
                            viewModel.eraserRadiusMeters = radius
                        } label: {
                            Text("\(Int(radius))m")
                                .font(MistType.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(selected ? Color.white : palette.primaryText)
                                .padding(.horizontal, Space.m)
                                .padding(.vertical, Space.s)
                                .background(
                                    Capsule()
                                        .fill(selected ? palette.sealColor : palette.elevatedSurface.opacity(0.7))
                                )
                        }
                        .accessibilityIdentifier("eraser_radius_\(Int(radius))")
                    }
                }

                Spacer(minLength: Space.xs)

                Button {
                    viewModel.undoLastErase()
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "arrow.uturn.backward")
                        Text("復原")
                    }
                    .font(MistType.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(viewModel.canUndoErase ? palette.primaryText : palette.mutedText)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.s)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(palette.elevatedSurface.opacity(0.8))
                    )
                }
                .disabled(!viewModel.canUndoErase)
                .accessibilityIdentifier("eraser_undo_button")

                Button {
                    viewModel.toggleEraserMode()
                } label: {
                    Text("完成")
                        .font(MistType.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, Space.l)
                        .padding(.vertical, Space.s)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(palette.accent)
                        )
                }
                .accessibilityIdentifier("eraser_done_button")
            }
        }
        .padding(Space.m)
        .cartographyGlass(cornerRadius: Radius.card)
        .accessibilityIdentifier("eraser_control_deck")
    }
}

// MARK: - Pull-Up Exploration Details Sheet (.height(120) / .medium)

private struct ExploreDetailSheet: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    let onOpenRoutePicker: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                // Key Metrics & Telemetry Row (Visible at .height(120) peek detent)
                HStack(spacing: Space.m) {
                    AnimatedMetricItem(icon: "aqi.medium", value: viewModel.formattedExploredArea, label: "消除面積")
                    AnimatedMetricItem(icon: "figure.walk", value: viewModel.formattedTotalDistance, label: "累計里程")
                    AnimatedMetricItem(icon: "mountain.2", value: viewModel.formattedAltitude, label: "目前海拔")
                    AnimatedMetricItem(icon: "arrow.up.right", value: viewModel.formattedElevationGain, label: "累計爬升")
                }

                Divider()

                // Tracking Mode & Speed Controls
                VStack(alignment: .leading, spacing: Space.m) {
                    HStack(spacing: Space.s) {
                        ForEach(TrackingMode.allCases) { mode in
                            let selected = viewModel.locationService.trackingMode == mode
                            Button {
                                viewModel.setTrackingMode(mode)
                            } label: {
                                Text(mode.displayName)
                                    .font(MistType.body)
                                    .fontWeight(selected ? .semibold : .regular)
                                    .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, Space.s)
                                    .background(
                                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                            .fill(selected ? palette.accent : palette.elevatedSurface)
                                    )
                            }
                            .accessibilityIdentifier("mode_\(mode.rawValue)")
                        }
                    }

                    if viewModel.locationService.trackingMode == .virtual {
                        HStack(spacing: Space.s) {
                            Button(action: onOpenRoutePicker) {
                                HStack(spacing: Space.s) {
                                    Image(systemName: "signpost.right")
                                        .foregroundStyle(palette.accent)
                                    Text(viewModel.locationService.virtualSnapshot.routeName ?? viewModel.locationService.selectedRoute.name)
                                        .font(MistType.body)
                                        .foregroundStyle(palette.primaryText)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.mutedText)
                                }
                                .padding(.horizontal, Space.m)
                                .padding(.vertical, Space.s)
                                .background(
                                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                        .fill(palette.elevatedSurface)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("explore_route_picker_button")

                            HStack(spacing: Space.xs) {
                                ForEach([1.0, 5.0, 10.0], id: \.self) { speed in
                                    let isCurrent = abs(viewModel.locationService.speedMultiplier - speed) < 0.1
                                    Button {
                                        viewModel.setSpeedMultiplier(speed)
                                    } label: {
                                        Text("\(Int(speed))x")
                                            .font(MistType.caption)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(isCurrent ? palette.accentForeground : palette.primaryText)
                                            .padding(.horizontal, Space.s)
                                            .padding(.vertical, Space.s)
                                            .background(
                                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                                    .fill(isCurrent ? palette.accent : palette.elevatedSurface)
                                            )
                                    }
                                    .accessibilityIdentifier("speed_\(Int(speed))x")
                                }
                            }
                        }
                    }

                    // Power Profile Quick Picker
                    HStack {
                        Text("定位省電精度")
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Menu {
                            ForEach(TrackingPowerProfile.allCases) { profile in
                                Button {
                                    viewModel.setPowerProfile(profile)
                                } label: {
                                    Label(
                                        "\(profile.displayName)（\(profile.batteryHint)）",
                                        systemImage: viewModel.powerProfile == profile ? "checkmark" : profile.symbolName
                                    )
                                }
                            }
                        } label: {
                            HStack(spacing: Space.xs) {
                                Text(viewModel.powerProfile.displayName)
                                    .font(MistType.body)
                                    .fontWeight(.semibold)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(MistType.caption)
                            }
                            .foregroundStyle(palette.accent)
                        }
                        .accessibilityLabel("切換定位省電精度，目前為\(viewModel.powerProfile.displayName)")
                        .accessibilityIdentifier("explore_power_profile_picker")
                    }
                    if viewModel.geofenceManager.isGeofencingEnabled && !viewModel.geofenceManager.hasAlwaysAuthorization {
                        Divider()
                        HStack(spacing: Space.s) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(MistType.caption)
                                .foregroundStyle(palette.accent)
                            Text("古蹟圍欄需「永遠允許」定位權限")
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Button("前往設定") {
                                MistTheme.Haptics.lightTap()
                                viewModel.openSystemSettings()
                            }
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                        }
                    }

                    if HistoricalMapLayer.isAvailable {
                    Divider()

                    // C2: Historical Map Overlay Controls
                    VStack(alignment: .leading, spacing: Space.s) {
                        HStack {
                            Text("百年古地圖疊圖")
                                .font(MistType.body)
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Text(viewModel.selectedHistoricalMapLayer.displayName)
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Space.s) {
                                ForEach(HistoricalMapLayer.allCases) { layer in
                                    let isSelected = viewModel.selectedHistoricalMapLayer == layer
                                    Button {
                                        viewModel.setHistoricalMapLayer(layer)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(layer.yearTag)
                                                .font(MistType.caption.weight(.semibold))
                                                .foregroundStyle(isSelected ? palette.accentForeground.opacity(0.85) : palette.accent)
                                            Text(layer.displayName)
                                                .font(MistType.caption.weight(isSelected ? .semibold : .regular))
                                                .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, Space.m)
                                        .padding(.vertical, Space.s)
                                        .background(
                                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                                .fill(isSelected ? palette.accent : palette.elevatedSurface)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                                .strokeBorder(isSelected ? palette.accent : palette.subtleBorder, lineWidth: 0.5)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("切換古地圖圖層：\(layer.displayName)")
                                    .accessibilityIdentifier("historical_map_\(layer.rawValue)")
                                }
                            }
                        }

                        if viewModel.selectedHistoricalMapLayer != .modern {
                            Text(viewModel.selectedHistoricalMapLayer.subtitle)
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)

                            HStack(spacing: Space.s) {
                                Text("疊圖透明度")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.secondaryText)
                                Slider(
                                    value: Binding(
                                        get: { viewModel.historicalMapOpacity },
                                        set: { viewModel.setHistoricalMapOpacity($0) }
                                    ),
                                    in: 0.25...1.0
                                )
                                .tint(palette.accent)
                                .accessibilityLabel("調整古地圖疊圖透明度")
                                .accessibilityIdentifier("historical_map_opacity_slider")
                                Text("\(Int((viewModel.historicalMapOpacity * 100).rounded()))%")
                                    .font(MistType.caption.monospacedDigit())
                                    .foregroundStyle(palette.primaryText)
                                    .frame(width: 40, alignment: .trailing)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("圖資來源：\(viewModel.selectedHistoricalMapLayer.attributionText)")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                if let reminder = viewModel.selectedHistoricalMapLayer.licenseReminder {
                                    Text(reminder)
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.mutedText)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    }

                    Divider()

                    HStack {
                        Text("真實步行主題路線")
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Button {
                            MistTheme.Haptics.lightTap()
                            dismiss()
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(220))
                                viewModel.isThemedRoutesPresented = true
                            }
                        } label: {
                            HStack(spacing: Space.xs) {
                                Text(viewModel.activeGuidedRoute?.name ?? "挑選主題路線")
                                    .font(MistType.body.weight(.semibold))
                                    .lineLimit(1)
                                Image(systemName: "chevron.right")
                                    .font(MistType.caption)
                            }
                            .foregroundStyle(palette.accent)
                        }
                        .accessibilityIdentifier("explore_open_themed_routes_button")
                    }
                }

                // Nearest Locked Landmarks Quick Guidance (M5)
                if !viewModel.cachedNearestLockedLandmarks.isEmpty {
                    Divider()

                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("附近未解鎖古蹟")
                            .font(MistType.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.secondaryText)

                        ForEach(viewModel.cachedNearestLockedLandmarks) { match in
                            Button {
                                MistTheme.Haptics.lightTap()
                                dismiss()
                                viewModel.flyToLandmark(match.landmark)
                            } label: {
                                HStack(spacing: Space.s) {
                                    Image(systemName: "safari")
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.accent)
                                    Text(match.landmark.name)
                                        .font(MistType.body)
                                        .foregroundStyle(palette.primaryText)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(match.cardinalDirection)方 · \(CoordinateConverter.formatDistance(match.distanceMeters))")
                                        .font(MistType.caption.monospacedDigit())
                                        .foregroundStyle(palette.accent)
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(match.landmark.name)，位於\(match.cardinalDirection)方，距離 \(CoordinateConverter.formatDistance(match.distanceMeters))，點擊飛往定位")
                        }
                    }
                }

                // Upcoming Medals Strip inside sheet (clean, unobtrusive)
                if !viewModel.topUpcomingMedals.isEmpty {
                    Divider()

                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("即將達成成就")
                            .font(MistType.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.secondaryText)

                        ForEach(viewModel.topUpcomingMedals) { item in
                            Button {
                                viewModel.selectedTab = .achievements
                            } label: {
                                HStack(spacing: Space.s) {
                                    Text(item.medal.title)
                                        .font(MistType.body)
                                        .foregroundStyle(palette.primaryText)
                                        .lineLimit(1)
                                    GeometryReader { proxy in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(palette.mistVeil.opacity(0.32))
                                            Capsule()
                                                .fill(palette.accent)
                                                .frame(width: max(4, proxy.size.width * item.progressFraction))
                                        }
                                    }
                                    .frame(height: 4)
                                    Text(item.currentValueText)
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.secondaryText)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(Space.l)
        }
        .background(palette.backgroundMid.ignoresSafeArea())
    }
}

// MARK: - Virtual Route Picker Sheet

private struct VirtualRoutePickerSheet: View {
    @Environment(\.mistPalette) private var palette
    let routes: [VirtualRoute]
    let selectedRouteID: String?
    let isFreeRoamActive: Bool
    let onSelectRoute: (VirtualRoute) -> Void
    let onSelectFreeRoam: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.m) {
                    ForEach(routes) { route in
                        let isSelected = (selectedRouteID == route.id && !isFreeRoamActive)
                        Button {
                            onSelectRoute(route)
                        } label: {
                            VStack(alignment: .leading, spacing: Space.s) {
                                HStack {
                                    Text("\(route.region) · \(CoordinateConverter.formatDistance(route.totalDistanceMeters)) · 約 \(route.estimatedDurationMinutes) 分")
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.secondaryText)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(MistType.caption)
                                            .fontWeight(.bold)
                                            .foregroundStyle(palette.accent)
                                    }
                                }

                                Text(route.name)
                                    .font(MistType.title)
                                    .foregroundStyle(palette.primaryText)

                                Text(route.subtitle)
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.accent)

                                Text(route.description)
                                    .font(MistType.body)
                                    .foregroundStyle(palette.secondaryText)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(Space.l)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .fill(palette.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent : palette.subtleBorder.opacity(0.35),
                                        lineWidth: isSelected ? 1.2 : 0.5
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        onSelectFreeRoam()
                    } label: {
                        HStack(spacing: Space.m) {
                            Image(systemName: "safari")
                                .font(MistType.title)
                                .foregroundStyle(palette.accent)
                            VStack(alignment: .leading, spacing: Space.xs) {
                                Text("自由漫步模式")
                                    .font(MistType.headline)
                                    .foregroundStyle(palette.primaryText)
                                Text("從目前位置自由航向出發，隨興消除四周未知迷霧。")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.secondaryText)
                            }
                            Spacer()
                            if isFreeRoamActive {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(palette.accent)
                            }
                        }
                        .padding(Space.l)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .fill(palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .strokeBorder(
                                    isFreeRoamActive ? palette.accent : palette.subtleBorder.opacity(0.35),
                                    lineWidth: isFreeRoamActive ? 1.2 : 0.5
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(Space.l)
            }
            .background(palette.backgroundMid.ignoresSafeArea())
            .navigationTitle("選擇虛擬巡禮路線")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("關閉") { dismiss() }
                        .foregroundStyle(palette.accent)
                }
            }
        }
    }
}
