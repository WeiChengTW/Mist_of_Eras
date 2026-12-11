import MistCore
import SwiftUI

/// 全球／各洲／各國家與地區探索統計視圖（完全適配深淺色與 6 套成套主題）
public struct RegionStatsView: View {
    @Environment(\.mistPalette) private var palette

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let onSelectCountry: ((String) -> Void)?

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        onSelectCountry: ((String) -> Void)? = nil
    ) {
        self.progress = progress
        self.landmarks = landmarks
        self.onSelectCountry = onSelectCountry
    }

    private var report: RegionExplorationReport {
        RegionExplorationSummary.summarize(progress: progress, landmarks: landmarks)
    }

    private var maxVisitDepth: VisitDepthLevel {
        VisitDepthLevel(visitCount: max(1, progress.maxVisitCount))
    }

    public var body: some View {
        let currentReport = report
        VStack(spacing: 18) {
            globalOverviewCard(currentReport.global)

            VStack(alignment: .leading, spacing: 11) {
                sectionHeader(title: "各洲探索分佈", icon: "globe.asia.australia.fill")

                VStack(spacing: 10) {
                    ForEach(currentReport.continents) { stat in
                        RegionStatCard(stat: stat, isInteractive: false, onTap: nil)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 11) {
                sectionHeader(title: "國家與地區統計", icon: "flag.fill")

                VStack(spacing: 10) {
                    ForEach(currentReport.countries) { stat in
                        RegionStatCard(
                            stat: stat,
                            isInteractive: onSelectCountry != nil,
                            onTap: {
                                MistTheme.Haptics.lightTap()
                                onSelectCountry?(stat.name)
                            }
                        )
                    }
                }
            }
        }
    }

    private func globalOverviewCard(_ global: RegionExplorationStat) -> some View {
        ZStack(alignment: .trailing) {
            CompassRoseView(
                primaryColor: palette.accent,
                secondaryColor: palette.accentDeep,
                showsCardinalLabels: true,
                opacity: palette.isDark ? 0.14 : 0.11
            )
            .frame(width: 132, height: 132)
            .offset(x: 18, y: 12)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    EraPillBadge(title: "全球製圖總覽", color: palette.accent, icon: "globe")
                    Spacer()
                    if progress.maxVisitCount > 0 {
                        EraPillBadge(
                            title: "最高深度：\(maxVisitDepth.displayName) (\(progress.maxVisitCount)次)",
                            color: palette.secondaryAccent,
                            icon: "flame.fill"
                        )
                    }
                }

                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("已消除迷霧面積")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                        Text(formatArea(global.exploredAreaSquareMeters))
                            .font(MistTheme.metric(24, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 3) {
                        Text("探索格數")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.secondaryText)
                        Text("\(global.exploredCellCount) 格")
                            .font(MistTheme.metric(20, weight: .bold))
                            .foregroundStyle(palette.accent)
                    }
                }

                Divider().overlay(palette.border.opacity(0.24))

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("全球陸地占比")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.mutedText)
                        Text(formatWorldPercent(global.exploredPercentage))
                            .font(MistTheme.mono(12.5, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("世界遺跡收集")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.mutedText)
                        Text("\(global.unlockedLandmarkCount) / \(global.totalLandmarkCount) 座")
                            .font(MistTheme.metric(13.5, weight: .bold))
                            .foregroundStyle(palette.secondaryAccent)
                    }
                }
            }
            .padding(18)
        }
        .cartographyGlass(cornerRadius: 20, borderOpacity: 0.40)
    }

    private func sectionHeader(title: String, icon: String) -> some View {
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

    private func formatArea(_ area: Double) -> String {
        if area >= 1_000_000 {
            return String(format: "%.2f km²", area / 1_000_000.0)
        } else if area >= 10_000 {
            return String(format: "%.1fK m²", area / 1_000.0)
        } else {
            return String(format: "%.0f m²", area)
        }
    }

    private func formatWorldPercent(_ pct: Double) -> String {
        if pct <= 0 {
            return "0.000000%"
        } else if pct < 0.0001 {
            return String(format: "%.7f%%", pct)
        } else if pct < 0.01 {
            return String(format: "%.5f%%", pct)
        } else {
            return String(format: "%.3f%%", pct)
        }
    }
}

private struct RegionStatCard: View {
    @Environment(\.mistPalette) private var palette

    let stat: RegionExplorationStat
    let isInteractive: Bool
    let onTap: (() -> Void)?

    private var hasProgress: Bool {
        stat.exploredCellCount > 0 || stat.unlockedLandmarkCount > 0
    }

    var body: some View {
        let cardContent = VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(stat.name)
                            .font(MistTheme.serifTitle(16, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                        if let parent = stat.parentName, stat.scope == .country {
                            Text(parent)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.mutedText)
                        }
                    }

                    Text(
                        stat.exploredCellCount > 0
                            ? "已探索 \(stat.exploredCellCount) 格 · \(formatArea(stat.exploredAreaSquareMeters))"
                            : "尚未踏足此區域迷霧"
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(hasProgress ? palette.secondaryText : palette.mutedText)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(stat.unlockedLandmarkCount) / \(stat.totalLandmarkCount) 座")
                        .font(MistTheme.metric(13.5, weight: .bold))
                        .foregroundStyle(stat.unlockedLandmarkCount > 0 ? palette.accent : palette.mutedText)
                    Text(formatRegionPercent(stat.exploredPercentage))
                        .font(MistTheme.mono(10.5))
                        .foregroundStyle(palette.accent.opacity(0.88))
                }

                if isInteractive {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accent.opacity(0.8))
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.mistVeil.opacity(0.36))
                    Capsule()
                        .fill(hasProgress ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.mistVeil.opacity(0.4)))
                        .frame(width: max(hasProgress ? 6 : 0, proxy.size.width * stat.landmarkUnlockRatio))
                }
            }
            .frame(height: 5)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.surface.opacity(hasProgress ? 1.0 : (palette.isDark ? 0.68 : 0.90)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    hasProgress ? palette.border.opacity(0.42) : palette.subtleBorder.opacity(0.40),
                    lineWidth: 1
                )
        )

        if isInteractive, let onTap {
            Button(action: onTap) { cardContent }
                .buttonStyle(.plain)
        } else {
            cardContent
        }
    }

    private func formatArea(_ area: Double) -> String {
        if area >= 1_000_000 {
            return String(format: "%.2f km²", area / 1_000_000.0)
        } else if area >= 10_000 {
            return String(format: "%.1fK m²", area / 1_000.0)
        } else {
            return String(format: "%.0f m²", area)
        }
    }

    private func formatRegionPercent(_ pct: Double) -> String {
        if pct <= 0 {
            return "0.000%"
        } else if pct < 0.001 {
            return String(format: "%.5f%%", pct)
        } else {
            return String(format: "%.3f%%", pct)
        }
    }
}
