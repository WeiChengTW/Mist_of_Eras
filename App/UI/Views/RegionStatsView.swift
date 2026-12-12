import MistCore
import SwiftUI

/// 探索數據與歷史統計總覽（克制博物館：單層卡片＋Divider 分隔、單一強調色、無千分位逗號年份、Dynamic Type）
public struct RegionStatsView: View {
    @Environment(\.mistPalette) private var palette

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let hotspots: [RevisitHotspot]
    let cachedRegionReport: RegionExplorationReport?
    let cachedEraCoverage: EraCoverageReport?
    let cachedTimeline: HistoricalTimelineSummary?
    let onSelectCountry: ((String) -> Void)?
    let onSelectLandmark: ((HistoricalLandmark) -> Void)?
    let onFlyToCoordinate: ((GeoCoordinate) -> Void)?

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        hotspots: [RevisitHotspot] = [],
        regionReport: RegionExplorationReport? = nil,
        eraCoverage: EraCoverageReport? = nil,
        timeline: HistoricalTimelineSummary? = nil,
        onSelectCountry: ((String) -> Void)? = nil,
        onSelectLandmark: ((HistoricalLandmark) -> Void)? = nil,
        onFlyToCoordinate: ((GeoCoordinate) -> Void)? = nil
    ) {
        self.progress = progress
        self.landmarks = landmarks
        self.hotspots = hotspots
        self.cachedRegionReport = regionReport
        self.cachedEraCoverage = eraCoverage
        self.cachedTimeline = timeline
        self.onSelectCountry = onSelectCountry
        self.onSelectLandmark = onSelectLandmark
        self.onFlyToCoordinate = onFlyToCoordinate
    }

    private var report: RegionExplorationReport {
        cachedRegionReport ?? RegionExplorationSummary.summarize(progress: progress, landmarks: landmarks)
    }

    private var eraCoverage: EraCoverageReport {
        cachedEraCoverage ?? RegionExplorationSummary.summarizeEraCoverage(progress: progress, landmarks: landmarks)
    }

    private var timeline: HistoricalTimelineSummary {
        cachedTimeline ?? HistoricalTimelineSummary.build(from: progress, landmarks: landmarks)
    }

    private var maxVisitDepth: VisitDepthLevel {
        VisitDepthLevel(visitCount: max(1, progress.maxVisitCount))
    }

    public var body: some View {
        let currentReport = report
        let currentEraCoverage = eraCoverage
        let currentTimeline = timeline

        VStack(alignment: .leading, spacing: Space.xl) {
            globalOverviewCard(currentReport.global)
            historicalTimelineSection(currentTimeline)
            eraCoverageSection(currentEraCoverage)

            if !hotspots.isEmpty {
                revisitHotspotsSection
            }

            if !currentReport.cities.isEmpty {
                regionListSection(title: "縣市古蹟進度", stats: Array(currentReport.cities.prefix(8)), interactive: false)
            }

            regionListSection(title: "各洲探索分佈", stats: currentReport.continents, interactive: false)
            regionListSection(title: "國家與地區統計", stats: currentReport.countries, interactive: onSelectCountry != nil)
        }
    }

    private func globalOverviewCard(_ global: RegionExplorationStat) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text("全球探索總覽")
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                if progress.maxVisitCount > 0 {
                    Text("\(maxVisitDepth.displayName) · \(progress.maxVisitCount)次")
                        .font(MistType.caption)
                        .foregroundStyle(palette.accent)
                }
            }

            HStack(spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("已消除面積")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    Text(formatArea(global.exploredAreaSquareMeters))
                        .font(MistType.metric)
                        .foregroundStyle(palette.primaryText)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Space.xs) {
                    Text("探索格數")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    Text("\(global.exploredCellCount) 格")
                        .font(MistType.metric)
                        .foregroundStyle(palette.accent)
                }
            }

            Divider()

            HStack(spacing: Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("累計爬升")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                    Text("+\(Int(progress.totalElevationGainMeters.rounded())) m")
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.primaryText)
                }
                Spacer()
                VStack(alignment: .center, spacing: 2) {
                    Text("全球陸地占比")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                    Text(formatWorldPercent(global.exploredPercentage))
                        .font(MistType.mono)
                        .foregroundStyle(palette.primaryText)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("古蹟收集")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                    Text("\(global.unlockedLandmarkCount) / \(global.totalLandmarkCount)")
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    private func historicalTimelineSection(_ summary: HistoricalTimelineSummary) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("個人歷史時間軸")
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                Text(summary.spanDescription)
                    .font(MistType.editorialNumber)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)

                if summary.nodes.isEmpty {
                    Text("解鎖歷史古蹟後，系統會依興建年代由古至今為你繪製文明時間軸。")
                        .font(MistType.body)
                        .foregroundStyle(palette.mutedText)
                } else {
                    Divider()
                    VStack(spacing: 0) {
                        ForEach(Array(summary.nodes.prefix(8).enumerated()), id: \.element.id) { idx, node in
                            Button {
                                MistTheme.Haptics.lightTap()
                                onSelectLandmark?(node.landmark)
                            } label: {
                                HStack(alignment: .top, spacing: Space.m) {
                                    VStack(spacing: 0) {
                                        Circle()
                                            .fill(palette.accent)
                                            .frame(width: 8, height: 8)
                                        if idx < min(summary.nodes.count, 8) - 1 {
                                            Rectangle()
                                                .fill(palette.subtleBorder)
                                                .frame(width: 1)
                                                .frame(maxHeight: .infinity)
                                        }
                                    }
                                    .frame(width: 10)
                                    .padding(.top, 5)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: Space.xs) {
                                            Text(node.yearNumeric < 0 ? "西元前 \(String(abs(node.yearNumeric))) 年" : "\(String(node.yearNumeric)) 年")
                                                .font(MistType.editorialNumber)
                                                .fontWeight(.semibold)
                                                .foregroundStyle(palette.accent)
                                            Text("· \(node.landmark.era.shortTitle)")
                                                .font(MistType.caption)
                                                .foregroundStyle(palette.mutedText)
                                            Spacer()
                                            Text("造訪 \(node.visitCount) 次")
                                                .font(MistType.caption)
                                                .foregroundStyle(palette.secondaryText)
                                        }
                                        Text(node.landmark.name)
                                            .font(MistType.body)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.primaryText)
                                            .lineLimit(1)

                                        if let worldParallel = node.worldParallel, !worldParallel.isEmpty {
                                            HStack(alignment: .top, spacing: Space.xs) {
                                                Image(systemName: "globe.asia.australia")
                                                    .font(MistType.caption)
                                                    .foregroundStyle(palette.mutedText)
                                                Text("同時期世界：\(worldParallel)")
                                                    .font(MistType.caption)
                                                    .foregroundStyle(palette.secondaryText)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                            .padding(.top, 1)
                                        }
                                    }
                                    .padding(.bottom, idx < min(summary.nodes.count, 8) - 1 ? Space.m : 0)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
        .accessibilityIdentifier("stats_historical_timeline")
    }

    private func eraCoverageSection(_ coverage: EraCoverageReport) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text("時代覆蓋率")
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text("\(coverage.totalVisitedCount) / \(coverage.totalLandmarkCount)")
                    .font(MistType.metricCompact)
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            VStack(spacing: Space.m) {
                ForEach(coverage.items) { item in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        HStack {
                            Text(item.era.displayName)
                                .font(MistType.body)
                                .foregroundStyle(palette.primaryText)
                            Spacer()
                            Text("\(item.visitedCount) / \(item.totalCount)（\(item.percentageText)）")
                                .font(MistType.caption.monospacedDigit())
                                .foregroundStyle(item.visitedCount > 0 ? palette.accent : palette.mutedText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }

                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.mistVeil)
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: max(item.visitedCount > 0 ? 6 : 0, proxy.size.width * item.coverageRatio))
                            }
                        }
                        .frame(height: 4)
                    }
                }
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
        .accessibilityIdentifier("stats_era_coverage")
    }

    private var revisitHotspotsSection: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("常去地點回訪排行")
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            VStack(spacing: 0) {
                ForEach(Array(hotspots.enumerated()), id: \.element.id) { index, hotspot in
                    Button {
                        MistTheme.Haptics.lightTap()
                        onFlyToCoordinate?(hotspot.coordinate)
                    } label: {
                        HStack(spacing: Space.m) {
                            Text("#\(index + 1)")
                                .font(MistType.metricCompact)
                                .foregroundStyle(index == 0 ? palette.accent : palette.mutedText)
                                .frame(width: 28, alignment: .leading)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(hotspot.title)
                                    .font(MistType.body)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Text(hotspot.subtitle)
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                    .lineLimit(1)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(hotspot.totalVisitCount) 次")
                                    .font(MistType.metricCompact)
                                    .foregroundStyle(palette.accent)
                                Text(hotspot.depthLevel.displayName)
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.secondaryText)
                            }
                        }
                        .padding(.vertical, Space.m)
                    }
                    .buttonStyle(.plain)

                    if index < hotspots.count - 1 {
                        Divider()
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
        .accessibilityIdentifier("stats_revisit_hotspots")
    }

    private func regionListSection(title: String, stats: [RegionExplorationStat], interactive: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text(title)
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            VStack(spacing: 0) {
                ForEach(Array(stats.enumerated()), id: \.element.id) { index, stat in
                    let hasProgress = stat.exploredCellCount > 0 || stat.unlockedLandmarkCount > 0
                    let row = VStack(alignment: .leading, spacing: Space.s) {
                        HStack(spacing: Space.s) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: Space.xs) {
                                    Text(stat.name)
                                        .font(MistType.body)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.primaryText)
                                    if let parent = stat.parentName, (stat.scope == .country || stat.scope == .city) {
                                        Text(parent)
                                            .font(MistType.caption)
                                            .foregroundStyle(palette.mutedText)
                                    }
                                }
                                Text(
                                    stat.exploredCellCount > 0
                                        ? "已探索 \(stat.exploredCellCount) 格 · \(formatArea(stat.exploredAreaSquareMeters))"
                                        : "尚未踏足"
                                )
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                            }

                            Spacer()

                            Text("\(stat.unlockedLandmarkCount) / \(stat.totalLandmarkCount)")
                                .font(MistType.metricCompact)
                                .foregroundStyle(stat.unlockedLandmarkCount > 0 ? palette.accent : palette.mutedText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            if interactive {
                                Image(systemName: "chevron.right")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                            }
                        }

                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.mistVeil)
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: max(hasProgress ? 6 : 0, proxy.size.width * stat.landmarkUnlockRatio))
                            }
                        }
                        .frame(height: 4)
                    }
                    .padding(.vertical, Space.m)

                    if interactive {
                        Button {
                            MistTheme.Haptics.lightTap()
                            onSelectCountry?(stat.name)
                        } label: { row }
                        .buttonStyle(.plain)
                    } else {
                        row
                    }

                    if index < stats.count - 1 {
                        Divider()
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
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
