import SwiftUI
import MistCore

/// 歷史遺跡圖鑑、地區時間軸統計與 SwiftData 旅程足跡（克制博物館：扁平單層卡片、單一強調色、Dynamic Type）
public struct HeritageAtlasView: View {
    public enum AtlasSection: String, CaseIterable, Identifiable {
        case catalog = "遺跡圖鑑"
        case regions = "統計與時間軸"
        case journeys = "旅程足跡"

        public var id: String { rawValue }
    }

    @Environment(\.mistPalette) private var palette

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let hotspots: [RevisitHotspot]
    let regionReport: RegionExplorationReport?
    let eraCoverage: EraCoverageReport?
    let timelineSummary: HistoricalTimelineSummary?
    let journeys: [StoredJourneySnapshot]
    let currentCoordinate: GeoCoordinate?
    let onSelectLandmark: (HistoricalLandmark) -> Void
    let onFlyToLandmark: (HistoricalLandmark) -> Void
    let onFlyToCoordinate: (GeoCoordinate) -> Void
    let onToggleWishlist: (HistoricalLandmark) -> Void
    let onDeleteJourney: ((UUID) -> Void)?

    @State private var activeSection: AtlasSection
    @State private var selectedEra: HistoricalEra? = nil
    @State private var selectedCountryFilter: String? = nil
    @State private var showOnlyUnlocked: Bool = false
    @State private var showOnlyWishlisted: Bool = false
    @State private var showOnlyFeatured: Bool = false
    @State private var searchText: String = ""

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        hotspots: [RevisitHotspot] = [],
        regionReport: RegionExplorationReport? = nil,
        eraCoverage: EraCoverageReport? = nil,
        timelineSummary: HistoricalTimelineSummary? = nil,
        journeys: [StoredJourneySnapshot] = [],
        initialSection: AtlasSection = .catalog,
        currentCoordinate: GeoCoordinate?,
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
        self._activeSection = State(initialValue: initialSection)
        self.currentCoordinate = currentCoordinate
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
        landmarks.filter { unlockedRecords[$0.id] != nil }.count
    }

    private var filteredLandmarks: [HistoricalLandmark] {
        landmarks.filter { landmark in
            if let selectedEra, landmark.era != selectedEra { return false }
            if let selectedCountryFilter, landmark.country != selectedCountryFilter { return false }
            if showOnlyUnlocked && unlockedRecords[landmark.id] == nil { return false }
            if showOnlyWishlisted && !wishlistIDs.contains(landmark.id) { return false }
            if showOnlyFeatured && landmark.contentTier != .featured { return false }
            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let query = searchText.lowercased()
                let matches = landmark.name.lowercased().contains(query)
                    || landmark.region.lowercased().contains(query)
                    || landmark.city.lowercased().contains(query)
                    || landmark.country.lowercased().contains(query)
                    || landmark.era.displayName.lowercased().contains(query)
                if !matches { return false }
            }
            return true
        }
        .sorted { lhs, rhs in
            let lUnlocked = unlockedRecords[lhs.id] != nil
            let rUnlocked = unlockedRecords[rhs.id] != nil
            if lUnlocked != rUnlocked { return lUnlocked }
            if lhs.contentTier != rhs.contentTier {
                return lhs.contentTier == .featured
            }
            if let currentCoordinate {
                return currentCoordinate.distance(to: lhs.coordinate) < currentCoordinate.distance(to: rhs.coordinate)
            }
            return lhs.name < rhs.name
        }
    }

    private var navTitle: String {
        switch activeSection {
        case .catalog: return "歷史遺跡圖鑑"
        case .regions: return "統計與時間軸"
        case .journeys: return "旅程足跡紀錄"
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
                                Text("國家篩選：\(selectedCountryFilter)")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.accent)
                                Spacer()
                                Button("清除") {
                                    withAnimation(.snappy) { self.selectedCountryFilter = nil }
                                }
                                .font(MistType.caption)
                                .foregroundStyle(palette.accent)
                            }
                        }

                        if filteredLandmarks.isEmpty {
                            emptyFilterState
                        } else {
                            LazyVStack(spacing: Space.m) {
                                ForEach(filteredLandmarks) { landmark in
                                    LandmarkAtlasCard(
                                        landmark: landmark,
                                        unlockRecord: unlockedRecords[landmark.id],
                                        visitCount: progress.landmarkVisitCount(for: landmark.id),
                                        isWishlisted: wishlistIDs.contains(landmark.id),
                                        distanceMeters: currentCoordinate?.distance(to: landmark.coordinate),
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
                            }
                        }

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
                                showOnlyUnlocked = false
                                showOnlyWishlisted = false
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
        }
    }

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
                    Text(section.rawValue)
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
        case .regions: return "regions"
        case .journeys: return "journeys"
        }
    }

    private var atlasSummaryCard: some View {
        let ratio = landmarks.isEmpty ? 0 : Double(unlockedCount) / Double(landmarks.count)
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("典藏進度")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                        Text("\(unlockedCount)")
                            .font(MistType.metric)
                            .foregroundStyle(palette.primaryText)
                            .contentTransition(.numericText())
                        Text("/ \(landmarks.count) 座古蹟")
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Space.xs) {
                    Text("\(Int((ratio * 100).rounded()))%")
                        .font(MistType.metric)
                        .foregroundStyle(palette.accent)
                    Text("想去清單 \(wishlistIDs.count)")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.mistVeil)
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: max(6, proxy.size.width * ratio))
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
                eraChip(title: "全部", count: landmarks.count, isSelected: selectedEra == nil) {
                    selectedEra = nil
                }
                ForEach(HistoricalEra.allCases.sorted(by: { $0.chronologicalOrder < $1.chronologicalOrder })) { era in
                    let count = landmarks.filter { $0.era == era }.count
                    if count > 0 {
                        eraChip(title: era.shortTitle, count: count, isSelected: selectedEra == era) {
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
    }

    private var searchAndFilterBar: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.s) {
                Image(systemName: "magnifyingglass")
                    .font(MistType.body)
                    .foregroundStyle(palette.mutedText)
                TextField("搜尋古蹟名稱、縣市或國家…", text: $searchText)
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
                    .accessibilityLabel("清除搜尋文字")
                }
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s + 2)
            .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    toggleFilterPill(title: "僅已解鎖", icon: "checkmark.seal", isSelected: showOnlyUnlocked) {
                        showOnlyUnlocked.toggle()
                    }
                    .accessibilityIdentifier("atlas_filter_unlocked")

                    toggleFilterPill(title: "想去清單 (\(wishlistIDs.count))", icon: "heart", isSelected: showOnlyWishlisted) {
                        showOnlyWishlisted.toggle()
                    }
                    .accessibilityIdentifier("atlas_filter_wishlist")

                    toggleFilterPill(title: "典藏故事", icon: "star", isSelected: showOnlyFeatured) {
                        showOnlyFeatured.toggle()
                    }
                    .accessibilityIdentifier("atlas_filter_featured")
                }
            }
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
    }

    private var emptyFilterState: some View {
        VStack(spacing: Space.m) {
            Image(systemName: showOnlyWishlisted ? "heart.slash" : "map")
                .font(MistType.display)
                .foregroundStyle(palette.mutedText)
            Text(showOnlyWishlisted ? "想去清單目前是空的" : "此篩選條件下尚無符合的歷史遺跡")
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
            Button("清除全部篩選") {
                selectedEra = nil
                selectedCountryFilter = nil
                showOnlyUnlocked = false
                showOnlyWishlisted = false
                showOnlyFeatured = false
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
                        Text("\(landmark.era.shortTitle) · \(landmark.city.isEmpty ? landmark.region : landmark.city)")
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
                        .accessibilityLabel(isWishlisted ? "從想去清單移除\(landmark.name)" : "將\(landmark.name)加入想去清單")
                        .accessibilityIdentifier("wishlist_toggle_\(landmark.id)")
                    }

                    Text(isUnlocked ? landmark.name : "\(landmark.city.isEmpty ? landmark.region : landmark.city) · 迷霧中的史蹟")
                        .font(MistType.title)
                        .foregroundStyle(isUnlocked ? palette.primaryText : palette.secondaryText)
                        .lineLimit(2)

                    Text(isUnlocked ? landmark.subtitle : "提示：\(landmark.yearBuilt)｜靠近 \(Int(landmark.unlockRadiusMeters)) 公尺解鎖「\(landmark.name)」")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(2)
                }
            }

            Divider()

            HStack(spacing: Space.m) {
                Button(action: onTapCard) {
                    Text(isUnlocked ? "閱讀完整故事" : "查看線索")
                        .font(MistType.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accent)
                }

                Button(action: onFlyToMap) {
                    Text("地圖定位")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Spacer()

                if isUnlocked && visitCount > 0 {
                    let stage = LandmarkUnlockStage(visitCount: visitCount)
                    Text("\(stage.displayName) · \(visitCount) 次")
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
