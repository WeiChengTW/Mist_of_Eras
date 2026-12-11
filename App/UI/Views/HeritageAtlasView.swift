import SwiftUI
import MistCore

/// 歷史遺跡圖鑑、地區時間軸統計與 SwiftData 旅程足跡（支援 50+ 座雙層古蹟）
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
            ZStack {
                palette.backgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        sectionSwitcher

                        switch activeSection {
                        case .catalog:
                            atlasHeaderCard
                            eraFilterRail
                            searchAndFilterBar

                            if let selectedCountryFilter {
                                HStack {
                                    EraPillBadge(title: "篩選國家：\(selectedCountryFilter)", color: palette.accent, icon: "flag.fill")
                                    Spacer()
                                    Button("清除國家篩選") {
                                        withAnimation(.snappy) { self.selectedCountryFilter = nil }
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                                }
                            }

                            if filteredLandmarks.isEmpty {
                                emptyFilterState
                            } else {
                                LazyVStack(spacing: 14) {
                                    ForEach(filteredLandmarks) { landmark in
                                        let record = unlockedRecords[landmark.id]
                                        LandmarkAtlasCard(
                                            landmark: landmark,
                                            unlockRecord: record,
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
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle(navTitle)
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
        }
    }

    private var sectionSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(AtlasSection.allCases) { section in
                let isSelected = activeSection == section
                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        activeSection = section
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: sectionIcon(section))
                            .font(.system(size: 11.5, weight: .bold))
                        Text(section.rawValue)
                            .font(.system(size: 12.5, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9.5)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(Color.clear))
                    )
                }
                .accessibilityIdentifier("atlas_tab_\(sectionId(section))")
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(palette.border.opacity(0.28), lineWidth: 1))
    }

    private func sectionIcon(_ section: AtlasSection) -> String {
        switch section {
        case .catalog: return "books.vertical.fill"
        case .regions: return "chart.bar.xaxis"
        case .journeys: return "figure.walk.circle.fill"
        }
    }

    private func sectionId(_ section: AtlasSection) -> String {
        switch section {
        case .catalog: return "catalog"
        case .regions: return "regions"
        case .journeys: return "journeys"
        }
    }

    private var atlasHeaderCard: some View {
        let ratio = landmarks.isEmpty ? 0 : Double(unlockedCount) / Double(landmarks.count)
        let featuredCount = landmarks.filter { $0.contentTier == .featured }.count
        return ZStack(alignment: .trailing) {
            CompassRoseView(
                primaryColor: palette.accent,
                secondaryColor: palette.accentDeep,
                opacity: palette.isDark ? 0.14 : 0.12
            )
            .frame(width: 118, height: 118)
            .offset(x: 16, y: 12)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("雙層史蹟典藏進度（含 \(featuredCount) 座完整故事）")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accent)

                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(unlockedCount)")
                                .font(MistTheme.metric(30, weight: .bold))
                                .foregroundStyle(palette.primaryText)
                                .contentTransition(.numericText())
                            Text("/ \(landmarks.count) 座古蹟")
                                .font(MistTheme.serifTitle(15, weight: .medium))
                                .foregroundStyle(palette.secondaryText)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Int((ratio * 100).rounded()))%")
                            .font(MistTheme.metric(18, weight: .bold))
                            .foregroundStyle(palette.accent)
                        Text("想去清單 \(wishlistIDs.count) 處")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.sealColor)
                    }
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.mistVeil.opacity(0.42))
                        Capsule()
                            .fill(palette.accentButtonGradient)
                            .frame(width: max(8, proxy.size.width * ratio))
                    }
                }
                .frame(height: 7)

                Text("涵蓋全臺各縣市文化資產與世界遺產；重訪精選古蹟 1/2/3 次可漸進解鎖簡介、完整故事與深度冷知識。")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.secondaryText)
            }
            .padding(18)
        }
        .cartographyGlass(cornerRadius: 20, borderOpacity: 0.38)
    }

    private var eraFilterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                eraChip(title: "全部時代", count: landmarks.count, color: palette.accent, isSelected: selectedEra == nil) {
                    selectedEra = nil
                }
                ForEach(HistoricalEra.allCases.sorted(by: { $0.chronologicalOrder < $1.chronologicalOrder })) { era in
                    let count = landmarks.filter { $0.era == era }.count
                    if count > 0 {
                        eraChip(
                            title: era.shortTitle,
                            count: count,
                            color: MistTheme.color(forHex: era.accentHex),
                            isSelected: selectedEra == era
                        ) {
                            selectedEra = (selectedEra == era) ? nil : era
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func eraChip(title: String, count: Int, color: Color, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            MistTheme.Haptics.lightTap()
            withAnimation(.snappy) { action() }
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(isSelected ? palette.accentForeground : color)
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                Text("\(count)")
                    .font(MistTheme.metric(11, weight: .semibold))
                    .opacity(0.75)
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(isSelected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.surface))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : palette.subtleBorder.opacity(0.45), lineWidth: 1)
            )
        }
    }

    private var searchAndFilterBar: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(palette.mutedText)
                TextField("搜尋古蹟名稱、縣市或國家…", text: $searchText)
                    .font(.system(size: 14))
                    .foregroundStyle(palette.primaryText)
                    .tint(palette.accent)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(palette.mutedText)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.subtleBorder.opacity(0.5), lineWidth: 1))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    toggleFilterPill(
                        title: "僅已解鎖",
                        icon: showOnlyUnlocked ? "checkmark.seal.fill" : "seal",
                        isSelected: showOnlyUnlocked,
                        activeGradient: palette.accentButtonGradient,
                        activeForeground: palette.accentForeground
                    ) {
                        showOnlyUnlocked.toggle()
                    }
                    .accessibilityIdentifier("atlas_filter_unlocked")

                    toggleFilterPill(
                        title: "想去清單 (\(wishlistIDs.count))",
                        icon: showOnlyWishlisted ? "heart.fill" : "heart",
                        isSelected: showOnlyWishlisted,
                        activeGradient: palette.sealGradient,
                        activeForeground: Color.white
                    ) {
                        showOnlyWishlisted.toggle()
                    }
                    .accessibilityIdentifier("atlas_filter_wishlist")

                    toggleFilterPill(
                        title: "典藏故事",
                        icon: showOnlyFeatured ? "star.fill" : "star",
                        isSelected: showOnlyFeatured,
                        activeGradient: palette.accentButtonGradient,
                        activeForeground: palette.accentForeground
                    ) {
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
        activeGradient: LinearGradient,
        activeForeground: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            MistTheme.Haptics.lightTap()
            withAnimation(.snappy) { action() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(isSelected ? activeForeground : palette.accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(isSelected ? AnyShapeStyle(activeGradient) : AnyShapeStyle(palette.surface))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : palette.border.opacity(0.38), lineWidth: 1)
            )
        }
    }

    private var emptyFilterState: some View {
        VStack(spacing: 12) {
            Image(systemName: showOnlyWishlisted ? "heart.slash" : "map.circle")
                .font(.system(size: 38))
                .foregroundStyle(palette.accent.opacity(0.65))
            Text(showOnlyWishlisted ? "想去清單目前是空的" : "此篩選條件下尚無符合的歷史遺跡")
                .font(MistTheme.serifTitle(15, weight: .semibold))
                .foregroundStyle(palette.secondaryText)
            Button("清除全部篩選") {
                selectedEra = nil
                selectedCountryFilter = nil
                showOnlyUnlocked = false
                showOnlyWishlisted = false
                showOnlyFeatured = false
                searchText = ""
            }
            .font(.system(size: 13.5, weight: .bold))
            .foregroundStyle(palette.accent)
        }
        .padding(.vertical, 44)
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
    private var eraColor: Color { MistTheme.color(forHex: landmark.era.accentHex) }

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
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(
                            isUnlocked
                                ? LinearGradient(colors: [eraColor.opacity(0.75), eraColor.opacity(0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                : LinearGradient(colors: [palette.mistVeil.opacity(0.45), palette.elevatedSurface], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .frame(width: 58, height: 58)
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(isUnlocked ? palette.border.opacity(0.72) : palette.subtleBorder.opacity(0.45), lineWidth: 1.2)
                        )

                    Image(systemName: isUnlocked ? landmark.badgeIconName : "questionmark.diamond.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(isUnlocked ? Color.white : palette.mutedText)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        EraPillBadge(title: landmark.era.shortTitle, color: isUnlocked ? eraColor : palette.mutedText)
                        if landmark.contentTier == .featured {
                            Text("典藏")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accent.opacity(0.14)))
                        }
                        Text(landmark.city.isEmpty ? landmark.region : landmark.city)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.mutedText)
                            .lineLimit(1)
                        Spacer()
                        Button(action: onToggleWishlist) {
                            Image(systemName: isWishlisted ? "heart.fill" : "heart")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(isWishlisted ? palette.sealColor : palette.mutedText)
                                .scaleEffect(isWishlisted ? 1.12 : 1.0)
                                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isWishlisted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("wishlist_toggle_\(landmark.id)")
                    }

                    Text(isUnlocked ? landmark.name : "\(landmark.city.isEmpty ? landmark.region : landmark.city) · 迷霧中的史蹟")
                        .font(MistTheme.serifTitle(16.5, weight: .bold))
                        .foregroundStyle(isUnlocked ? palette.primaryText : palette.secondaryText)
                        .lineLimit(2)

                    Text(isUnlocked ? landmark.subtitle : "提示：\(landmark.yearBuilt)｜靠近 \(Int(landmark.unlockRadiusMeters)) 公尺內即可解鎖「\(landmark.name)」")
                        .font(.system(size: 12.5))
                        .foregroundStyle(isUnlocked ? palette.secondaryText : palette.mutedText)
                        .lineLimit(2)
                }
            }

            HStack(spacing: 10) {
                Button(action: onTapCard) {
                    HStack(spacing: 6) {
                        Image(systemName: isUnlocked ? "book.pages.fill" : "eye.fill")
                        Text(isUnlocked ? (visitCount >= 2 ? "閱讀完整故事" : "檢視史蹟簡介") : "查看迷霧線索")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundStyle(isUnlocked ? palette.accentForeground : palette.primaryText)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7.5)
                    .background(
                        Capsule()
                            .fill(isUnlocked ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.elevatedSurface))
                    )
                }

                Button(action: onFlyToMap) {
                    HStack(spacing: 5) {
                        Image(systemName: "location.north.line.fill")
                        Text("地圖定位")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7.5)
                    .background(Capsule().fill(palette.accent.opacity(palette.isDark ? 0.14 : 0.11)))
                    .overlay(Capsule().strokeBorder(palette.border.opacity(0.38), lineWidth: 1))
                }

                Spacer()

                if isUnlocked && visitCount > 0 {
                    Text("造訪 \(visitCount) 次")
                        .font(MistTheme.metric(11, weight: .bold))
                        .foregroundStyle(palette.secondaryAccent)
                } else if let formattedDistance {
                    Text(formattedDistance)
                        .font(MistTheme.metric(11.5, weight: .semibold))
                        .foregroundStyle(palette.mutedText)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(palette.surface.opacity(isUnlocked ? 1.0 : (palette.isDark ? 0.68 : 0.90)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    isUnlocked ? palette.border.opacity(0.45) : palette.subtleBorder.opacity(0.42),
                    lineWidth: 1
                )
        )
        .shadow(color: palette.cardShadow.opacity(0.55), radius: 10, y: 4)
    }
}
