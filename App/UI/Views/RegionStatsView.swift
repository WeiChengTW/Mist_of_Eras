import MistCore
import SwiftUI

/// 探索數據與歷史統計總覽（克制博物館：單層卡片＋Divider 分隔、單一強調色、無千分位逗號年份、Dynamic Type）
public struct RegionStatsView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @State private var showAll = false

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

        // 預設只顯示有資料的區塊與列；「顯示全部」才列出空白項目
        let cities = Array(currentReport.cities.filter { showAll || $0.hasProgress }.prefix(8))
        let continents = currentReport.continents.filter { showAll || $0.hasProgress }
        let countries = currentReport.countries.filter { showAll || $0.hasProgress }
        let hasHidden = currentTimeline.nodes.isEmpty
            || currentEraCoverage.items.contains { $0.visitedCount == 0 }
            || currentReport.cities.contains { !$0.hasProgress }
            || currentReport.continents.contains { !$0.hasProgress }
            || currentReport.countries.contains { !$0.hasProgress }

        VStack(alignment: .leading, spacing: Space.xl) {
            globalOverviewCard(currentReport.global)

            if showAll || !currentTimeline.nodes.isEmpty {
                historicalTimelineSection(currentTimeline)
            }
            if showAll || currentEraCoverage.totalVisitedCount > 0 {
                eraCoverageSection(currentEraCoverage)
            }

            if !hotspots.isEmpty {
                revisitHotspotsSection
            }

            if !cities.isEmpty {
                regionListSection(title: L10n.tr("縣市古蹟進度", lang: lang), stats: cities, interactive: false)
            }
            if !continents.isEmpty {
                regionListSection(title: L10n.tr("各洲探索分佈", lang: lang), stats: continents, interactive: false)
            }
            if !countries.isEmpty {
                regionListSection(title: L10n.tr("國家與地區統計", lang: lang), stats: countries, interactive: onSelectCountry != nil)
            }

            if hasHidden {
                Button(L10n.tr(showAll ? "只顯示有資料的項目" : "顯示全部", lang: lang)) {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.easeInOut(duration: 0.2)) { showAll.toggle() }
                }
                .font(MistType.caption.weight(.semibold))
                .foregroundStyle(palette.accent)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("stats_show_all_toggle")
            }
        }
    }

    private func globalOverviewCard(_ global: RegionExplorationStat) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(L10n.tr("全球探索總覽", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                if progress.maxVisitCount > 0 {
                    Text(L10n.fmt("%@ · %d次", lang: lang, maxVisitDepth.displayName(for: lang), progress.maxVisitCount))
                        .font(MistType.caption)
                        .foregroundStyle(palette.accent)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(L10n.tr("探索面積", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    Text(StatFormat.area(global.exploredAreaSquareMeters, lang: lang))
                        .font(MistType.metric)
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Space.xs) {
                    Text(L10n.tr("古蹟收集", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    Text("\(StatFormat.count(global.unlockedLandmarkCount, lang: lang)) / \(StatFormat.count(global.totalLandmarkCount, lang: lang))")
                        .font(MistType.metric)
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }

            if global.exploredCellCount == 0 {
                Text(L10n.tr("開始探索後，這裡會出現你的足跡統計。", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            } else {
                Text([StatFormat.footballFields(global.exploredAreaSquareMeters, lang: lang), L10n.fmt("%@ 格", lang: lang, StatFormat.count(global.exploredCellCount, lang: lang))]
                    .compactMap { $0 }
                    .joined(separator: " · "))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }

            // 只顯示有意義的次要數字：爬升為 0、陸地占比小到看不出來時都不顯示
            let elevation = Int(progress.totalElevationGainMeters.rounded())
            let showLandShare = global.exploredPercentage >= 0.01
            if elevation > 0 || showLandShare {
                Divider()
                HStack(spacing: Space.m) {
                    if elevation > 0 {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.tr("累計爬升", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                            Text("+\(StatFormat.count(elevation, lang: lang)) m")
                                .font(MistType.metricCompact)
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if showLandShare {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(L10n.tr("全球陸地占比", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                            Text(String(format: "%.2f%%", global.exploredPercentage))
                                .font(MistType.metricCompact)
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    private func historicalTimelineSection(_ summary: HistoricalTimelineSummary) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text(L10n.tr("個人歷史時間軸", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                Text(summary.spanDescription(for: lang))
                    .font(MistType.editorialNumber)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)

                if summary.nodes.isEmpty {
                    Text(L10n.tr("解鎖歷史古蹟後，系統會依興建年代由古至今為你繪製文明時間軸。", lang: lang))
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
                                            Text(L10n.formatYearBuilt(node.yearNumeric < 0 ? "西元前 \(abs(node.yearNumeric)) 年" : "\(node.yearNumeric) 年", numeric: node.yearNumeric, lang: lang))
                                                .font(MistType.editorialNumber)
                                                .fontWeight(.semibold)
                                                .foregroundStyle(palette.accent)
                                            Text("· \(node.landmark.era.shortTitle(for: lang))")
                                                .font(MistType.caption)
                                                .foregroundStyle(palette.mutedText)
                                            Spacer()
                                            Text(L10n.fmt("造訪 %d 次", lang: lang, node.visitCount))
                                                .font(MistType.caption)
                                                .foregroundStyle(palette.secondaryText)
                                        }
                                        Text(node.landmark.localizedName(for: lang))
                                            .font(MistType.body)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.primaryText)
                                            .lineLimit(1)

                                        if let worldParallel = node.worldParallel, !worldParallel.isEmpty {
                                            HStack(alignment: .top, spacing: Space.xs) {
                                                Image(systemName: "globe.asia.australia")
                                                    .font(MistType.caption)
                                                    .foregroundStyle(palette.mutedText)
                                                Text(L10n.tr(worldParallel, lang: lang))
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
                Text(L10n.tr("時代覆蓋率", lang: lang))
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
                ForEach(coverage.items.filter { showAll || $0.visitedCount > 0 }) { item in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        HStack {
                            Text(item.era.displayName(for: lang))
                                .font(MistType.body)
                                .foregroundStyle(palette.primaryText)
                            Spacer()
                            Text("\(item.visitedCount) / \(item.totalCount) (\(item.percentageText))")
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

                let unvisitedEras = coverage.items.filter { $0.visitedCount == 0 }.count
                if !showAll && unvisitedEras > 0 {
                    Text(L10n.fmt("另有 %d 個時代尚未探索", lang: lang, unvisitedEras))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
            Text(L10n.tr("常去地點回訪排行", lang: lang))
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
                                Text(hotspot.localizedTitle(for: lang, landmarks: landmarks))
                                    .font(MistType.body)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Text(hotspot.localizedSubtitle(for: lang, landmarks: landmarks))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                    .lineLimit(1)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(L10n.fmt("%d 次", lang: lang, hotspot.totalVisitCount))
                                    .font(MistType.metricCompact)
                                    .foregroundStyle(palette.accent)
                                Text(hotspot.depthLevel.displayName(for: lang))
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
                                    Text(stat.localizedName(for: lang))
                                        .font(MistType.body)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.primaryText)
                                    if let parent = stat.localizedParentName(for: lang), (stat.scope == .country || stat.scope == .city) {
                                        Text(parent)
                                            .font(MistType.caption)
                                            .foregroundStyle(palette.mutedText)
                                    }
                                }
                                Text(
                                    stat.exploredCellCount > 0
                                        ? L10n.fmt("已探索 %@", lang: lang, StatFormat.area(stat.exploredAreaSquareMeters, lang: lang))
                                        : L10n.tr("尚未踏足", lang: lang)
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
}
