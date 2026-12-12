import SwiftUI
import MistCore

/// 歷史遺跡圖鑑、地區時間軸統計與 SwiftData 旅程足跡（克制博物館：千筆流暢分批載入、零 body 重算排序、單層卡片、Dynamic Type）
public struct HeritageAtlasView: View {
    public enum AtlasSection: String, CaseIterable, Identifiable {
        case catalog = "遺跡圖鑑"
        case compendium = "史蹟誌"
        case regions = "統計與時間軸"
        case journeys = "旅程足跡"

        public var id: String { rawValue }
    }

    public enum QuickFilter: String, CaseIterable, Identifiable {
        case unlocked = "已解鎖"
        case featured = "精選故事"
        case all = "全部"
        case wishlist = "想去"

        public var id: String { rawValue }

        var iconName: String {
            switch self {
            case .unlocked: return "checkmark.seal"
            case .featured: return "star"
            case .all: return "square.grid.2x2"
            case .wishlist: return "heart"
            }
        }
    }

    private static let pageBatchSize: Int = 60

    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let hotspots: [RevisitHotspot]
    let regionReport: RegionExplorationReport?
    let eraCoverage: EraCoverageReport?
    let timelineSummary: HistoricalTimelineSummary?
    let journeys: [StoredJourneySnapshot]
    let initialSection: AtlasSection
    let dailyHistoryScope: DailyHistoryScope
    let currentCoordinate: GeoCoordinate?
    let onSelectDailyHistoryScope: ((DailyHistoryScope) -> Void)?
    let onSelectLandmark: (HistoricalLandmark) -> Void
    let onFlyToLandmark: (HistoricalLandmark) -> Void
    let onFlyToCoordinate: (GeoCoordinate) -> Void
    let onToggleWishlist: (HistoricalLandmark) -> Void
    let onDeleteJourney: ((UUID) -> Void)?

    @State private var activeSection: AtlasSection
    @State private var selectedEra: HistoricalEra? = nil
    @State private var selectedCountryFilter: String? = nil
    @State private var quickFilter: QuickFilter = .unlocked
    @State private var searchText: String = ""

    // Cached filtered/sorted catalog & era counts so scrolling or redrawing never re-sorts 2,000+ landmarks in `body`.
    @State private var cachedFilteredLandmarks: [HistoricalLandmark] = []
    @State private var cachedDistanceByID: [String: Double] = [:]
    @State private var cachedEraCounts: [HistoricalEra: Int] = [:]
    @State private var cachedFeaturedCount: Int = 0
    @State private var displayLimit: Int = HeritageAtlasView.pageBatchSize

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        hotspots: [RevisitHotspot] = [],
        regionReport: RegionExplorationReport? = nil,
        eraCoverage: EraCoverageReport? = nil,
        timelineSummary: HistoricalTimelineSummary? = nil,
        journeys: [StoredJourneySnapshot] = [],
        initialSection: AtlasSection = .catalog,
        dailyHistoryScope: DailyHistoryScope = .local,
        currentCoordinate: GeoCoordinate?,
        onSelectDailyHistoryScope: ((DailyHistoryScope) -> Void)? = nil,
        onSelectLandmark: @escaping (HistoricalLandmark) -> Void,
        onFlyToLandmark: @escaping (HistoricalLandmark) -> Void,
        onFlyToCoordinate: @escaping (GeoCoordinate) -> Void,
        onToggleWishlist: @escaping (HistoricalLandmark) -> Void,
        onDeleteJourney: ((UUID) -> Void)? = nil
    ) {
        self.progress = progress
        self.landmarks = landmarks
        self.hotspots = hotspots
        self.regionReport = regionReport
        self.eraCoverage = eraCoverage
        self.timelineSummary = timelineSummary
        self.journeys = journeys
        self.initialSection = initialSection
        self.dailyHistoryScope = dailyHistoryScope
        self._activeSection = State(initialValue: initialSection)
        self.currentCoordinate = currentCoordinate
        self.onSelectDailyHistoryScope = onSelectDailyHistoryScope
        self.onSelectLandmark = onSelectLandmark
        self.onFlyToLandmark = onFlyToLandmark
        self.onFlyToCoordinate = onFlyToCoordinate
        self.onToggleWishlist = onToggleWishlist
        self.onDeleteJourney = onDeleteJourney
    }

    private var unlockedRecords: [String: UnlockedLandmarkRecord] {
        progress.unlockedLandmarks
    }

    private var wishlistIDs: Set<String> {
        progress.wishlistLandmarkIDs
    }

    private var unlockedCount: Int {
        unlockedRecords.count
    }

    private var filterSignature: String {
        let eraKey = selectedEra?.rawValue ?? "all"
        let countryKey = selectedCountryFilter ?? "all"
        return "\(landmarks.count)|\(unlockedRecords.count)|\(wishlistIDs.count)|\(eraKey)|\(countryKey)|\(quickFilter.rawValue)|\(searchText)|\(lang.languageCode)"
    }

    private var navTitle: String {
        switch activeSection {
        case .catalog: return L10n.tr("歷史遺跡圖鑑", lang: lang)
        case .compendium: return L10n.tr("臺灣史蹟誌", lang: lang)
        case .regions: return L10n.tr("統計與時間軸", lang: lang)
        case .journeys: return L10n.tr("旅程足跡紀錄", lang: lang)
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.l) {
                    sectionSwitcher

                    switch activeSection {
                    case .catalog:
                        atlasSummaryCard
                        eraFilterRail
                        searchAndFilterBar

                        if let selectedCountryFilter {
                            HStack {
                                Text(L10n.fmt("國家篩選：%@", lang: lang, L10n.countryName(selectedCountryFilter, lang: lang)))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.accent)
                                Spacer()
                                Button(L10n.tr("清除", lang: lang)) {
                                    withAnimation(.snappy) { self.selectedCountryFilter = nil }
                                }
                                .font(MistType.caption)
                                .foregroundStyle(palette.accent)
                            }
                        }

                        if cachedFilteredLandmarks.isEmpty {
                            if quickFilter == .unlocked
                                && unlockedCount == 0
                                && selectedEra == nil
                                && selectedCountryFilter == nil
                                && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                emptyUnlockedState
                            } else {
                                emptyFilterState
                            }
                        } else {
                            let visibleSlice = cachedFilteredLandmarks.prefix(displayLimit)
                            LazyVStack(spacing: Space.m) {
                                ForEach(visibleSlice) { landmark in
                                    LandmarkAtlasCard(
                                        landmark: landmark,
                                        unlockRecord: unlockedRecords[landmark.id],
                                        visitCount: progress.landmarkVisitCount(for: landmark.id),
                                        isWishlisted: wishlistIDs.contains(landmark.id),
                                        distanceMeters: cachedDistanceByID[landmark.id],
                                        onTapCard: {
                                            MistTheme.Haptics.lightTap()
                                            onSelectLandmark(landmark)
                                        },
                                        onFlyToMap: {
                                            MistTheme.Haptics.lightTap()
                                            onFlyToLandmark(landmark)
                                        },
                                        onToggleWishlist: {
                                            onToggleWishlist(landmark)
                                        }
                                    )
                                }

                                if cachedFilteredLandmarks.count > displayLimit {
                                    loadMoreButton(
                                        shown: displayLimit,
                                        total: cachedFilteredLandmarks.count
                                    )
                                }
                            }
                        }

                    case .compendium:
                        HistoryCompendiumView(
                            progress: progress,
                            landmarks: landmarks,
                            currentCoordinate: currentCoordinate,
                            dailyHistoryScope: dailyHistoryScope,
                            onSelectDailyHistoryScope: onSelectDailyHistoryScope,
                            onSelectLandmark: onSelectLandmark,
                            onFlyToCoordinate: onFlyToCoordinate
                        )

                    case .regions:
                        RegionStatsView(
                            progress: progress,
                            landmarks: landmarks,
                            hotspots: hotspots,
                            regionReport: regionReport,
                            eraCoverage: eraCoverage,
                            timeline: timelineSummary,
                            onSelectCountry: { country in
                                selectedCountryFilter = country
                                selectedEra = nil
                                quickFilter = .all
                                withAnimation(.snappy) {
                                    activeSection = .catalog
                                }
                            },
                            onSelectLandmark: onSelectLandmark,
                            onFlyToCoordinate: onFlyToCoordinate
                        )

                    case .journeys:
                        JourneysHistoryView(
                            journeys: journeys,
                            landmarks: landmarks,
                            onTapLandmark: onSelectLandmark,
                            onDeleteJourney: onDeleteJourney
                        )
                    }
                }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.s)
                .padding(.bottom, 108)
            }
            .background(palette.backgroundMid.ignoresSafeArea())
            .navigationTitle(navTitle)
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .onAppear {
                rebuildStaticCatalogCounts()
                rebuildFilteredCatalog(resetPagination: true)
            }
            .onChange(of: landmarks.count) { _, _ in
                rebuildStaticCatalogCounts()
                rebuildFilteredCatalog(resetPagination: true)
            }
            .onChange(of: filterSignature) { _, _ in
                rebuildFilteredCatalog(resetPagination: true)
            }
            .onChange(of: initialSection) { _, newValue in
                activeSection = newValue
            }
        }
    }

    // MARK: - Precomputed Filtering & Schwartzian Sorting (Fast for 2,000+ Landmarks)

    private func rebuildStaticCatalogCounts() {
        var counts: [HistoricalEra: Int] = [:]
        var featured = 0
        for landmark in landmarks {
            counts[landmark.era, default: 0] += 1
            if landmark.contentTier == .featured {
                featured += 1
            }
        }
        cachedEraCounts = counts
        cachedFeaturedCount = featured
    }

    private func rebuildFilteredCatalog(resetPagination: Bool) {
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let unlocked = unlockedRecords
        let wishlist = wishlistIDs
        let refCoord = currentCoordinate

        var filtered: [(landmark: HistoricalLandmark, isUnlocked: Bool, isFeatured: Bool, distance: Double?)] = []
        filtered.reserveCapacity(min(landmarks.count, 512))

        for landmark in landmarks {
            if let selectedEra, landmark.era != selectedEra { continue }
            if let selectedCountryFilter, landmark.country != selectedCountryFilter { continue }

            let isUnlocked = unlocked[landmark.id] != nil
            let isFeatured = landmark.contentTier == .featured
            switch quickFilter {
            case .all:
                break
            case .featured:
                if !isFeatured { continue }
            case .unlocked:
                if !isUnlocked { continue }
            case .wishlist:
                if !wishlist.contains(landmark.id) { continue }
            }

            if !trimmedQuery.isEmpty {
                let matches = landmark.name.lowercased().contains(trimmedQuery)
                    || landmark.localizedName(for: lang).lowercased().contains(trimmedQuery)
                    || landmark.city.lowercased().contains(trimmedQuery)
                    || landmark.region.lowercased().contains(trimmedQuery)
                    || landmark.country.lowercased().contains(trimmedQuery)
                    || landmark.localizedCountry(for: lang).lowercased().contains(trimmedQuery)
                    || landmark.era.displayName(for: lang).lowercased().contains(trimmedQuery)
                if !matches { continue }
            }

            let dist = refCoord?.distance(to: landmark.coordinate)
            filtered.append((landmark, isUnlocked, isFeatured, dist))
        }

        filtered.sort { lhs, rhs in
            if lhs.isUnlocked != rhs.isUnlocked { return lhs.isUnlocked }
            if lhs.isFeatured != rhs.isFeatured { return lhs.isFeatured }
            if let ld = lhs.distance, let rd = rhs.distance, ld != rd {
                return ld < rd
            }
            return lhs.landmark.name < rhs.landmark.name
        }

        var distMap: [String: Double] = [:]
        distMap.reserveCapacity(filtered.count)
        for entry in filtered {
            if let d = entry.distance {
                distMap[entry.landmark.id] = d
            }
        }

        cachedFilteredLandmarks = filtered.map(\.landmark)
        cachedDistanceByID = distMap
        if resetPagination {
            displayLimit = Self.pageBatchSize
        }
    }

    private func loadMoreButton(shown: Int, total: Int) -> some View {
        Button {
            MistTheme.Haptics.lightTap()
            displayLimit = min(total, displayLimit + Self.pageBatchSize)
        } label: {
            HStack(spacing: Space.s) {
                Text(L10n.fmt("載入更多古蹟（已顯示 %1$d / %2$d）", lang: lang, shown, total))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Space.m)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("atlas_load_more_button")
    }

    // MARK: - Section Switcher & Summary

    private var sectionSwitcher: some View {
        HStack(spacing: Space.xs) {
            ForEach(AtlasSection.allCases) { section in
                let isSelected = activeSection == section
                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.snappy(duration: 0.24)) {
                        activeSection = section
                    }
                } label: {
                    Text(L10n.tr(section.rawValue, lang: lang))
                        .font(MistType.caption)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.s + 2)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(isSelected ? palette.accent.opacity(0.12) : Color.clear)
                        )
                }
                .accessibilityIdentifier("atlas_tab_\(sectionId(section))")
            }
        }
        .padding(Space.xs)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    private func sectionId(_ section: AtlasSection) -> String {
        switch section {
        case .catalog: return "catalog"
        case .compendium: return "compendium"
        case .regions: return "regions"
        case .journeys: return "journeys"
        }
    }

    private var atlasSummaryCard: some View {
        let ratio = landmarks.isEmpty ? 0 : Double(unlockedCount) / Double(landmarks.count)
        let percentText: String = {
            let pct = ratio * 100
            if pct > 0 && pct < 1 {
                return String(format: "%.1f%%", pct)
            }
            return "\(Int(pct.rounded()))%"
        }()

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(L10n.tr("典藏進度", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                        Text("\(unlockedCount)")
                            .font(MistType.metric)
                            .foregroundStyle(palette.primaryText)
                            .contentTransition(.numericText())
                        Text(L10n.fmt("/ %d 座古蹟", lang: lang, landmarks.count))
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                Spacer(minLength: Space.xs)
                VStack(alignment: .trailing, spacing: Space.xs) {
                    Text(percentText)
                        .font(MistType.metric)
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                    Text(L10n.fmt("精選 %1$d · 想去 %2$d", lang: lang, cachedFeaturedCount, wishlistIDs.count))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.mistVeil)
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: max(ratio > 0 ? 6 : 0, proxy.size.width * ratio))
                }
            }
            .frame(height: 5)
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    private var eraFilterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.s) {
                eraChip(title: L10n.tr("全部", lang: lang), count: landmarks.count, isSelected: selectedEra == nil) {
                    selectedEra = nil
                }
                ForEach(HistoricalEra.allCases.sorted(by: { $0.chronologicalOrder < $1.chronologicalOrder })) { era in
                    let count = cachedEraCounts[era] ?? 0
                    if count > 0 {
                        eraChip(title: era.shortTitle(for: lang), count: count, isSelected: selectedEra == era) {
                            selectedEra = (selectedEra == era) ? nil : era
                        }
                    }
                }
            }
        }
    }

    private func eraChip(title: String, count: Int, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            MistTheme.Haptics.lightTap()
            withAnimation(.snappy) { action() }
        } label: {
            HStack(spacing: Space.xs) {
                Text(title)
                    .font(MistType.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
                Text("\(count)")
                    .font(MistType.caption)
                    .opacity(0.75)
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .background(Capsule().fill(isSelected ? palette.accent : palette.surface))
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : palette.subtleBorder, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private var searchAndFilterBar: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.s) {
                Image(systemName: "magnifyingglass")
                    .font(MistType.body)
                    .foregroundStyle(palette.mutedText)
                TextField(L10n.tr("搜尋古蹟名稱、縣市或國家…", lang: lang), text: $searchText)
                    .font(MistType.body)
                    .foregroundStyle(palette.primaryText)
                    .tint(palette.accent)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(palette.mutedText)
                    }
                    .accessibilityLabel(L10n.tr("清除搜尋文字", lang: lang))
                }
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s + 2)
            .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    ForEach(QuickFilter.allCases) { filter in
                        toggleFilterPill(
                            title: quickFilterTitle(filter),
                            icon: filter.iconName,
                            isSelected: quickFilter == filter
                        ) {
                            quickFilter = filter
                        }
                        .accessibilityIdentifier("atlas_filter_\(filter.rawValue)")
                    }
                }
            }
        }
    }

    private func quickFilterTitle(_ filter: QuickFilter) -> String {
        switch filter {
        case .all: return L10n.tr("全部", lang: lang)
        case .featured: return L10n.fmt("精選故事 (%d)", lang: lang, cachedFeaturedCount)
        case .unlocked: return L10n.fmt("已解鎖 (%d)", lang: lang, unlockedCount)
        case .wishlist: return L10n.fmt("想去 (%d)", lang: lang, wishlistIDs.count)
        }
    }

    private func toggleFilterPill(
        title: String,
        icon: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            MistTheme.Haptics.lightTap()
            withAnimation(.snappy) { action() }
        } label: {
            HStack(spacing: Space.xs) {
                Image(systemName: icon)
                    .font(MistType.caption)
                Text(title)
                    .font(MistType.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
            }
            .foregroundStyle(isSelected ? palette.accent : palette.secondaryText)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .background(
                Capsule()
                    .fill(isSelected ? palette.accent.opacity(0.12) : palette.surface)
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? palette.accent.opacity(0.45) : palette.subtleBorder, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private var emptyUnlockedState: some View {
        VStack(spacing: Space.m) {
            Image(systemName: "seal")
                .font(MistType.display)
                .foregroundStyle(palette.accent)

            Text(L10n.tr("尚未收藏第一座歷史遺跡", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            Text(L10n.tr("走出門探索並撥開古蹟周圍的迷霧，親臨現場即可典藏故事與認證朱印。", lang: lang))
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            VStack(spacing: Space.s) {
                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.snappy) {
                        quickFilter = .featured
                    }
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "star.fill")
                            .font(MistType.caption)
                        Text(L10n.fmt("探索 %d 座精選故事", lang: lang, cachedFeaturedCount))
                            .font(MistType.body.weight(.semibold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.m)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(palette.accent)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("atlas_empty_explore_featured_button")

                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.snappy) {
                        quickFilter = .all
                    }
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "square.grid.2x2")
                            .font(MistType.caption)
                        Text(L10n.fmt("瀏覽全部 %d 處", lang: lang, landmarks.count))
                            .font(MistType.body.weight(.medium))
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
                .accessibilityIdentifier("atlas_empty_browse_all_button")
            }
            .padding(.top, Space.xs)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
        .accessibilityIdentifier("atlas_empty_unlocked_card")
    }

    private var emptyFilterState: some View {
        VStack(spacing: Space.m) {
            Image(systemName: quickFilter == .wishlist ? "heart.slash" : "map")
                .font(MistType.display)
                .foregroundStyle(palette.mutedText)
            Text(quickFilter == .wishlist ? L10n.tr("想去清單目前是空的", lang: lang) : L10n.tr("此篩選條件下尚無符合的歷史遺跡", lang: lang))
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
            Button(L10n.tr("清除全部篩選", lang: lang)) {
                selectedEra = nil
                selectedCountryFilter = nil
                quickFilter = .all
                searchText = ""
            }
            .font(MistType.body)
            .fontWeight(.semibold)
            .foregroundStyle(palette.accent)
        }
        .padding(.vertical, Space.xl)
    }
}

private struct LandmarkAtlasCard: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    let landmark: HistoricalLandmark
    let unlockRecord: UnlockedLandmarkRecord?
    let visitCount: Int
    let isWishlisted: Bool
    let distanceMeters: Double?
    let onTapCard: () -> Void
    let onFlyToMap: () -> Void
    let onToggleWishlist: () -> Void

    private var isUnlocked: Bool { unlockRecord != nil }

    private var formattedDistance: String? {
        guard let distanceMeters else { return nil }
        if distanceMeters < 1000 {
            return String(format: "%.0f m", distanceMeters)
        } else if distanceMeters < 100_000 {
            return String(format: "%.1f km", distanceMeters / 1000.0)
        } else {
            return String(format: "%.0f km", distanceMeters / 1000.0)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .top, spacing: Space.m) {
                Image(systemName: isUnlocked ? landmark.badgeIconName : "questionmark.diamond")
                    .font(MistType.title)
                    .foregroundStyle(isUnlocked ? palette.accent : palette.mutedText)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(isUnlocked ? palette.accent.opacity(0.12) : palette.elevatedSurface)
                    )

                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack(spacing: Space.s) {
                        if isUnlocked {
                            Circle()
                                .fill(palette.secondaryAccent)
                                .frame(width: 6, height: 6)
                        }
                        Text("\(landmark.era.shortTitle(for: lang)) · \(landmark.city.isEmpty ? landmark.region : landmark.city)")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                            .lineLimit(1)
                        Spacer()
                        Button(action: onToggleWishlist) {
                            Image(systemName: isWishlisted ? "heart.fill" : "heart")
                                .font(MistType.body)
                                .foregroundStyle(isWishlisted ? palette.accent : palette.mutedText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isWishlisted ? L10n.fmt("從想去清單移除%@", lang: lang, landmark.localizedName(for: lang)) : L10n.fmt("將%@加入想去清單", lang: lang, landmark.localizedName(for: lang)))
                        .accessibilityIdentifier("wishlist_toggle_\(landmark.id)")
                    }

                    Text(isUnlocked ? landmark.localizedName(for: lang) : L10n.fmt("%@ · 迷霧中的史蹟", lang: lang, landmark.city.isEmpty ? landmark.region : landmark.city))
                        .font(MistType.title)
                        .foregroundStyle(isUnlocked ? palette.primaryText : palette.secondaryText)
                        .lineLimit(2)

                    let effectiveRadius = Int(min(landmark.unlockRadiusMeters, FogConfiguration.default.maxLandmarkUnlockRadiusMeters).rounded())
                    Text(isUnlocked ? landmark.localizedSubtitle(for: lang) : L10n.fmt("提示：%1$@｜靠近 %2$d 公尺解鎖「%3$@」", lang: lang, landmark.localizedYearBuilt(for: lang), effectiveRadius, landmark.localizedName(for: lang)))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(2)
                }
            }

            Divider()

            HStack(spacing: Space.m) {
                Button(action: onTapCard) {
                    Text(isUnlocked ? L10n.tr("閱讀完整故事", lang: lang) : L10n.tr("查看線索", lang: lang))
                        .font(MistType.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accent)
                }

                Button(action: onFlyToMap) {
                    Text(L10n.tr("地圖定位", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Spacer()

                if isUnlocked && visitCount > 0 {
                    let stage = LandmarkUnlockStage(visitCount: visitCount)
                    Text(L10n.fmt("%1$@ · %2$d 次", lang: lang, stage.displayName(for: lang), visitCount))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                } else if let formattedDistance {
                    Text(formattedDistance)
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
    }
}
