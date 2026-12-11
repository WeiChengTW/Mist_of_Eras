import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 主探索地圖頁：全螢幕多主題迷霧地圖 + 頂部浮動玻璃 HUD（含成就快覽與主題切換）+ 省電精度與探索控制面板
public struct ExploreView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @State private var showResetAlert: Bool = false

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    private var activePreviewRoute: VirtualRoute? {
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

    public var body: some View {
        ZStack {
            // Full-screen interactive Fog of War Map synchronized with ThemePalette & Dark/Light mode
            ExplorationMapView(
                exploredTiles: viewModel.exploredTiles,
                exploredCells: viewModel.progress.exploredCells,
                showsVisitDepthHeat: viewModel.showsVisitDepthHeat,
                routePoints: viewModel.progress.routeHistory,
                landmarks: viewModel.landmarks,
                unlockedLandmarkIDs: viewModel.unlockedLandmarkIDs,
                playerCoordinate: viewModel.locationService.currentCoordinate,
                playerHeadingDegrees: viewModel.locationService.headingDegrees,
                previewRoute: activePreviewRoute,
                isFollowingUser: $viewModel.isFollowingUser,
                cameraCommand: $viewModel.cameraCommand,
                mapStyle: effectiveMapStyle,
                fogColor: palette.mapFogUIColor,
                trailColor: palette.mapTrailUIColor,
                visitHeatTintColor: palette.mapHeatTintUIColor,
                accentColor: palette.mapAccentUIColor,
                themePalette: palette.isDark ? .archivalDark : .archivalLight,
                onSelectLandmark: { landmark in
                    MistTheme.Haptics.lightTap()
                    viewModel.openLandmarkStory(landmark)
                }
            )
            .ignoresSafeArea()

            // Floating HUD + Controls overlay
            VStack(spacing: 10) {
                topHudCard
                Spacer(minLength: 6)
                HStack(alignment: .bottom) {
                    Spacer()
                    floatingMapTools
                }
                bottomControlDeck
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 90)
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
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .alert("重設探索進度？", isPresented: $showResetAlert) {
            Button("取消", role: .cancel) {}
            Button("全部清除", role: .destructive) {
                viewModel.resetAllProgress()
            }
        } message: {
            Text("將會清除所有已消除的迷霧格點、探索軌跡、解鎖遺跡、獎章與獎狀，且無法復原。")
        }
    }

    // MARK: - Top Floating Glass HUD

    private var topHudCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                CompassRoseView(
                    primaryColor: palette.accent,
                    secondaryColor: palette.accentDeep,
                    isAnimated: viewModel.locationService.isTrackingActive
                )
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text("時代迷霧")
                        .font(MistTheme.serifTitle(16.5, weight: .bold))
                        .foregroundStyle(palette.primaryText)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusIndicatorColor)
                            .frame(width: 6.5, height: 6.5)
                        Text(statusSubtitleText)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                // Nearest locked landmark distance chip
                if let nearest = viewModel.nearestLockedLandmarkInfo {
                    Button {
                        viewModel.flyToLandmark(nearest.landmark)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkle.magnifyingglass")
                                .font(.system(size: 10, weight: .bold))
                            Text(CoordinateConverter.formatDistance(nearest.distanceMeters))
                                .font(MistTheme.metric(11, weight: .semibold))
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(palette.accent.opacity(palette.isDark ? 0.16 : 0.12)))
                        .overlay(Capsule().strokeBorder(palette.accent.opacity(0.42), lineWidth: 1))
                    }
                }

                // Theme Studio quick palette button
                Button {
                    MistTheme.Haptics.lightTap()
                    viewModel.isThemeStudioPresented = true
                } label: {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(palette.surface))
                        .overlay(Circle().strokeBorder(palette.border.opacity(0.48), lineWidth: 1))
                }
                .accessibilityIdentifier("explore_theme_studio_button")

                // Data Management / Import-Export / Power Settings shortcut button
                Button {
                    MistTheme.Haptics.lightTap()
                    viewModel.isDataManagementPresented = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(palette.surface))
                        .overlay(Circle().strokeBorder(palette.border.opacity(0.42), lineWidth: 1))
                }
                .accessibilityIdentifier("explore_data_settings_button")

                // Quick Actions Menu
                Menu {
                    Button {
                        viewModel.isThemeStudioPresented = true
                    } label: {
                        Label("外觀與主題工坊（\(viewModel.themePreset.displayName)）", systemImage: "paintpalette")
                    }

                    Button {
                        viewModel.toggleQuickDarkLight()
                    } label: {
                        Label(
                            palette.isDark ? "切換為淺色版模式" : "切換為深色版模式",
                            systemImage: palette.isDark ? "sun.max.fill" : "moon.stars.fill"
                        )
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
                            systemImage: viewModel.showsVisitDepthHeat ? "flame.fill" : "flame"
                        )
                    }

                    Button {
                        viewModel.isDataManagementPresented = true
                    } label: {
                        Label("設定、GPX 匯入與本機備份", systemImage: "externaldrive.fill")
                    }

                    Divider()

                    Button(role: .destructive) {
                        showResetAlert = true
                    } label: {
                        Label("重設所有探索與迷霧", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.system(size: 21))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(palette.accent)
                }
                .accessibilityIdentifier("explore_tools_menu")
            }

            Divider()
                .overlay(palette.border.opacity(0.26))

            // 4-column animated HUD metrics
            HStack(spacing: 8) {
                AnimatedMetricItem(
                    icon: "aqi.medium",
                    value: viewModel.formattedExploredArea,
                    label: "消除迷霧",
                    accent: palette.accent
                )
                AnimatedMetricItem(
                    icon: "chart.pie.fill",
                    value: viewModel.formattedExploredPercentage,
                    label: "探索進度",
                    accent: palette.secondaryAccent
                )
                AnimatedMetricItem(
                    icon: "figure.walk",
                    value: viewModel.formattedTotalDistance,
                    label: "累計里程",
                    accent: palette.accent
                )
                AnimatedMetricItem(
                    icon: "building.columns.fill",
                    value: viewModel.formattedLandmarkRatio,
                    label: "解鎖遺跡",
                    accent: palette.sealColor
                )
            }

            if viewModel.locationService.isTrackingActive || viewModel.locationService.sessionDistanceMeters > 0 {
                liveSessionRibbon
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if !viewModel.topUpcomingMedals.isEmpty {
                upcomingMedalsStrip
            }

            if let errorMsg = viewModel.locationService.lastErrorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(palette.sealColor)
                    Text(errorMsg)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10).fill(palette.sealColor.opacity(0.18)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .cartographyGlass(cornerRadius: 22, borderOpacity: 0.38)
        .animation(.snappy(duration: 0.28), value: viewModel.locationService.isTrackingActive)
        .animation(.snappy(duration: 0.28), value: viewModel.isUpcomingMedalsExpanded)
    }

    // MARK: - Collapsible Upcoming Achievements Strip

    private var upcomingMedalsStrip: some View {
        VStack(spacing: 7) {
            Button {
                MistTheme.Haptics.lightTap()
                withAnimation(.snappy(duration: 0.25)) {
                    viewModel.isUpcomingMedalsExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "medal.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text("即將達成成就")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accent)
                    if !viewModel.isUpcomingMedalsExpanded, let top = viewModel.topUpcomingMedals.first {
                        Text("· \(top.medal.title) \(Int((top.progressFraction * 100).rounded()))%")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: viewModel.isUpcomingMedalsExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.mutedText)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hud_upcoming_medals_toggle")

            if viewModel.isUpcomingMedalsExpanded {
                VStack(spacing: 6) {
                    ForEach(viewModel.topUpcomingMedals) { item in
                        Button {
                            MistTheme.Haptics.lightTap()
                            viewModel.selectedTab = .achievements
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: item.medal.iconName)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                                    .frame(width: 20)

                                Text(item.medal.title)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)

                                GeometryReader { proxy in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(palette.mistVeil.opacity(0.4))
                                        Capsule()
                                            .fill(palette.accentButtonGradient)
                                            .frame(width: max(4, proxy.size.width * item.progressFraction))
                                    }
                                }
                                .frame(height: 5)

                                Text(item.currentValueText)
                                    .font(MistTheme.metric(10.5, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 1)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.surface.opacity(palette.isDark ? 0.72 : 0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.border.opacity(0.24), lineWidth: 1)
        )
    }

    private var liveSessionRibbon: some View {
        VStack(spacing: 5) {
            HStack(spacing: 12) {
                Label("配速 \(viewModel.locationService.formattedPace)", systemImage: "speedometer")
                Label("本次 \(viewModel.locationService.formattedSessionDistance)", systemImage: "flag.checkered")
                Spacer()
                if viewModel.locationService.trackingMode == .virtual,
                   viewModel.locationService.virtualSnapshot.mode == .guidedRoute {
                    Text("\(Int((viewModel.locationService.virtualSnapshot.routeProgress * 100).rounded()))%")
                        .foregroundStyle(palette.accent)
                }
            }
            .font(MistTheme.metric(11, weight: .semibold))
            .foregroundStyle(palette.secondaryText)

            if viewModel.locationService.trackingMode == .virtual,
               viewModel.locationService.virtualSnapshot.mode == .guidedRoute {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.mistVeil.opacity(0.35))
                        Capsule()
                            .fill(palette.accentButtonGradient)
                            .frame(width: max(6, proxy.size.width * viewModel.locationService.virtualSnapshot.routeProgress))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.top, 1)
    }

    private var statusIndicatorColor: Color {
        switch viewModel.locationService.trackingStatus {
        case .active: return palette.secondaryAccent
        case .paused: return palette.accent
        case .completed: return palette.accentBright
        case .idle: return palette.mutedText
        }
    }

    private var statusSubtitleText: String {
        let modeText = viewModel.locationService.trackingMode.displayName
        switch viewModel.locationService.trackingStatus {
        case .active:
            if viewModel.locationService.trackingMode == .virtual {
                return "\(modeText) · \(Int(viewModel.locationService.speedMultiplier))x 巡禮中"
            }
            return "\(modeText) · \(viewModel.powerProfile.displayName)"
        case .paused:
            return "\(modeText) · 已暫停"
        case .completed:
            return "路線巡禮已完成"
        case .idle:
            return "\(modeText) · \(viewModel.powerProfile.displayName)"
        }
    }

    // MARK: - Right-Side Floating Map Controls

    private var floatingMapTools: some View {
        VStack(spacing: 8) {
            // Quick Light/Dark Toggle pill
            Button {
                viewModel.toggleQuickDarkLight()
            } label: {
                Image(systemName: palette.isDark ? "sun.max.fill" : "moon.stars.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .frame(width: 44, height: 44)
                    .cartographyGlass(cornerRadius: 14, borderOpacity: 0.36, shadowRadius: 10)
            }
            .accessibilityIdentifier("explore_quick_appearance_button")

            Button {
                viewModel.cycleMapStyle()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: mapStyleIcon)
                        .font(.system(size: 15, weight: .semibold))
                    Text(shortMapStyleLabel)
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(palette.primaryText)
                .frame(width: 44, height: 44)
                .cartographyGlass(cornerRadius: 14, borderOpacity: 0.34, shadowRadius: 10)
            }
            .accessibilityIdentifier("explore_map_style_button")

            if viewModel.locationService.trackingMode == .virtual {
                Button {
                    viewModel.fitActiveRoute()
                } label: {
                    Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 44, height: 44)
                        .cartographyGlass(cornerRadius: 14, borderOpacity: 0.34, shadowRadius: 10)
                }
                .accessibilityIdentifier("explore_fit_route_button")
            }

            Button {
                viewModel.recenterOnPlayer()
            } label: {
                Image(systemName: viewModel.isFollowingUser ? "location.fill" : "location")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(viewModel.isFollowingUser ? palette.secondaryAccent : palette.primaryText)
                    .frame(width: 44, height: 44)
                    .cartographyGlass(cornerRadius: 14, borderOpacity: viewModel.isFollowingUser ? 0.55 : 0.34, shadowRadius: 10)
            }
            .accessibilityIdentifier("explore_recenter_button")
        }
    }

    private var mapStyleIcon: String {
        switch effectiveMapStyle {
        case .darkMuted: return "moon.stars.fill"
        case .lightMuted: return "map"
        case .standard: return "map.fill"
        case .satelliteHybrid: return "globe.asia.australia.fill"
        }
    }

    private var shortMapStyleLabel: String {
        switch effectiveMapStyle {
        case .darkMuted: return "夜霧"
        case .lightMuted: return "羊皮"
        case .standard: return "標準"
        case .satelliteHybrid: return "衛星"
        }
    }

    // MARK: - Bottom Exploration Control Deck

    private var bottomControlDeck: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(TrackingMode.allCases) { mode in
                        let selected = viewModel.locationService.trackingMode == mode
                        Button {
                            viewModel.setTrackingMode(mode)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: mode == .virtual ? "figure.walk.motion" : "location.north.circle.fill")
                                    .font(.system(size: 11, weight: .bold))
                                Text(mode.displayName)
                                    .font(.system(size: 12, weight: .bold))
                            }
                            .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6.5)
                            .background(
                                Capsule()
                                    .fill(selected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(Color.clear))
                            )
                        }
                        .accessibilityIdentifier("mode_\(mode.rawValue)")
                    }
                }
                .padding(3)
                .background(Capsule().fill(palette.surface))
                .overlay(Capsule().strokeBorder(palette.border.opacity(0.30), lineWidth: 1))

                Spacer(minLength: 4)

                if viewModel.locationService.trackingMode == .virtual {
                    HStack(spacing: 4) {
                        ForEach([1.0, 5.0, 10.0], id: \.self) { speed in
                            let isCurrent = abs(viewModel.locationService.speedMultiplier - speed) < 0.1
                            Button {
                                viewModel.setSpeedMultiplier(speed)
                            } label: {
                                Text("\(Int(speed))x")
                                    .font(MistTheme.metric(11.5, weight: .bold))
                                    .foregroundStyle(isCurrent ? palette.accentForeground : palette.accent)
                                    .padding(.horizontal, 8.5)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule()
                                            .fill(isCurrent ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.surface))
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(palette.border.opacity(isCurrent ? 0 : 0.38), lineWidth: 1)
                                    )
                            }
                            .accessibilityIdentifier("speed_\(Int(speed))x")
                        }
                    }
                } else {
                    powerProfileQuickPill
                }
            }

            if viewModel.locationService.trackingMode == .virtual {
                HStack(spacing: 8) {
                    powerProfileQuickPill
                    Text(viewModel.powerProfile.batteryHint)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.mutedText)
                        .lineLimit(1)
                    Spacer()
                }
            }

            HStack(spacing: 10) {
                if viewModel.locationService.trackingMode == .virtual {
                    Button {
                        MistTheme.Haptics.lightTap()
                        viewModel.isRoutePickerPresented = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "signpost.right.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("巡禮路線")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(palette.mutedText)
                                Text(viewModel.locationService.virtualSnapshot.routeName ?? viewModel.locationService.selectedRoute.name)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 2)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.accent)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border.opacity(0.32), lineWidth: 1))
                    }
                    .accessibilityIdentifier("explore_route_picker_button")
                }

                Button {
                    viewModel.toggleExploration()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: viewModel.locationService.isTrackingActive ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text(primaryActionTitle)
                            .font(.system(size: 14.5, weight: .bold))
                    }
                    .foregroundStyle(viewModel.locationService.isTrackingActive ? Color.white : palette.accentForeground)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 13.5)
                    .frame(maxWidth: viewModel.locationService.trackingMode == .gps ? .infinity : nil)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(
                                viewModel.locationService.isTrackingActive
                                    ? AnyShapeStyle(palette.sealGradient)
                                    : AnyShapeStyle(palette.accentButtonGradient)
                            )
                    )
                    .shadow(
                        color: (viewModel.locationService.isTrackingActive ? palette.sealColor : palette.accent).opacity(0.34),
                        radius: 10,
                        y: 4
                    )
                }
                .accessibilityIdentifier("explore_start_pause_button")
            }
        }
        .padding(12)
        .cartographyGlass(cornerRadius: 22, borderOpacity: 0.40)
    }

    private var powerProfileQuickPill: some View {
        Menu {
            ForEach(TrackingPowerProfile.allCases) { profile in
                Button {
                    viewModel.setPowerProfile(profile)
                } label: {
                    Label(
                        "\(profile.displayName)（\(profile.batteryHint)）",
                        systemImage: viewModel.powerProfile == profile ? "checkmark.circle.fill" : profile.symbolName
                    )
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: viewModel.powerProfile.symbolName)
                    .font(.system(size: 11, weight: .bold))
                Text(viewModel.powerProfile.displayName)
                    .font(.system(size: 11.5, weight: .bold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
            }
            .foregroundStyle(palette.secondaryAccent)
            .padding(.horizontal, 9.5)
            .padding(.vertical, 5.5)
            .background(Capsule().fill(palette.secondaryAccent.opacity(palette.isDark ? 0.16 : 0.12)))
            .overlay(Capsule().strokeBorder(palette.secondaryAccent.opacity(0.42), lineWidth: 1))
        }
        .accessibilityIdentifier("explore_power_profile_picker")
    }

    private var primaryActionTitle: String {
        switch viewModel.locationService.trackingStatus {
        case .active: return "暫停探索"
        case .paused: return "繼續探索"
        case .completed: return "重新巡禮"
        case .idle: return "開始探索"
        }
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
            ZStack {
                palette.backgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(routes) { route in
                            let isSelected = (selectedRouteID == route.id && !isFreeRoamActive)
                            Button {
                                onSelectRoute(route)
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        EraPillBadge(title: route.region, color: palette.accent, icon: "mappin.and.ellipse")
                                        Text(CoordinateConverter.formatDistance(route.totalDistanceMeters))
                                            .font(MistTheme.metric(12, weight: .semibold))
                                            .foregroundStyle(palette.secondaryText)
                                        Text("· 約 \(route.estimatedDurationMinutes) 分鐘")
                                            .font(.system(size: 12))
                                            .foregroundStyle(palette.mutedText)
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(palette.secondaryAccent)
                                        }
                                    }

                                    Text(route.name)
                                        .font(MistTheme.serifTitle(17, weight: .bold))
                                        .foregroundStyle(palette.primaryText)

                                    Text(route.subtitle)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(palette.accent)

                                    Text(route.description)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(palette.secondaryText)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(palette.surface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? palette.secondaryAccent : palette.border.opacity(0.32),
                                            lineWidth: isSelected ? 1.8 : 1
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            onSelectFreeRoam()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "safari.fill")
                                    .font(.system(size: 24))
                                    .foregroundStyle(palette.accent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("自由漫步模式")
                                        .font(MistTheme.serifTitle(16.5, weight: .bold))
                                        .foregroundStyle(palette.primaryText)
                                    Text("從目前位置自由航向出發，隨興消除四周未知迷霧。")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(palette.secondaryText)
                                }
                                Spacer()
                                if isFreeRoamActive {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(palette.secondaryAccent)
                                }
                            }
                            .padding(16)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(palette.elevatedSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(
                                        isFreeRoamActive ? palette.secondaryAccent : palette.border.opacity(0.34),
                                        lineWidth: 1.2
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                }
            }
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
