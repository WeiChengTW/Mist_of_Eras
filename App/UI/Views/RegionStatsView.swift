import MistCore
import SwiftUI

/// 探索數據與歷史統計總覽：全球概覽、個人歷史時間軸、時代覆蓋率、常去熱點排行、縣市古蹟與洲別/國家統計
public struct RegionStatsView: View {
    @Environment(\.mistPalette) private var palette

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let hotspots: [RevisitHotspot]
    let onSelectCountry: ((String) -> Void)?
    let onSelectLandmark: ((HistoricalLandmark) -> Void)?
    let onFlyToCoordinate: ((GeoCoordinate) -> Void)?

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        hotspots: [RevisitHotspot] = [],
        onSelectCountry: ((String) -> Void)? = nil,
        onSelectLandmark: ((HistoricalLandmark) -> Void)? = nil,
        onFlyToCoordinate: ((GeoCoordinate) -> Void)? = nil
    ) {
        self.progress = progress
        self.landmarks = landmarks
        self.hotspots = hotspots
        self.onSelectCountry = onSelectCountry
        self.onSelectLandmark = onSelectLandmark
        self.onFlyToCoordinate = onFlyToCoordinate
    }

    private var report: RegionExplorationReport {
        RegionExplorationSummary.summarize(progress: progress, landmarks: landmarks)
    }

    private var eraCoverage: EraCoverageReport {
        RegionExplorationSummary.summarizeEraCoverage(progress: progress, landmarks: landmarks)
    }

    private var timeline: HistoricalTimelineSummary {
        HistoricalTimelineSummary.build(from: progress, landmarks: landmarks)
    }

    private var maxVisitDepth: VisitDepthLevel {
        VisitDepthLevel(visitCount: max(1, progress.maxVisitCount))
    }

    public var body: some View {
        let currentReport = report
        let currentEraCoverage = eraCoverage
        let currentTimeline = timeline

        VStack(spacing: 20) {
            globalOverviewCard(currentReport.global)

            // 1. Personal Historical Timeline
            historicalTimelineSection(currentTimeline)

            // 2. Era Coverage Matrix
            eraCoverageSection(currentEraCoverage)

            // 3. Top Revisited Hotspots
            if !hotspots.isEmpty {
                revisitHotspotsSection
            }

            // 4. City-level Heritage Progress
            if !currentReport.cities.isEmpty {
                VStack(alignment: .leading, spacing: 11) {
                    sectionHeader(title: "縣市古蹟探索進度（前 8 區）", icon: "building.2.fill")
                    VStack(spacing: 9) {
                        ForEach(currentReport.cities.prefix(8)) { cityStat in
                            RegionStatCard(stat: cityStat, isInteractive: false, onTap: nil)
                        }
                    }
                }
            }

            // 5. Continents Section
            VStack(alignment: .leading, spacing: 11) {
                sectionHeader(title: "各洲探索分佈", icon: "globe.asia.australia.fill")

                VStack(spacing: 10) {
                    ForEach(currentReport.continents) { stat in
                        RegionStatCard(stat: stat, isInteractive: false, onTap: nil)
                    }
                }
            }

            // 6. Countries Section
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

    // MARK: - Global Overview Card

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

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("累計爬升")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.mutedText)
                        Text("+\(Int(progress.totalElevationGainMeters.rounded())) m")
                            .font(MistTheme.metric(13, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                    }

                    Spacer()

                    VStack(alignment: .center, spacing: 2) {
                        Text("全球陸地占比")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.mutedText)
                        Text(formatWorldPercent(global.exploredPercentage))
                            .font(MistTheme.mono(11.5, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("古蹟收集")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.mutedText)
                        Text("\(global.unlockedLandmarkCount) / \(global.totalLandmarkCount)")
                            .font(MistTheme.metric(13.5, weight: .bold))
                            .foregroundStyle(palette.secondaryAccent)
                    }
                }
            }
            .padding(18)
        }
        .cartographyGlass(cornerRadius: 20, borderOpacity: 0.40)
    }

    // MARK: - Personal Historical Timeline

    private func historicalTimelineSection(_ summary: HistoricalTimelineSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(title: "個人歷史時間軸", icon: "clock.arrow.circlepath")

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "hourglass.bottomhalf.filled")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text(summary.spanDescription)
                        .font(MistTheme.serifTitle(15, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                }

                if summary.nodes.isEmpty {
                    Text("解鎖歷史古蹟後，系統會依建城與興建年代由古至今為你繪製專屬的文明時間軸。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.mutedText)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(summary.nodes.prefix(8).enumerated()), id: \.element.id) { idx, node in
                            let eraColor = MistTheme.color(forHex: node.landmark.era.accentHex)
                            Button {
                                MistTheme.Haptics.lightTap()
                                onSelectLandmark?(node.landmark)
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(spacing: 0) {
                                        Circle()
                                            .fill(eraColor)
                                            .frame(width: 11, height: 11)
                                            .overlay(Circle().strokeBorder(palette.surface, lineWidth: 2))
                                        if idx < min(summary.nodes.count, 8) - 1 {
                                            Rectangle()
                                                .fill(palette.border.opacity(0.38))
                                                .frame(width: 2, height: 34)
                                        }
                                    }
                                    .padding(.top, 4)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(node.yearNumeric < 0 ? "西元前 \(abs(node.yearNumeric))" : "\(node.yearNumeric) 年")
                                                .font(MistTheme.metric(12.5, weight: .bold))
                                                .foregroundStyle(eraColor)
                                            Text("· \(node.landmark.era.shortTitle)")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(palette.mutedText)
                                            Spacer()
                                            Text("造訪 \(node.visitCount) 次")
                                                .font(MistTheme.metric(10.5, weight: .semibold))
                                                .foregroundStyle(palette.accent)
                                        }
                                        Text(node.landmark.name)
                                            .font(MistTheme.serifTitle(14.5, weight: .bold))
                                            .foregroundStyle(palette.primaryText)
                                            .lineLimit(1)
                                    }
                                    .padding(.bottom, idx < min(summary.nodes.count, 8) - 1 ? 10 : 2)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border.opacity(0.36), lineWidth: 1))
        }
        .accessibilityIdentifier("stats_historical_timeline")
    }

    // MARK: - Era Coverage Section

    private func eraCoverageSection(_ coverage: EraCoverageReport) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                sectionHeader(title: "時代覆蓋率", icon: "chart.bar.doc.horizontal.fill")
                Text("\(coverage.totalVisitedCount)/\(coverage.totalLandmarkCount)")
                    .font(MistTheme.metric(12.5, weight: .bold))
                    .foregroundStyle(palette.accent)
            }

            VStack(spacing: 10) {
                ForEach(coverage.items) { item in
                    let eraColor = MistTheme.color(forHex: item.era.accentHex)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: item.era.symbolName)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(eraColor)
                            Text(item.era.displayName)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                            Spacer()
                            Text("\(item.visitedCount) / \(item.totalCount)（\(item.percentageText)）")
                                .font(MistTheme.metric(12, weight: .semibold))
                                .foregroundStyle(item.visitedCount > 0 ? eraColor : palette.mutedText)
                        }

                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.mistVeil.opacity(0.35))
                                Capsule()
                                    .fill(eraColor)
                                    .frame(width: max(item.visitedCount > 0 ? 8 : 0, proxy.size.width * item.coverageRatio))
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
            .padding(15)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border.opacity(0.32), lineWidth: 1))
        }
        .accessibilityIdentifier("stats_era_coverage")
    }

    // MARK: - Top Revisited Hotspots

    private var revisitHotspotsSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionHeader(title: "常去歷史地點回訪排行", icon: "flame.fill")

            VStack(spacing: 9) {
                ForEach(Array(hotspots.enumerated()), id: \.element.id) { index, hotspot in
                    Button {
                        MistTheme.Haptics.lightTap()
                        onFlyToCoordinate?(hotspot.coordinate)
                    } label: {
                        HStack(spacing: 12) {
                            Text("#\(index + 1)")
                                .font(MistTheme.metric(13, weight: .black))
                                .foregroundStyle(index == 0 ? palette.accentForeground : palette.accent)
                                .frame(width: 30, height: 30)
                                .background(
                                    Circle().fill(
                                        index == 0
                                            ? AnyShapeStyle(palette.accentButtonGradient)
                                            : AnyShapeStyle(palette.elevatedSurface)
                                    )
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(hotspot.title)
                                    .font(MistTheme.serifTitle(15, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Text(hotspot.subtitle)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.mutedText)
                                    .lineLimit(1)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(hotspot.totalVisitCount) 次")
                                    .font(MistTheme.metric(14, weight: .bold))
                                    .foregroundStyle(palette.accent)
                                Text(hotspot.depthLevel.displayName)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(palette.secondaryAccent)
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(palette.border.opacity(0.30), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .accessibilityIdentifier("stats_revisit_hotspots")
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
                            .font(MistTheme.serifTitle(15.5, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                        if let parent = stat.parentName, (stat.scope == .country || stat.scope == .city) {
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
