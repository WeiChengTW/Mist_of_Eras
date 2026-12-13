import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 主探索地圖頁（克制博物館 · 地圖優先設計：地圖露出 ≥ 70%，畫面僅保留頂部狀態膠囊、右側單一工具列、底部主按鈕＋上拉詳細面板）
public struct ExploreView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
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
            return era.displayName(for: lang)
        }
        if viewModel.isEraserMode {
            return L10n.fmt("橡皮擦 · %dm", lang: lang, Int(viewModel.eraserRadiusMeters))
        }
        if viewModel.selectedHistoricalMapLayer != .modern {
            return viewModel.selectedHistoricalMapLayer.displayName(for: lang)
        }
        if viewModel.isSimulationModeEnabled && viewModel.locationService.trackingMode == .virtual {
            if viewModel.locationService.isJoystickActive {
                return L10n.tr("搖桿漫遊", lang: lang)
            }
            return L10n.tr(viewModel.locationService.selectedRoute.region, lang: lang)
        }
        if !viewModel.isAutoExplorationEnabled {
            return L10n.tr("已暫停記錄", lang: lang)
        }
        return L10n.tr("即時探索", lang: lang)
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
                landmarkDensity: viewModel.landmarkDisplayDensity,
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
                flights: viewModel.progress.flights,
                initialRegion: viewModel.lastMapRegion,
                onRegionDidChange: { region in
                    viewModel.lastMapRegion = region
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

                // 3. Bottom primary Start/Pause CTA + Details sheet trigger (or Eraser / Simulation Joystick Deck)
                if viewModel.isEraserMode {
                    eraserBottomBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if viewModel.isSimulationModeEnabled {
                    simulationBottomDeck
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
            .animation(.snappy(duration: 0.24), value: viewModel.isSimulationModeEnabled)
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
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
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
                    if viewModel.isSimulationModeEnabled {
                        viewModel.switchSimulationToJoystick()
                        viewModel.isRoutePickerPresented = false
                    } else {
                        viewModel.startFreeRoam()
                    }
                }
            )
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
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

                            if viewModel.isSimulationModeEnabled {
                                Text(L10n.tr("模擬沙盒", lang: lang))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(palette.accent.opacity(0.14)))
                                    .accessibilityIdentifier("explore_sandbox_badge")
                            } else if !viewModel.isAutoExplorationEnabled {
                                Text(L10n.tr("已暫停", lang: lang))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.mutedText)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(palette.elevatedSurface))
                                    .accessibilityIdentifier("explore_paused_badge")
                            }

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
            .accessibilityLabel(L10n.fmt("切換時代篩選，目前為%@", lang: lang, activeRegionSummary))
            .accessibilityIdentifier("explore_era_scrubber_button")

            Spacer(minLength: Space.xs)

            Menu {
                Button {
                    viewModel.isThemedRoutesPresented = true
                } label: {
                    Label(L10n.fmt("主題散步路線（%d 條）", lang: lang, VirtualRouteCatalog.all.count), systemImage: "figure.walk")
                }

                Button {
                    viewModel.isFlightLogPresented = true
                } label: {
                    Label(L10n.fmt("飛行大圓航線（%d 趟）", lang: lang, viewModel.progress.flights.count), systemImage: "airplane")
                }

                Button {
                    viewModel.isFootprintPosterPresented = true
                } label: {
                    Label(L10n.tr("生成 9:16 典藏足跡海報", lang: lang), systemImage: "photo.artframe")
                }

                Divider()

                Menu {
                    ForEach(LandmarkDisplayDensity.allCases) { density in
                        Button {
                            viewModel.setLandmarkDisplayDensity(density)
                        } label: {
                            Label(
                                L10n.tr(density.displayName, lang: lang),
                                systemImage: viewModel.landmarkDisplayDensity == density ? "checkmark" : "mappin.and.ellipse"
                            )
                        }
                    }
                } label: {
                    Label(L10n.fmt("景點密度：%@", lang: lang, L10n.tr(viewModel.landmarkDisplayDensity.displayName, lang: lang)), systemImage: "mappin.and.ellipse")
                }

                Button {
                    viewModel.setFogEdgeStyle(viewModel.fogEdgeStyle == .stippledDotMatrix ? .softFeathered : .stippledDotMatrix)
                } label: {
                    Label(L10n.fmt("迷霧筆觸：%@", lang: lang, viewModel.fogEdgeStyle.displayName(for: lang)), systemImage: "circle.grid.3x3")
                }

                Button {
                    viewModel.showsVisitDepthHeat.toggle()
                } label: {
                    Label(
                        viewModel.showsVisitDepthHeat ? L10n.tr("隱藏道路重訪熱度", lang: lang) : L10n.tr("顯示道路重訪熱度", lang: lang),
                        systemImage: "flame"
                    )
                }

                Divider()

                Button {
                    viewModel.selectedTab = .settings
                } label: {
                    Label(L10n.tr("前往設定分頁", lang: lang), systemImage: "gearshape")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.tr("更多探索選項", lang: lang))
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

            Text(L10n.tr("精確位置已關閉，建議開啟以準確消霧與解鎖古蹟", lang: lang))
                .font(MistType.caption)
                .foregroundStyle(palette.primaryText)
                .lineLimit(2)

            Spacer(minLength: Space.xs)

            Button(L10n.tr("前往設定", lang: lang)) {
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

            Text(L10n.tr("系統已省電暫停定位，移動後將自動恢復記錄", lang: lang))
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
                    eraScrubberChip(title: L10n.tr("全部年代", lang: lang), isSelected: viewModel.selectedEraFilter == nil) {
                        viewModel.selectEraFilter(nil)
                    }
                    ForEach(HistoricalEra.allCases.sorted(by: { $0.chronologicalOrder < $1.chronologicalOrder })) { era in
                        eraScrubberChip(title: era.shortTitle(for: lang), isSelected: viewModel.selectedEraFilter == era) {
                            viewModel.selectEraFilter(era)
                        }
                    }
                }
            }

            if let selectedEra = viewModel.selectedEraFilter {
                Divider()
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("\(selectedEra.displayName(for: lang)) · \(selectedEra.timeSpanDescription(for: lang))")
                        .font(MistType.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.primaryText)
                    Text(selectedEra.eraGuideSummary(for: lang))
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
            .accessibilityLabel(L10n.fmt("切換地圖樣式，目前為%@", lang: lang, L10n.tr(effectiveMapStyle.displayName, lang: lang)))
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
            .accessibilityLabel(L10n.tr(viewModel.isEraserMode ? "關閉迷霧橡皮擦" : "開啟迷霧橡皮擦", lang: lang))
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
            .accessibilityLabel(L10n.tr("回到目前位置", lang: lang))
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

    // MARK: - 3. Minimal Bottom Floating Details Pill (Real Exploration Auto-Records by Default)

    private var bottomActionRow: some View {
        HStack(spacing: Space.s) {
            if !viewModel.isAutoExplorationEnabled {
                Button {
                    MistTheme.Haptics.lightTap()
                    viewModel.selectedTab = .settings
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "pause.circle")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(L10n.tr("探索已暫停 · 前往設定開啟", lang: lang))
                            .font(MistType.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.s + 2)
                    .cartographyGlass(cornerRadius: Radius.control)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("explore_paused_resume_hint_button")
            }

            Spacer(minLength: Space.xs)

            Button {
                MistTheme.Haptics.lightTap()
                isDetailSheetPresented = true
            } label: {
                HStack(spacing: Space.xs) {
                    Image(systemName: "slider.horizontal.below.rectangle")
                        .font(MistType.body)
                    Text(L10n.tr("詳細", lang: lang))
                        .font(MistType.body)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.primaryText)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s + 2)
                .cartographyGlass(cornerRadius: Radius.control)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("展開探索詳細設定", lang: lang))
            .accessibilityIdentifier("explore_details_sheet_button")
        }
    }

    private var primaryActionTitle: String {
        switch viewModel.locationService.trackingStatus {
        case .active: return L10n.tr("暫停探索", lang: lang)
        case .paused: return L10n.tr("繼續探索", lang: lang)
        case .completed: return L10n.tr("重新巡禮", lang: lang)
        case .idle: return L10n.tr("開始探索", lang: lang)
        }
    }

    // MARK: - Simulation Mode Joystick & Speed Deck (Visible Only When Enabled in Settings)

    private var simulationBottomDeck: some View {
        Group {
            if viewModel.locationService.isJoystickActive {
                HStack(alignment: .bottom, spacing: Space.m) {
                    VirtualJoystickView(
                        dialDiameter: 112,
                        isCruiseLocked: $viewModel.isVirtualCruiseLocked
                    ) { heading, throttle in
                        viewModel.updateVirtualJoystick(headingDegrees: heading, throttle: throttle)
                    }

                    virtualSpeedControlCard(isJoystickMode: true)
                }
            } else {
                VStack(spacing: Space.s) {
                    virtualSpeedControlCard(isJoystickMode: false)

                    HStack(spacing: Space.s) {
                        Button {
                            viewModel.toggleExploration()
                        } label: {
                            HStack(spacing: Space.xs) {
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
                                Text(L10n.tr("詳細", lang: lang))
                                    .font(MistType.body)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.primaryText)
                            .padding(.horizontal, Space.l)
                            .padding(.vertical, Space.m)
                            .cartographyGlass(cornerRadius: Radius.control)
                        }
                        .accessibilityLabel(L10n.tr("展開探索詳細設定", lang: lang))
                        .accessibilityIdentifier("explore_details_sheet_button")
                    }
                }
            }
        }
        .accessibilityIdentifier("simulation_control_deck")
    }

    private func virtualSpeedControlCard(isJoystickMode: Bool) -> some View {
        let currentKmh = viewModel.locationService.virtualTargetSpeedKmh
        let matchedPreset = viewModel.activeVirtualSpeedPreset

        return VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Text("\(Int(currentKmh.rounded())) km/h")
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.accent)
                    if let preset = matchedPreset {
                        Text("· \(L10n.tr(preset.displayName, lang: lang))")
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: Space.xs)

                if isJoystickMode {
                    Button {
                        MistTheme.Haptics.lightTap()
                        viewModel.isRoutePickerPresented = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "signpost.right")
                                .font(.caption2.weight(.semibold))
                            Text(L10n.tr("路線", lang: lang))
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(palette.primaryText)
                        .padding(.horizontal, Space.s)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.elevatedSurface.opacity(0.85)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("切換為沿固定路線自動模擬", lang: lang))
                    .accessibilityIdentifier("simulation_switch_route_button")

                    Button {
                        MistTheme.Haptics.lightTap()
                        isDetailSheetPresented = true
                    } label: {
                        Image(systemName: "slider.horizontal.below.rectangle")
                            .font(MistType.caption)
                            .foregroundStyle(palette.primaryText)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(palette.elevatedSurface.opacity(0.85)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("展開探索詳細設定", lang: lang))
                    .accessibilityIdentifier("explore_details_sheet_button")
                } else {
                    Button {
                        MistTheme.Haptics.lightTap()
                        viewModel.isRoutePickerPresented = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "signpost.right")
                                .font(.caption2.weight(.semibold))
                            Text(L10n.tr(viewModel.locationService.selectedRoute.name, lang: lang))
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.primaryText)
                        .padding(.horizontal, Space.s)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.elevatedSurface.opacity(0.85)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("explore_route_picker_button")

                    Button {
                        viewModel.switchSimulationToJoystick()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "gamecontroller.fill")
                                .font(.caption2.weight(.semibold))
                            Text(L10n.tr("搖桿", lang: lang))
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, Space.s)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.accent))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("切換回虛擬搖桿自由操控", lang: lang))
                    .accessibilityIdentifier("simulation_switch_joystick_button")
                }
            }

            // 5 Quick Speed Presets (4 / 9 / 20 / 60 / 120 km/h)
            HStack(spacing: Space.xs) {
                ForEach(VirtualSpeedPreset.allCases) { preset in
                    let isSelected = matchedPreset == preset
                    Button {
                        viewModel.selectVirtualSpeedPreset(preset)
                    } label: {
                        VStack(spacing: 1) {
                            Text(L10n.tr(preset.displayName, lang: lang))
                                .font(.caption2.weight(isSelected ? .semibold : .regular))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text("\(Int(preset.kilometersPerHour))")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? palette.accent : palette.elevatedSurface.opacity(0.75))
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.fmt("設定模擬速度為%@，時速 %d 公里", lang: lang, L10n.tr(preset.displayName, lang: lang), Int(preset.kilometersPerHour)))
                    .accessibilityIdentifier("virtual_speed_preset_\(preset.rawValue)")
                }
            }

            // Smooth 1...120 km/h Fine Speed Slider
            Slider(
                value: Binding(
                    get: { viewModel.locationService.virtualTargetSpeedKmh },
                    set: { viewModel.setVirtualTargetSpeed(kmh: $0) }
                ),
                in: 1.0...120.0,
                step: 1.0
            )
            .tint(palette.accent)
            .accessibilityLabel(L10n.tr("調整模擬移動速度", lang: lang))
            .accessibilityIdentifier("virtual_speed_slider")
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity)
        .cartographyGlass(cornerRadius: Radius.card)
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
                        Text(L10n.tr("復原", lang: lang))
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
                    Text(L10n.tr("完成", lang: lang))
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
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss
    let onOpenRoutePicker: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                // Key Metrics & Telemetry Row (Visible at .height(120) peek detent)
                HStack(spacing: Space.m) {
                    AnimatedMetricItem(icon: "aqi.medium", value: viewModel.formattedExploredArea, label: L10n.tr("消除面積", lang: lang))
                    AnimatedMetricItem(icon: "figure.walk", value: viewModel.formattedTotalDistance, label: L10n.tr("累計里程", lang: lang))
                    AnimatedMetricItem(icon: "mountain.2", value: viewModel.formattedAltitude, label: L10n.tr("目前海拔", lang: lang))
                    AnimatedMetricItem(icon: "arrow.up.right", value: viewModel.formattedElevationGain, label: L10n.tr("累計爬升", lang: lang))
                }

                Divider()

                // Tracking Mode & Map Display Controls
                VStack(alignment: .leading, spacing: Space.m) {
                    if viewModel.isSimulationModeEnabled {
                        VStack(alignment: .leading, spacing: Space.s) {
                            HStack {
                                HStack(spacing: Space.xs) {
                                    Image(systemName: "gamecontroller.fill")
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.accent)
                                    Text(L10n.tr("模擬探索沙盒已開啟", lang: lang))
                                        .font(MistType.body.weight(.semibold))
                                        .foregroundStyle(palette.primaryText)
                                }
                                Spacer()
                                Button(L10n.tr("關閉模擬", lang: lang)) {
                                    viewModel.setSimulationModeEnabled(false)
                                }
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.sealColor)
                                .accessibilityIdentifier("detail_disable_simulation_button")
                            }

                            HStack(spacing: Space.s) {
                                Button {
                                    viewModel.switchSimulationToJoystick()
                                    dismiss()
                                } label: {
                                    Text(L10n.tr("虛擬搖桿操控", lang: lang))
                                        .font(MistType.caption.weight(.semibold))
                                        .foregroundStyle(viewModel.locationService.isJoystickActive ? palette.accentForeground : palette.secondaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, Space.s)
                                        .background(
                                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                                .fill(viewModel.locationService.isJoystickActive ? palette.accent : palette.elevatedSurface)
                                        )
                                }
                                .buttonStyle(.plain)

                                Button(action: onOpenRoutePicker) {
                                    Text(L10n.tr("固定路線自動走", lang: lang))
                                        .font(MistType.caption.weight(.semibold))
                                        .foregroundStyle(!viewModel.locationService.isJoystickActive ? palette.accentForeground : palette.secondaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, Space.s)
                                        .background(
                                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                                .fill(!viewModel.locationService.isJoystickActive ? palette.accent : palette.elevatedSurface)
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("explore_route_picker_button")
                            }
                        }

                        Divider()
                    }

                    // Smart Zoom-Level Landmark Density Switcher
                    VStack(alignment: .leading, spacing: Space.s) {
                        HStack {
                            Text(L10n.tr("地圖景點顯示密度", lang: lang))
                                .font(MistType.body)
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Text(L10n.tr(viewModel.landmarkDisplayDensity.displayName, lang: lang))
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                        }

                        HStack(spacing: Space.xs) {
                            ForEach(LandmarkDisplayDensity.allCases) { density in
                                let isSelected = viewModel.landmarkDisplayDensity == density
                                Button {
                                    viewModel.setLandmarkDisplayDensity(density)
                                } label: {
                                    Text(densityShortLabel(density))
                                        .font(MistType.caption.weight(isSelected ? .semibold : .regular))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, Space.s)
                                        .background(
                                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                                .fill(isSelected ? palette.accent : palette.elevatedSurface)
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(L10n.fmt("切換景點顯示密度：%@", lang: lang, L10n.tr(density.displayName, lang: lang)))
                                .accessibilityIdentifier("landmark_density_\(density.rawValue)")
                            }
                        }

                        Text(L10n.tr(viewModel.landmarkDisplayDensity.subtitle, lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Divider()

                    // Power Profile Quick Picker
                    HStack {
                        Text(L10n.tr("定位省電精度", lang: lang))
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                        Spacer()
                        Menu {
                            ForEach(TrackingPowerProfile.allCases) { profile in
                                Button {
                                    viewModel.setPowerProfile(profile)
                                } label: {
                                    Label(
                                        "\(profile.displayName(for: lang))（\(profile.batteryHint(for: lang))）",
                                        systemImage: viewModel.powerProfile == profile ? "checkmark" : profile.symbolName
                                    )
                                }
                            }
                        } label: {
                            HStack(spacing: Space.xs) {
                                Text(viewModel.powerProfile.displayName(for: lang))
                                    .font(MistType.body)
                                    .fontWeight(.semibold)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(MistType.caption)
                            }
                            .foregroundStyle(palette.accent)
                        }
                        .accessibilityLabel(L10n.fmt("切換定位省電精度，目前為%@", lang: lang, viewModel.powerProfile.displayName(for: lang)))
                        .accessibilityIdentifier("explore_power_profile_picker")
                    }
                    if viewModel.geofenceManager.isGeofencingEnabled && !viewModel.geofenceManager.hasAlwaysAuthorization {
                        Divider()
                        HStack(spacing: Space.s) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(MistType.caption)
                                .foregroundStyle(palette.accent)
                            Text(L10n.tr("古蹟圍欄需「永遠允許」定位權限", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Button(L10n.tr("前往設定", lang: lang)) {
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
                            Text(L10n.tr("百年古地圖疊圖", lang: lang))
                                .font(MistType.body)
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Text(viewModel.selectedHistoricalMapLayer.displayName(for: lang))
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
                                            Text(layer.yearTag(for: lang))
                                                .font(MistType.caption.weight(.semibold))
                                                .foregroundStyle(isSelected ? palette.accentForeground.opacity(0.85) : palette.accent)
                                            Text(layer.displayName(for: lang))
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
                                    .accessibilityLabel(L10n.fmt("切換古地圖圖層：%@", lang: lang, layer.displayName(for: lang)))
                                    .accessibilityIdentifier("historical_map_\(layer.rawValue)")
                                }
                            }
                        }

                        if viewModel.selectedHistoricalMapLayer != .modern {
                            Text(viewModel.selectedHistoricalMapLayer.subtitle(for: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)

                            HStack(spacing: Space.s) {
                                Text(L10n.tr("疊圖透明度", lang: lang))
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
                                .accessibilityLabel(L10n.tr("調整古地圖疊圖透明度", lang: lang))
                                .accessibilityIdentifier("historical_map_opacity_slider")
                                Text("\(Int((viewModel.historicalMapOpacity * 100).rounded()))%")
                                    .font(MistType.caption.monospacedDigit())
                                    .foregroundStyle(palette.primaryText)
                                    .frame(width: 40, alignment: .trailing)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.fmt("圖資來源：%@", lang: lang, viewModel.selectedHistoricalMapLayer.attributionText(for: lang)))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                if let reminder = viewModel.selectedHistoricalMapLayer.licenseReminder(for: lang) {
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
                        Text(L10n.tr("真實步行主題路線", lang: lang))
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
                                Text(viewModel.activeGuidedRoute.map { L10n.tr($0.name, lang: lang) } ?? L10n.tr("挑選主題路線", lang: lang))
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
                        Text(L10n.tr("附近未解鎖古蹟", lang: lang))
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
                                    Text(match.landmark.localizedName(for: lang))
                                        .font(MistType.body)
                                        .foregroundStyle(palette.primaryText)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(L10n.tr(match.cardinalDirection, lang: lang)) · \(CoordinateConverter.formatDistance(match.distanceMeters))")
                                        .font(MistType.caption.monospacedDigit())
                                        .foregroundStyle(palette.accent)
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.fmt("%1$@，位於%2$@方，距離 %3$@，點擊飛往定位", lang: lang, match.landmark.localizedName(for: lang), L10n.tr(match.cardinalDirection, lang: lang), CoordinateConverter.formatDistance(match.distanceMeters)))
                        }
                    }
                }

                // Upcoming Medals Strip inside sheet (clean, unobtrusive)
                if !viewModel.topUpcomingMedals.isEmpty {
                    Divider()

                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(L10n.tr("即將達成成就", lang: lang))
                            .font(MistType.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.secondaryText)

                        ForEach(viewModel.topUpcomingMedals) { item in
                            Button {
                                viewModel.selectedTab = .achievements
                            } label: {
                                HStack(spacing: Space.s) {
                                    Text(item.medal.localizedTitle(for: lang))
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

    private func densityShortLabel(_ density: LandmarkDisplayDensity) -> String {
        switch density {
        case .smart: return L10n.tr("智慧分級", lang: lang)
        case .featuredAndUnlockedOnly: return L10n.tr("精選與已解鎖", lang: lang)
        case .allClustered: return L10n.tr("全部聚合", lang: lang)
        }
    }
}

// MARK: - Virtual Route Picker Sheet

private struct VirtualRoutePickerSheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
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
                                    Text("\(L10n.tr(route.region, lang: lang)) · \(CoordinateConverter.formatDistance(route.totalDistanceMeters)) · \(L10n.fmt("約 %d 分", lang: lang, route.estimatedDurationMinutes))")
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

                                Text(L10n.tr(route.name, lang: lang))
                                    .font(MistType.title)
                                    .foregroundStyle(palette.primaryText)

                                Text(L10n.tr(route.subtitle, lang: lang))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.accent)

                                Text(L10n.tr(route.description, lang: lang))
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
                                Text(L10n.tr("自由漫步模式", lang: lang))
                                    .font(MistType.headline)
                                    .foregroundStyle(palette.primaryText)
                                Text(L10n.tr("從目前位置自由航向出發，隨興消除四周未知迷霧。", lang: lang))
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
            .navigationTitle(L10n.tr("選擇虛擬巡禮路線", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("關閉", lang: lang)) { dismiss() }
                        .foregroundStyle(palette.accent)
                }
            }
        }
    }
}
