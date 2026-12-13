import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 直式全螢幕 11 展廳探索回顧「特展」（點左上一廳、點右下一廳、長按暫停、自動略過空展廳、Reduce Motion 靜態呈現、3x 9:16 分享卡）
public struct RecapExhibitionView: View {
    public enum GalleryKind: Int, CaseIterable, Identifiable {
        case cover = 1
        case footprint = 2
        case litMap = 3
        case newPlaces = 4
        case eraCorridor = 5
        case landmarks = 6
        case rhythm = 7
        case honors = 8
        case notes = 9
        case nextExhibition = 10
        case shareCard = 11

        public var id: Int { rawValue }

        public var hallTitle: String {
            switch self {
            case .cover: return "第一展廳 · 序幕"
            case .footprint: return "第二展廳 · 足跡尺度"
            case .litMap: return "第三展廳 · 點亮版圖"
            case .newPlaces: return "第四展廳 · 新國家與城市"
            case .eraCorridor: return "第五展廳 · 時代長廊"
            case .landmarks: return "第六展廳 · 古蹟典藏"
            case .rhythm: return "第七展廳 · 探索節奏"
            case .honors: return "第八展廳 · 榮譽印記"
            case .notes: return "第九展廳 · 手札摘句"
            case .nextExhibition: return "第十展廳 · 下檔預告"
            case .shareCard: return "第十一展廳 · 典藏紀念海報"
            }
        }

        public func hallTitle(for lang: AppLanguage) -> String {
            L10n.tr(hallTitle, lang: lang)
        }
    }

    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    let summary: RecapSummary
    let explorerName: String
    let progress: ExplorerProgress
    let landmarksCatalog: [HistoricalLandmark]

    @State private var currentIndex: Int = 0
    @State private var isHoldingPause: Bool = false
    @State private var selectedShareFormat: SocialShareFormat = .story9x16
    @State private var shareItems: [Any] = []
    @State private var shareStatusMessage: String?
    @State private var isShowingShareSheet: Bool = false

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        f.dateFormat = "yyyy/MM/dd"
        return f.string(from: date)
    }

    public init(
        summary: RecapSummary,
        explorerName: String,
        progress: ExplorerProgress,
        landmarksCatalog: [HistoricalLandmark],
        initialGalleryKind: GalleryKind? = nil
    ) {
        self.summary = summary
        self.explorerName = explorerName
        self.progress = progress
        self.landmarksCatalog = landmarksCatalog
        let galleries = Self.computeActiveGalleries(for: summary)
        if let initialGalleryKind, let idx = galleries.firstIndex(of: initialGalleryKind) {
            _currentIndex = State(initialValue: idx)
        } else {
            _currentIndex = State(initialValue: 0)
        }
    }

    private var periodClearedCells: [ExploredCell] {
        progress.exploredCells.values.filter { summary.interval.contains($0.firstExploredAt) }
    }

    /// Automatically skips galleries with no data for this period.
    private var activeGalleries: [GalleryKind] {
        Self.computeActiveGalleries(for: summary)
    }

    private static func computeActiveGalleries(for summary: RecapSummary) -> [GalleryKind] {
        var result: [GalleryKind] = [.cover, .footprint]
        if summary.newlyClearedCellCount > 0 {
            result.append(.litMap)
        }
        if !summary.newCountries.isEmpty || !summary.newCities.isEmpty {
            result.append(.newPlaces)
        }
        if !summary.eraDistribution.isEmpty {
            result.append(.eraCorridor)
        }
        if !summary.unlockedLandmarks.isEmpty {
            result.append(.landmarks)
        }
        if summary.journeyCount > 0 {
            result.append(.rhythm)
        }
        if !summary.earnedMedals.isEmpty || !summary.issuedCertificates.isEmpty {
            result.append(.honors)
        }
        if !summary.featuredNotes.isEmpty {
            result.append(.notes)
        }
        result.append(.nextExhibition)
        result.append(.shareCard)
        return result
    }

    private var currentGallery: GalleryKind {
        let galleries = activeGalleries
        guard !galleries.isEmpty else { return .cover }
        return galleries[min(max(0, currentIndex), galleries.count - 1)]
    }

    public var body: some View {
        let galleries = activeGalleries

        ZStack {
            palette.backgroundMid.ignoresSafeArea()

            // Tap zones (left 30% previous, right 70% next) + long press to pause
            if currentGallery != .shareCard {
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: proxy.size.width * 0.30)
                            .onTapGesture { stepBackward() }
                            .accessibilityLabel(L10n.tr("上一展廳", lang: lang))
                            .accessibilityAddTraits(.isButton)

                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: proxy.size.width * 0.70)
                            .onTapGesture { stepForward() }
                            .accessibilityLabel(L10n.tr("下一展廳", lang: lang))
                            .accessibilityAddTraits(.isButton)
                    }
                    .onLongPressGesture(minimumDuration: 0.25, pressing: { pressing in
                        isHoldingPause = pressing
                    }, perform: {})
                }
                .ignoresSafeArea()
            }

            VStack(spacing: Space.l) {
                topExhibitionBar(galleries: galleries)

                ScrollView(showsIndicators: false) {
                    galleryContent(for: currentGallery)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Space.l)
                        .padding(.vertical, Space.m)
                }

                bottomNavigationBar(total: galleries.count)
                    .padding(.horizontal, Space.l)
                    .padding(.bottom, Space.l)
            }
        }
        .sheet(isPresented: $isShowingShareSheet) {
            #if canImport(UIKit)
            if !shareItems.isEmpty {
                SocialActivityShareSheet(items: shareItems)
            }
            #endif
        }
        .accessibilityIdentifier("recap_exhibition_view")
    }

    // MARK: - Top Progress Bar & Close Button

    private func topExhibitionBar(galleries: [GalleryKind]) -> some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.xs) {
                ForEach(Array(galleries.enumerated()), id: \.element.id) { idx, _ in
                    Capsule()
                        .fill(idx <= currentIndex ? palette.accent : palette.mistVeil)
                        .frame(height: 3)
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.s)

            HStack {
                Text(currentGallery.hallTitle(for: lang))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)

                if isHoldingPause {
                    Text(L10n.tr("· 已暫停", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }

                Spacer()

                Text("\(currentIndex + 1) / \(galleries.count)")
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
                    .accessibilityLabel(L10n.fmt("第 %d 展廳，共 %d 廳", lang: lang, currentIndex + 1, galleries.count))

                Button {
                    MistTheme.Haptics.lightTap()
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(palette.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("關閉特展", lang: lang))
                .accessibilityIdentifier("recap_close_button")
            }
            .padding(.horizontal, Space.l)
        }
    }

    private func bottomNavigationBar(total: Int) -> some View {
        HStack(spacing: Space.m) {
            Button {
                stepBackward()
            } label: {
                HStack(spacing: Space.xs) {
                    Image(systemName: "chevron.left")
                    Text(L10n.tr("上一廳", lang: lang))
                }
                .font(MistType.caption.weight(.semibold))
                .foregroundStyle(currentIndex > 0 ? palette.primaryText : palette.mutedText)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
                .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .disabled(currentIndex == 0)
            .accessibilityIdentifier("recap_prev_button")

            Spacer()

            if currentIndex < total - 1 {
                Button {
                    stepForward()
                } label: {
                    HStack(spacing: Space.xs) {
                        Text(L10n.tr("下一廳", lang: lang))
                        Image(systemName: "chevron.right")
                    }
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, Space.l)
                    .padding(.vertical, Space.m)
                    .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.accent))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recap_next_button")
            } else {
                Button {
                    MistTheme.Haptics.lightTap()
                    dismiss()
                } label: {
                    Text(L10n.tr("完成觀展", lang: lang))
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, Space.l)
                        .padding(.vertical, Space.m)
                        .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.accent))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recap_finish_button")
            }
        }
    }

    private func stepBackward() {
        guard currentIndex > 0 else { return }
        MistTheme.Haptics.lightTap()
        if reduceMotion {
            currentIndex -= 1
        } else {
            withAnimation(.snappy(duration: 0.24)) { currentIndex -= 1 }
        }
    }

    private func stepForward() {
        let maxIdx = max(0, activeGalleries.count - 1)
        guard currentIndex < maxIdx else { return }
        MistTheme.Haptics.lightTap()
        if reduceMotion {
            currentIndex += 1
        } else {
            withAnimation(.snappy(duration: 0.24)) { currentIndex += 1 }
        }
    }

    // MARK: - 11 Galleries Content

    @ViewBuilder
    private func galleryContent(for kind: GalleryKind) -> some View {
        switch kind {
        case .cover:
            coverGallery
        case .footprint:
            footprintGallery
        case .litMap:
            litMapGallery
        case .newPlaces:
            newPlacesGallery
        case .eraCorridor:
            eraCorridorGallery
        case .landmarks:
            landmarksGallery
        case .rhythm:
            rhythmGallery
        case .honors:
            honorsGallery
        case .notes:
            notesGallery
        case .nextExhibition:
            nextExhibitionGallery
        case .shareCard:
            shareCardGallery
        }
    }

    // 1. Cover
    private var coverGallery: some View {
        let isAnnual = summary.interval.duration / 86_400.0 >= 300
        return VStack(alignment: .leading, spacing: Space.xl) {
            Spacer(minLength: Space.xl)

            CinnabarSealView(
                titleTop: L10n.tr("時代迷霧", lang: lang),
                titleBottom: L10n.tr(isAnnual ? "年度特展" : "季度特展", lang: lang),
                grade: .passportStamp,
                size: 72,
                animateDrop: !reduceMotion
            )

            VStack(alignment: .leading, spacing: Space.m) {
                Text(summary.localizedPeriodLabel(for: lang))
                    .font(MistType.display)
                    .foregroundStyle(palette.primaryText)

                Text("\(formattedDate(summary.interval.start)) — \(formattedDate(summary.interval.end))")
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)

                Text(L10n.fmt("策展探索者：%@", lang: lang, explorerName))
                    .font(MistType.headline)
                    .foregroundStyle(palette.secondaryText)
            }

            Divider().overlay(palette.subtleBorder)

            VStack(alignment: .leading, spacing: Space.s) {
                Text(L10n.fmt("本期共完成 %d 趟真實步行與探索旅程，將所有撥開的迷霧、踏足的國度與解鎖的史蹟，整理為屬於你的專屬展覽。", lang: lang, summary.journeyCount))
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
                    .lineSpacing(6)

                Text(L10n.tr("輕點右側進入下一展廳 · 長按畫面可暫停", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }
        }
        .padding(Space.xl)
        .background(flatCard)
    }

    // 2. Footprint Metaphors
    private var footprintGallery: some View {
        let km = summary.totalDistanceMeters / 1_000.0
        let hours = summary.totalActiveDurationSeconds / 3_600.0

        return VStack(alignment: .leading, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(L10n.tr("雙腳丈量的大地", lang: lang))
                    .font(MistType.display)
                    .foregroundStyle(palette.primaryText)
                Text(L10n.tr("每一公尺都是真實走出的痕跡", lang: lang))
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
            }

            VStack(alignment: .leading, spacing: Space.m) {
                Text(L10n.tr("累積探索距離", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
                Text(L10n.fmt("%.1f 公里", lang: lang, km))
                    .font(MistType.display)
                    .foregroundStyle(palette.accent)
                    .accessibilityLabel(L10n.fmt("累積探索距離 %.1f 公里", lang: lang, km))
                Text(summary.localizedDistanceComparison(for: lang))
                    .font(MistType.body)
                    .foregroundStyle(palette.primaryText)

                Divider().overlay(palette.subtleBorder)

                Text(L10n.tr("累積海拔爬升", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
                Text(L10n.fmt("+%d 公尺", lang: lang, Int(summary.totalElevationGainMeters.rounded())))
                    .font(MistType.metric)
                    .foregroundStyle(palette.primaryText)
                    .accessibilityLabel(L10n.fmt("累積海拔爬升 %d 公尺", lang: lang, Int(summary.totalElevationGainMeters.rounded())))
                Text(summary.localizedElevationComparison(for: lang))
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)

                if summary.flightCount > 0 {
                    Divider().overlay(palette.subtleBorder)

                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.tr("跨海飛行航線（獨立計量，不計入步行）", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                            Text(L10n.fmt("跨海航線 %1$d 趟 · %2$.0f km", lang: lang, summary.flightCount, summary.totalFlightDistanceMeters / 1_000.0))
                                .font(MistType.metricCompact)
                                .foregroundStyle(palette.accent)
                        }
                        Spacer()
                        Image(systemName: "airplane")
                            .font(MistType.body)
                            .foregroundStyle(palette.accent)
                    }
                }

                Divider().overlay(palette.subtleBorder)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("真實旅程", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(L10n.fmt("%d 趟", lang: lang, summary.journeyCount))
                            .font(MistType.metricCompact)
                            .foregroundStyle(palette.primaryText)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(L10n.fmt("共完成 %d 趟真實旅程", lang: lang, summary.journeyCount))

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(L10n.tr("活躍步行時數", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(L10n.fmt("%.1f 小時", lang: lang, hours))
                            .font(MistType.metricCompact)
                            .foregroundStyle(palette.accent)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(L10n.fmt("活躍步行時數 %.1f 小時", lang: lang, hours))
                }
            }
            .padding(Space.l)
            .background(flatCard)
        }
    }

    // 3. Lit Map
    private var litMapGallery: some View {
        let cells = periodClearedCells
        let areaText: String = {
            let area = summary.exploredAreaSquareMetersInPeriod
            if area >= 1_000_000 {
                return String(format: "%.2f km²", area / 1_000_000.0)
            } else if area >= 10_000 {
                return String(format: "%.1fK m²", area / 1_000.0)
            }
            return String(format: "%.0f m²", area)
        }()

        return VStack(alignment: .leading, spacing: Space.l) {
            Text(L10n.tr("點亮的歷史版圖", lang: lang))
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("本期新撥開面積", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(areaText)
                            .font(MistType.metric)
                            .foregroundStyle(palette.accent)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(L10n.tr("新點亮迷霧格", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(L10n.fmt("%d 格", lang: lang, summary.newlyClearedCellCount))
                            .font(MistType.metric)
                            .foregroundStyle(palette.primaryText)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L10n.fmt("本期新撥開面積 %@，共新點亮 %d 個迷霧格", lang: lang, areaText, summary.newlyClearedCellCount))

                PeriodLitConstellationCanvas(cells: cells, dotColor: palette.accent, gridColor: palette.subtleBorder)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                    )
                    .accessibilityLabel(L10n.fmt("本期探索格點星圖，呈現 %d 個新點亮位置分佈", lang: lang, cells.count))
            }
            .padding(Space.l)
            .background(flatCard)
        }
    }

    // 4. New Countries & Cities
    private var newPlacesGallery: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text(L10n.tr("本期新足跡", lang: lang))
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            Text(L10n.fmt("新增 %d 個國家、%d 座城市", lang: lang, summary.newCountries.count, summary.newCities.count))
                .font(MistType.title)
                .foregroundStyle(palette.accent)
                .accessibilityLabel(L10n.fmt("本期新足跡，新增 %d 個國家與 %d 座城市", lang: lang, summary.newCountries.count, summary.newCities.count))

            VStack(alignment: .leading, spacing: Space.m) {
                if !summary.newCountries.isEmpty {
                    Text(L10n.tr("新踏足國家", lang: lang))
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedText)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Space.m) {
                            ForEach(summary.newCountries) { country in
                                let locCountry = CountryResolver.localizedCountryName(for: country.countryCode, language: lang)
                                VStack(spacing: Space.xs) {
                                    CinnabarSealView(
                                        titleTop: String(locCountry.prefix(4)),
                                        titleBottom: country.countryCode,
                                        grade: .passportStamp,
                                        size: 52,
                                        animateDrop: false
                                    )
                                    Text(locCountry)
                                        .font(MistType.caption.weight(.semibold))
                                        .foregroundStyle(palette.primaryText)
                                }
                            }
                        }
                    }
                }

                if !summary.flightRouteLabels.isEmpty {
                    Divider().overlay(palette.subtleBorder)

                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(L10n.fmt("本期跨海航線（%1$d 趟 · %2$.0f km）", lang: lang, summary.flightCount, summary.totalFlightDistanceMeters / 1_000.0))
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.mutedText)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Space.s) {
                                ForEach(summary.flightRouteLabels.prefix(8), id: \.self) { label in
                                    Text(label)
                                        .font(MistType.mono)
                                        .foregroundStyle(palette.accent)
                                        .padding(.horizontal, Space.s)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(palette.elevatedSurface))
                                        .overlay(Capsule().strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                                }
                            }
                        }
                    }
                }

                if !summary.newCountries.isEmpty && !summary.newCities.isEmpty {
                    Divider().overlay(palette.subtleBorder)
                }

                if !summary.newCities.isEmpty {
                    Text(L10n.tr("新辨識城市", lang: lang))
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedText)

                    VStack(spacing: 0) {
                        ForEach(Array(summary.newCities.prefix(10).enumerated()), id: \.element.id) { idx, city in
                            let displayCity = city.countryCode.uppercased() == "TW" ? L10n.tr(city.name, lang: lang) : city.name
                            HStack {
                                Text(displayCity)
                                    .font(MistType.body.weight(.medium))
                                    .foregroundStyle(palette.primaryText)
                                Text(CountryResolver.localizedCountryName(for: city.countryCode, language: lang))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                Spacer()
                                Text(L10n.fmt("%d 天", lang: lang, city.visitDays))
                                    .font(MistType.metricCompact)
                                    .foregroundStyle(palette.accent)
                            }
                            .padding(.vertical, Space.s)

                            if idx < min(summary.newCities.count, 10) - 1 {
                                Divider().overlay(palette.subtleBorder)
                            }
                        }
                    }
                }
            }
            .padding(Space.l)
            .background(flatCard)
        }
    }

    // 5. Era Corridor
    private var eraCorridorGallery: some View {
        let maxCount = max(1, summary.eraDistribution.map(\.visitedCount).max() ?? 1)
        return VStack(alignment: .leading, spacing: Space.l) {
            Text(L10n.tr("穿梭時代長廊", lang: lang))
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(spacing: Space.m) {
                ForEach(summary.eraDistribution) { item in
                    let fraction = Double(item.visitedCount) / Double(maxCount)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        HStack {
                            Text(item.era.displayName(for: lang))
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                            Spacer()
                            Text(L10n.fmt("%d 座", lang: lang, item.visitedCount))
                                .font(MistType.metricCompact)
                                .foregroundStyle(palette.accent)
                        }

                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.mistVeil)
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: max(8, proxy.size.width * fraction))
                            }
                        }
                        .frame(height: 6)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(L10n.fmt("%@，本期造訪 %d 座古蹟", lang: lang, item.era.displayName(for: lang), item.visitedCount))
                }
            }
            .padding(Space.l)
            .background(flatCard)
        }
    }

    // 6. Landmarks Collection (Cinnabar Seal Animation)
    private var landmarksGallery: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(L10n.tr("古蹟典藏錄", lang: lang))
                        .font(MistType.display)
                        .foregroundStyle(palette.primaryText)
                    Text(L10n.fmt("本期共親臨解鎖 %d 座歷史古蹟", lang: lang, summary.unlockedLandmarks.count))
                        .font(MistType.body)
                        .foregroundStyle(palette.secondaryText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: L10n.tr("史蹟", lang: lang),
                    titleBottom: L10n.tr("典藏印", lang: lang),
                    grade: .nationalMonument,
                    size: 58,
                    animateDrop: !reduceMotion
                )
            }

            VStack(spacing: 0) {
                ForEach(Array(summary.unlockedLandmarks.prefix(8).enumerated()), id: \.element.id) { idx, landmark in
                    HStack(spacing: Space.m) {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 6, height: 6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(landmark.localizedName(for: lang))
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                            Text("\(landmark.era.shortTitle(for: lang)) · \(landmark.city.isEmpty ? landmark.localizedCountry(for: lang) : L10n.tr(landmark.city, lang: lang))")
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                        }
                        Spacer()
                        Text(landmark.localizedYearBuilt(for: lang))
                            .font(MistType.editorialNumber)
                            .foregroundStyle(palette.accent)
                    }
                    .padding(.vertical, Space.m)

                    if idx < min(summary.unlockedLandmarks.count, 8) - 1 {
                        Divider().overlay(palette.subtleBorder)
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .background(flatCard)
        }
    }

    // 7. Exploration Rhythm (7×4 Weekday × Time-of-Day Heatmap)
    private var rhythmGallery: some View {
        let weekdays = ["週日", "週一", "週二", "週三", "週四", "週五", "週六"]
        let slots = ["深夜", "清晨", "午後", "夜晚"]
        let maxCell = max(1, summary.weekdayTimeMatrix.flatMap { $0 }.max() ?? 1)

        return VStack(alignment: .leading, spacing: Space.l) {
            Text(L10n.tr("你的探索節奏", lang: lang))
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            Text(summary.localizedPeakSlotDescription(for: lang))
                .font(MistType.headline)
                .foregroundStyle(palette.accent)

            VStack(spacing: Space.s) {
                HStack(spacing: Space.xs) {
                    Text("")
                        .frame(width: 34)
                    ForEach(slots, id: \.self) { slot in
                        Text(L10n.tr(slot, lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                            .frame(maxWidth: .infinity)
                    }
                }

                ForEach(0..<7, id: \.self) { day in
                    HStack(spacing: Space.xs) {
                        Text(L10n.tr(weekdays[day], lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                            .frame(width: 34, alignment: .leading)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        ForEach(0..<4, id: \.self) { slot in
                            let count = (day < summary.weekdayTimeMatrix.count && slot < summary.weekdayTimeMatrix[day].count)
                                ? summary.weekdayTimeMatrix[day][slot]
                                : 0
                            let intensity = Double(count) / Double(maxCell)
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(count > 0 ? palette.accent.opacity(0.18 + intensity * 0.78) : palette.elevatedSurface)
                                .frame(height: 28)
                                .overlay(
                                    Text(count > 0 ? "\(count)" : "")
                                        .font(MistType.caption.monospacedDigit())
                                        .foregroundStyle(intensity > 0.55 ? palette.accentForeground : palette.primaryText)
                                )
                                .accessibilityLabel(L10n.fmt("%@ %@，%d 趟", lang: lang, L10n.tr(weekdays[day], lang: lang), L10n.tr(slots[slot], lang: lang), count))
                        }
                    }
                }
            }
            .padding(Space.l)
            .background(flatCard)
        }
    }

    // 8. Honors (Medals & Certificates)
    private var honorsGallery: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text(L10n.tr("榮譽與認證", lang: lang))
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("獲頒榮譽獎章", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(L10n.fmt("%d 枚", lang: lang, summary.earnedMedals.count))
                            .font(MistType.metric)
                            .foregroundStyle(palette.accent)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(L10n.tr("認證獎狀", lang: lang))
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(L10n.fmt("%d 張", lang: lang, summary.issuedCertificates.count))
                            .font(MistType.metric)
                            .foregroundStyle(palette.primaryText)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L10n.fmt("本期獲頒 %d 枚榮譽獎章與 %d 張認證獎狀", lang: lang, summary.earnedMedals.count, summary.issuedCertificates.count))

                if !summary.earnedMedals.isEmpty {
                    Divider().overlay(palette.subtleBorder)
                    ForEach(summary.earnedMedals.prefix(5)) { medal in
                        HStack(spacing: Space.m) {
                            Image(systemName: medal.iconName)
                                .font(MistType.headline)
                                .foregroundStyle(palette.accent)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(medal.localizedTitle(for: lang))
                                    .font(MistType.headline)
                                    .foregroundStyle(palette.primaryText)
                                Text(medal.tier.displayName(for: lang))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                            }
                            Spacer()
                        }
                    }
                }
            }
            .padding(Space.l)
            .background(flatCard)
        }
    }

    // 9. Travel Journal Excerpts
    private var notesGallery: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text(L10n.tr("行旅手札摘句", lang: lang))
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(spacing: Space.m) {
                ForEach(summary.featuredNotes.prefix(3)) { note in
                    let landmarkName = landmarksCatalog.first(where: { $0.id == note.landmarkID })?.localizedName(for: lang) ?? L10n.tr("歷史古蹟", lang: lang)
                    VStack(alignment: .leading, spacing: Space.s) {
                        HStack {
                            Text(landmarkName)
                                .font(MistType.headline)
                                .foregroundStyle(palette.accent)
                            Spacer()
                            Text(L10n.tr(note.mood, lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                        }

                        Text(L10n.fmt("「%@」", lang: lang, note.content))
                            .font(MistType.body)
                            .foregroundStyle(palette.primaryText)
                            .lineSpacing(5)

                        Text(formattedDate(note.updatedAt))
                            .font(MistType.mono)
                            .foregroundStyle(palette.mutedText)
                    }
                    .padding(Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(flatCard)
                }
            }
        }
    }

    // 10. Next Exhibition Preview
    private var nextExhibitionGallery: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text(L10n.tr("下一檔展覽預告", lang: lang))
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                Image(systemName: "safari")
                    .font(MistType.display)
                    .foregroundStyle(palette.accent)

                Text(summary.localizedNextExhibitionPreview(for: lang, progress: progress, landmarks: landmarksCatalog))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                    .lineSpacing(5)

                Divider().overlay(palette.subtleBorder)

                Text(L10n.tr("繼續走出門撥開未知的迷霧，每一趟真實步行都將自動納入下一期特展館藏。", lang: lang))
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
            }
            .padding(Space.xl)
            .background(flatCard)
        }
    }

    // 11. Multi-Format Shareable Museum Poster & Transparent Sticker Card
    private var shareCardGallery: some View {
        VStack(spacing: Space.m) {
            SocialShareFormatPicker(selectedFormat: $selectedShareFormat)

            ZStack {
                if selectedShareFormat.isTransparent {
                    TransparencyCheckerboardBackground()
                    recapTransparentStickerContent
                        .padding(Space.m)
                } else {
                    palette.backgroundMid
                    posterCardContent(isCompact: selectedShareFormat == .square1x1 || selectedShareFormat == .post4x5)
                        .padding(Space.xs)
                }
            }
            .aspectRatio(selectedShareFormat.aspectRatio, contentMode: .fit)
            .frame(maxWidth: selectedShareFormat == .story9x16 ? 270 : 320)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )

            if let shareStatusMessage {
                HStack(spacing: Space.s) {
                    Circle()
                        .fill(palette.secondaryAccent)
                        .frame(width: 6, height: 6)
                    Text(shareStatusMessage)
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.primaryText)
                }
                .padding(.horizontal, Space.m)
                .padding(.vertical, Space.xs + 2)
                .background(Capsule().fill(palette.surface))
                .overlay(Capsule().strokeBorder(palette.subtleBorder, lineWidth: 0.5))
            }

            SocialShareActionButtons(
                onShareInstagram: { shareRecapToInstagram() },
                onShareOther: { shareRecapViaSystemSheet() }
            )
        }
        .frame(maxWidth: .infinity)
        .onChange(of: selectedShareFormat) { _, _ in
            shareStatusMessage = nil
        }
    }

    private var recapTransparentStickerContent: some View {
        let km = summary.totalDistanceMeters / 1_000.0
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MIST OF ERAS")
                        .font(MistType.mono)
                        .foregroundStyle(palette.accent)
                    Text(summary.localizedPeriodLabel(for: lang))
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: L10n.tr("時代迷霧", lang: lang),
                    titleBottom: L10n.tr("特展認證", lang: lang),
                    grade: .passportStamp,
                    size: 48,
                    animateDrop: false
                )
            }

            HStack(spacing: Space.m) {
                posterStat(label: L10n.tr("總距離", lang: lang), value: String(format: "%.1f km", km))
                posterStat(label: L10n.tr("解鎖古蹟", lang: lang), value: L10n.fmt("%d 座", lang: lang, summary.unlockedLandmarks.count))
                posterStat(label: L10n.tr("新國家／城市", lang: lang), value: L10n.fmt("%d 國", lang: lang, summary.newCountries.count))
            }

            Text(L10n.fmt("探索者：%@", lang: lang, explorerName))
                .font(MistType.caption.weight(.semibold))
                .foregroundStyle(palette.secondaryText)
        }
        .padding(Space.m)
        .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.16), radius: 3, y: 1)
    }

    private func posterCardContent(isCompact: Bool) -> some View {
        let km = summary.totalDistanceMeters / 1_000.0
        return VStack(alignment: .leading, spacing: isCompact ? Space.s : Space.m) {
            HStack {
                Text("MIST OF ERAS")
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
                Spacer()
                Text(formattedDate(summary.interval.end))
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
            }

            Text(summary.localizedPeriodLabel(for: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            Text(L10n.fmt("探索者：%@", lang: lang, explorerName))
                .font(MistType.caption)
                .foregroundStyle(palette.secondaryText)

            Divider().overlay(palette.subtleBorder)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: isCompact ? Space.s : Space.m) {
                posterStat(label: L10n.tr("總距離", lang: lang), value: String(format: "%.1f km", km))
                posterStat(label: L10n.tr("總爬升", lang: lang), value: "+\(Int(summary.totalElevationGainMeters.rounded())) m")
                posterStat(label: L10n.tr("新國家／城市", lang: lang), value: L10n.fmt("%d 國 %d 城", lang: lang, summary.newCountries.count, summary.newCities.count))
                posterStat(label: L10n.tr("解鎖古蹟", lang: lang), value: L10n.fmt("%d 座", lang: lang, summary.unlockedLandmarks.count))
            }

            Spacer(minLength: Space.xs)

            Divider().overlay(palette.subtleBorder)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.localizedDistanceComparison(for: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(2)
                    Text(L10n.tr("時代迷霧 · 歷史探索特展", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: L10n.tr("時代迷霧", lang: lang),
                    titleBottom: L10n.tr("特展認證", lang: lang),
                    grade: .passportStamp,
                    size: isCompact ? 42 : 48,
                    animateDrop: false
                )
            }
        }
        .padding(isCompact ? Space.l : Space.xl)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.accent.opacity(0.45), lineWidth: 1))
    }

    @ViewBuilder
    private func exportableRecapContent(for format: SocialShareFormat) -> some View {
        if format.isTransparent {
            recapTransparentStickerContent
        } else {
            posterCardContent(isCompact: format == .square1x1 || format == .post4x5)
        }
    }

    private var recapShareCaption: String {
        let kmText = String(format: "%.1f", summary.totalDistanceMeters / 1_000.0)
        return L10n.fmt(
            "我的「時代迷霧」%@探索回顧：%@ 公里・%lld 座古蹟！",
            lang: lang,
            summary.localizedPeriodLabel(for: lang),
            kmText,
            Int64(summary.unlockedLandmarks.count)
        )
    }

    @MainActor
    private func shareRecapToInstagram() {
        guard let pngData = SocialShareService.renderPNGData(
            content: exportableRecapContent(for: selectedShareFormat),
            format: selectedShareFormat,
            palette: palette,
            language: lang
        ) else { return }

        let hex = SocialShareService.backdropHexColors(for: palette)
        let result = SocialShareService.shareToInstagramStories(
            pngData: pngData,
            format: selectedShareFormat,
            topHex: hex.top,
            bottomHex: hex.bottom
        )
        switch result {
        case .opened:
            shareStatusMessage = L10n.tr("正在開啟 Instagram 限時動態…", lang: lang)
        case .notInstalled, .failed:
            shareStatusMessage = L10n.tr("未偵測到 Instagram，已切換為系統分享", lang: lang)
            presentRecapActivitySheet(with: pngData)
        }
    }

    @MainActor
    private func shareRecapViaSystemSheet() {
        guard let pngData = SocialShareService.renderPNGData(
            content: exportableRecapContent(for: selectedShareFormat),
            format: selectedShareFormat,
            palette: palette,
            language: lang
        ) else { return }
        presentRecapActivitySheet(with: pngData)
    }

    @MainActor
    private func presentRecapActivitySheet(with pngData: Data) {
        if let fileURL = SocialShareService.writeTemporaryPNG(pngData, prefix: "MistOfEras_Recap", format: selectedShareFormat) {
            shareItems = [fileURL, recapShareCaption]
        } else {
            #if canImport(UIKit)
            if let image = UIImage(data: pngData) {
                shareItems = [image, recapShareCaption]
            }
            #endif
        }
        isShowingShareSheet = !shareItems.isEmpty
    }

    private func posterStat(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(MistType.caption)
                .foregroundStyle(palette.mutedText)
            Text(value)
                .font(MistType.metricCompact)
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var flatCard: some View {
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            .fill(palette.surface)
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )
    }
}

/// 極簡點亮格點星圖畫布（呈現本期新撥開的探索區域輪廓）
private struct PeriodLitConstellationCanvas: View {
    let cells: [ExploredCell]
    let dotColor: Color
    let gridColor: Color

    var body: some View {
        Canvas { context, size in
            // Subtle cartographic grid lines
            let step: CGFloat = 32
            var gridPath = Path()
            var x: CGFloat = step
            while x < size.width {
                gridPath.move(to: CGPoint(x: x, y: 0))
                gridPath.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = step
            while y < size.height {
                gridPath.move(to: CGPoint(x: 0, y: y))
                gridPath.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            context.stroke(gridPath, with: .color(gridColor.opacity(0.6)), lineWidth: 0.5)

            guard !cells.isEmpty else { return }
            let coords = cells.prefix(1_200).map { $0.key.centerCoordinate }
            let minLat = coords.map(\.latitude).min() ?? 0
            let maxLat = coords.map(\.latitude).max() ?? 1
            let minLon = coords.map(\.longitude).min() ?? 0
            let maxLon = coords.map(\.longitude).max() ?? 1
            let latSpan = max(0.002, maxLat - minLat)
            let lonSpan = max(0.002, maxLon - minLon)
            let pad: CGFloat = 20
            let drawW = max(1, size.width - pad * 2)
            let drawH = max(1, size.height - pad * 2)

            for coord in coords {
                let nx = (coord.longitude - minLon) / lonSpan
                let ny = (maxLat - coord.latitude) / latSpan
                let px = pad + CGFloat(nx) * drawW
                let py = pad + CGFloat(ny) * drawH
                let rect = CGRect(x: px - 2.5, y: py - 2.5, width: 5, height: 5)
                context.fill(Path(ellipseIn: rect), with: .color(dotColor.opacity(0.85)))
            }
        }
    }
}
