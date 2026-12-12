import MistCore
import SwiftUI

/// 真實步行主題路線挑選與跟走頁（重用 `VirtualRouteCatalog.all` 5 條歷史路線，可在 GPS 模式下直接地圖預覽跟走而不切至虛擬模式）
public struct ThemedRoutesSheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    let routes: [VirtualRoute]
    let progress: ExplorerProgress
    let activeGuidedRouteID: String?
    let onStartGuidedRoute: (VirtualRoute) -> Void
    let onFlyToStart: (VirtualRoute) -> Void
    let onClearGuidedRoute: () -> Void

    public init(
        routes: [VirtualRoute] = VirtualRouteCatalog.all,
        progress: ExplorerProgress,
        activeGuidedRouteID: String?,
        onStartGuidedRoute: @escaping (VirtualRoute) -> Void,
        onFlyToStart: @escaping (VirtualRoute) -> Void,
        onClearGuidedRoute: @escaping () -> Void
    ) {
        self.routes = routes
        self.progress = progress
        self.activeGuidedRouteID = activeGuidedRouteID
        self.onStartGuidedRoute = onStartGuidedRoute
        self.onFlyToStart = onFlyToStart
        self.onClearGuidedRoute = onClearGuidedRoute
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: Space.l) {
                        Text(L10n.tr("選擇一條歷史主題散步路線，在地圖上疊加虛線導引，出門真實步行即可依序撥開迷霧並解鎖沿途古蹟（不會切換至虛擬漫步）。", lang: lang))
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                            .lineSpacing(4)

                        if activeGuidedRouteID != nil {
                            Button {
                                MistTheme.Haptics.lightTap()
                                onClearGuidedRoute()
                            } label: {
                                HStack(spacing: Space.s) {
                                    Image(systemName: "xmark.circle")
                                    Text(L10n.tr("結束目前地圖路線導引", lang: lang))
                                        .font(MistType.caption.weight(.semibold))
                                }
                                .foregroundStyle(palette.sealColor)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, Space.m)
                                .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.sealColor.opacity(0.10)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("themed_routes_clear_button")
                        }

                        VStack(spacing: Space.m) {
                            ForEach(routes) { route in
                                routeCard(route)
                            }
                        }
                    }
                    .padding(.horizontal, Space.l)
                    .padding(.top, Space.m)
                    .padding(.bottom, Space.xl)
                }
            }
            .navigationTitle(L10n.tr("主題散步路線", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("完成", lang: lang)) { dismiss() }
                        .foregroundStyle(palette.accent)
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("themed_routes_done_button")
                }
            }
        }
    }

    private func routeCard(_ route: VirtualRoute) -> some View {
        let routeProgress = route.progress(in: progress)
        let isActive = route.id == activeGuidedRouteID

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                Text(route.localizedThemeTag(for: lang))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, Space.s)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accent.opacity(0.12)))

                Text(route.localizedDifficultyLabel(for: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)

                Text(L10n.fmt("· 約 %d 分鐘", lang: lang, route.estimatedMinutes))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)

                Spacer()

                if routeProgress.isCompleted {
                    HStack(spacing: Space.xs) {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 6, height: 6)
                        Text(L10n.tr("已完成", lang: lang))
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.primaryText)
                    }
                } else if isActive {
                    Text(L10n.tr("跟走中", lang: lang))
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                }
            }

            VStack(alignment: .leading, spacing: Space.xs) {
                Text(route.localizedName(for: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)

                Text(route.localizedDescription(for: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                    .lineSpacing(3.5)
            }

            VStack(alignment: .leading, spacing: Space.xs) {
                HStack {
                    Text(L10n.tr("沿途古蹟進度", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                    Spacer()
                    Text(L10n.fmt("%d / %d 座", lang: lang, routeProgress.unlockedCount, routeProgress.totalCount))
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.accent)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.mistVeil)
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(routeProgress.unlockedCount > 0 ? 6 : 0, proxy.size.width * routeProgress.completionFraction))
                    }
                }
                .frame(height: 5)
            }

            Divider().overlay(palette.subtleBorder)

            HStack(spacing: Space.s) {
                Button {
                    MistTheme.Haptics.mediumImpact()
                    onStartGuidedRoute(route)
                    dismiss()
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: isActive ? "checkmark.circle.fill" : "figure.walk")
                        Text(L10n.tr(isActive ? "檢視導引路線" : "地圖路線跟走", lang: lang))
                    }
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.accent))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("themed_route_start_\(route.id)")

                Button {
                    MistTheme.Haptics.lightTap()
                    onFlyToStart(route)
                    dismiss()
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "mappin.and.ellipse")
                        Text(L10n.tr("飛往起點", lang: lang))
                    }
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.elevatedSurface))
                    .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("themed_route_fly_\(route.id)")
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(isActive ? palette.accent : palette.subtleBorder, lineWidth: isActive ? 1.2 : 0.5)
        )
    }
}
