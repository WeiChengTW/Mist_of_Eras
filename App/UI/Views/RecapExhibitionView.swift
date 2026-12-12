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
    }

    @Environment(\.mistPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    let summary: RecapSummary
    let explorerName: String
    let progress: ExplorerProgress
    let landmarksCatalog: [HistoricalLandmark]

    @State private var currentIndex: Int = 0
    @State private var isHoldingPause: Bool = false
    @State private var shareImage: UIImage?
    @State private var isShowingShareSheet: Bool = false

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateFormat = "yyyy/MM/dd"
        return f
    }()

    public init(
        summary: RecapSummary,
        explorerName: String,
        progress: ExplorerProgress,
        landmarksCatalog: [HistoricalLandmark]
    ) {
        self.summary = summary
        self.explorerName = explorerName
        self.progress = progress
        self.landmarksCatalog = landmarksCatalog
    }

    private var periodClearedCells: [ExploredCell] {
        progress.exploredCells.values.filter { summary.interval.contains($0.firstExploredAt) }
    }

    /// Automatically skips galleries with no data for this period.
    private var activeGalleries: [GalleryKind] {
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
                            .accessibilityLabel("上一展廳")
                            .accessibilityAddTraits(.isButton)

                        Color.clear
                            .contentShape(Rectangle())
                            .frame(width: proxy.size.width * 0.70)
                            .onTapGesture { stepForward() }
                            .accessibilityLabel("下一展廳")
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
            if let shareImage {
                RecapShareSheet(items: [shareImage, "《時代迷霧》\(summary.periodLabel) — \(explorerName)"])
            }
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
                Text(currentGallery.hallTitle)
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)

                if isHoldingPause {
                    Text("· 已暫停")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }

                Spacer()

                Text("\(currentIndex + 1) / \(galleries.count)")
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
                    .accessibilityLabel("第 \(currentIndex + 1) 展廳，共 \(galleries.count) 廳")

                Button {
                    MistTheme.Haptics.lightTap()
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(palette.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("關閉特展")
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
                    Text("上一廳")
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
                        Text("下一廳")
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
                    Text("完成觀展")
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
        VStack(alignment: .leading, spacing: Space.xl) {
            Spacer(minLength: Space.xl)

            CinnabarSealView(
                titleTop: "時代迷霧",
                titleBottom: "年度特展",
                shape: .square,
                size: 72,
                animateDrop: !reduceMotion
            )

            VStack(alignment: .leading, spacing: Space.m) {
                Text(summary.periodLabel)
                    .font(MistType.display)
                    .foregroundStyle(palette.primaryText)

                Text("\(Self.dateFormatter.string(from: summary.interval.start)) — \(Self.dateFormatter.string(from: summary.interval.end))")
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)

                Text("策展探索者：\(explorerName)")
                    .font(MistType.headline)
                    .foregroundStyle(palette.secondaryText)
            }

            Divider().overlay(palette.subtleBorder)

            VStack(alignment: .leading, spacing: Space.s) {
                Text("本期共完成 \(summary.journeyCount) 趟真實步行與探索旅程，將所有撥開的迷霧、踏足的國度與解鎖的史蹟，整理為屬於你的專屬展覽。")
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
                    .lineSpacing(6)

                Text("輕點右側進入下一展廳 · 長按畫面可暫停")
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
                Text("雙腳丈量的大地")
                    .font(MistType.display)
                    .foregroundStyle(palette.primaryText)
                Text("每一公尺都是真實走出的痕跡")
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
            }

            VStack(alignment: .leading, spacing: Space.m) {
                Text("累積探索距離")
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
                Text(String(format: "%.1f 公里", km))
                    .font(MistType.display)
                    .foregroundStyle(palette.accent)
                    .accessibilityLabel(String(format: "累積探索距離 %.1f 公里", km))
                Text(summary.distanceComparisonText)
                    .font(MistType.body)
                    .foregroundStyle(palette.primaryText)

                Divider().overlay(palette.subtleBorder)

                Text("累積海拔爬升")
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
                Text("+\(Int(summary.totalElevationGainMeters.rounded())) 公尺")
                    .font(MistType.metric)
                    .foregroundStyle(palette.primaryText)
                    .accessibilityLabel("累積海拔爬升 \(Int(summary.totalElevationGainMeters.rounded())) 公尺")
                Text(summary.elevationComparisonText)
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)

                Divider().overlay(palette.subtleBorder)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("真實旅程")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text("\(summary.journeyCount) 趟")
                            .font(MistType.metricCompact)
                            .foregroundStyle(palette.primaryText)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("共完成 \(summary.journeyCount) 趟真實旅程")

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("活躍步行時數")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(String(format: "%.1f 小時", hours))
                            .font(MistType.metricCompact)
                            .foregroundStyle(palette.accent)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(String(format: "活躍步行時數 %.1f 小時", hours))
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
            Text("點亮的歷史版圖")
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("本期新撥開面積")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text(areaText)
                            .font(MistType.metric)
                            .foregroundStyle(palette.accent)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("新點亮迷霧格")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text("\(summary.newlyClearedCellCount) 格")
                            .font(MistType.metric)
                            .foregroundStyle(palette.primaryText)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("本期新撥開面積 \(areaText)，共新點亮 \(summary.newlyClearedCellCount) 個迷霧格")

                PeriodLitConstellationCanvas(cells: cells, dotColor: palette.accent, gridColor: palette.subtleBorder)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                    )
                    .accessibilityLabel("本期探索格點星圖，呈現 \(cells.count) 個新點亮位置分佈")
            }
            .padding(Space.l)
            .background(flatCard)
        }
    }

    // 4. New Countries & Cities
    private var newPlacesGallery: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text("本期新足跡")
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            Text("新增 \(summary.newCountries.count) 個國家、\(summary.newCities.count) 座城市")
                .font(MistType.title)
                .foregroundStyle(palette.accent)
                .accessibilityLabel("本期新足跡，新增 \(summary.newCountries.count) 個國家與 \(summary.newCities.count) 座城市")

            VStack(alignment: .leading, spacing: Space.m) {
                if !summary.newCountries.isEmpty {
                    Text("新踏足國家")
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedText)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Space.m) {
                            ForEach(summary.newCountries) { country in
                                VStack(spacing: Space.xs) {
                                    CinnabarSealView(
                                        titleTop: String(country.name.prefix(4)),
                                        titleBottom: country.countryCode,
                                        shape: .square,
                                        size: 52,
                                        animateDrop: false
                                    )
                                    Text(country.name)
                                        .font(MistType.caption.weight(.semibold))
                                        .foregroundStyle(palette.primaryText)
                                }
                            }
                        }
                    }
                }

                if !summary.newCountries.isEmpty && !summary.newCities.isEmpty {
                    Divider().overlay(palette.subtleBorder)
                }

                if !summary.newCities.isEmpty {
                    Text("新辨識城市")
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedText)

                    VStack(spacing: 0) {
                        ForEach(Array(summary.newCities.prefix(10).enumerated()), id: \.element.id) { idx, city in
                            HStack {
                                Text(city.name)
                                    .font(MistType.body.weight(.medium))
                                    .foregroundStyle(palette.primaryText)
                                Text(CountryResolver.localizedCountryName(for: city.countryCode))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                Spacer()
                                Text("\(city.visitDays) 天")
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
            Text("穿梭時代長廊")
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(spacing: Space.m) {
                ForEach(summary.eraDistribution) { item in
                    let fraction = Double(item.visitedCount) / Double(maxCount)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        HStack {
                            Text(item.era.displayName)
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                            Spacer()
                            Text("\(item.visitedCount) 座")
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
                    .accessibilityLabel("\(item.era.displayName)，本期造訪 \(item.visitedCount) 座古蹟")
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
                    Text("古蹟典藏錄")
                        .font(MistType.display)
                        .foregroundStyle(palette.primaryText)
                    Text("本期共親臨解鎖 \(summary.unlockedLandmarks.count) 座歷史古蹟")
                        .font(MistType.body)
                        .foregroundStyle(palette.secondaryText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: "史蹟",
                    titleBottom: "典藏印",
                    shape: .circular,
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
                            Text(landmark.name)
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                            Text("\(landmark.era.shortTitle) · \(landmark.city.isEmpty ? landmark.region : landmark.city)")
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                        }
                        Spacer()
                        Text(landmark.yearBuilt)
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
        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let slots = ["深夜", "清晨", "午後", "夜晚"]
        let maxCell = max(1, summary.weekdayTimeMatrix.flatMap { $0 }.max() ?? 1)

        return VStack(alignment: .leading, spacing: Space.l) {
            Text("你的探索節奏")
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            Text(summary.peakSlotDescription)
                .font(MistType.headline)
                .foregroundStyle(palette.accent)

            VStack(spacing: Space.s) {
                HStack(spacing: Space.xs) {
                    Text("")
                        .frame(width: 28)
                    ForEach(slots, id: \.self) { slot in
                        Text(slot)
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                            .frame(maxWidth: .infinity)
                    }
                }

                ForEach(0..<7, id: \.self) { day in
                    HStack(spacing: Space.xs) {
                        Text("週\(weekdays[day])")
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                            .frame(width: 28, alignment: .leading)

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
                                .accessibilityLabel("星期\(weekdays[day])\(slots[slot])，\(count) 趟")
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
            Text("榮譽與認證")
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("獲頒榮譽獎章")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text("\(summary.earnedMedals.count) 枚")
                            .font(MistType.metric)
                            .foregroundStyle(palette.accent)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("認證獎狀")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                        Text("\(summary.issuedCertificates.count) 張")
                            .font(MistType.metric)
                            .foregroundStyle(palette.primaryText)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("本期獲頒 \(summary.earnedMedals.count) 枚榮譽獎章與 \(summary.issuedCertificates.count) 張認證獎狀")

                if !summary.earnedMedals.isEmpty {
                    Divider().overlay(palette.subtleBorder)
                    ForEach(summary.earnedMedals.prefix(5)) { medal in
                        HStack(spacing: Space.m) {
                            Image(systemName: medal.iconName)
                                .font(MistType.headline)
                                .foregroundStyle(palette.accent)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(medal.title)
                                    .font(MistType.headline)
                                    .foregroundStyle(palette.primaryText)
                                Text(medal.tier.displayName)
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
            Text("行旅手札摘句")
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(spacing: Space.m) {
                ForEach(summary.featuredNotes.prefix(3)) { note in
                    let landmarkName = landmarksCatalog.first(where: { $0.id == note.landmarkID })?.name ?? "歷史古蹟"
                    VStack(alignment: .leading, spacing: Space.s) {
                        HStack {
                            Text(landmarkName)
                                .font(MistType.headline)
                                .foregroundStyle(palette.accent)
                            Spacer()
                            Text(note.mood)
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                        }

                        Text("「\(note.content)」")
                            .font(MistType.body)
                            .foregroundStyle(palette.primaryText)
                            .lineSpacing(5)

                        Text(Self.dateFormatter.string(from: note.updatedAt))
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
            Text("下一檔展覽預告")
                .font(MistType.display)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                Image(systemName: "safari")
                    .font(MistType.display)
                    .foregroundStyle(palette.accent)

                Text(summary.nextExhibitionPreview)
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                    .lineSpacing(5)

                Divider().overlay(palette.subtleBorder)

                Text("繼續走出門撥開未知的迷霧，每一趟真實步行都將自動納入下一期特展館藏。")
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
            }
            .padding(Space.xl)
            .background(flatCard)
        }
    }

    // 11. 9:16 Shareable Museum Poster Card
    private var shareCardGallery: some View {
        VStack(spacing: Space.l) {
            posterCardContent
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                .frame(maxWidth: 320)

            Button {
                MistTheme.Haptics.mediumImpact()
                exportPosterAndShare()
            } label: {
                HStack(spacing: Space.s) {
                    Image(systemName: "square.and.arrow.up.fill")
                    Text("匯出 9:16 高清特展紀念海報")
                        .font(MistType.headline)
                }
                .foregroundStyle(palette.accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.accent))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("recap_export_share_button")
        }
        .frame(maxWidth: .infinity)
    }

    private var posterCardContent: some View {
        let km = summary.totalDistanceMeters / 1_000.0
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text("MIST OF ERAS")
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
                Spacer()
                Text(Self.dateFormatter.string(from: summary.interval.end))
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
            }

            Text(summary.periodLabel)
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            Text("探索者：\(explorerName)")
                .font(MistType.caption)
                .foregroundStyle(palette.secondaryText)

            Divider().overlay(palette.subtleBorder)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.m) {
                posterStat(label: "總距離", value: String(format: "%.1f km", km))
                posterStat(label: "總爬升", value: "+\(Int(summary.totalElevationGainMeters.rounded())) m")
                posterStat(label: "新國家／城市", value: "\(summary.newCountries.count) 國 \(summary.newCities.count) 城")
                posterStat(label: "解鎖古蹟", value: "\(summary.unlockedLandmarks.count) 座")
            }

            Spacer(minLength: Space.s)

            Divider().overlay(palette.subtleBorder)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.distanceComparisonText)
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(2)
                    Text("時代迷霧 · 歷史探索特展")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: "時代迷霧",
                    titleBottom: "特展認證",
                    shape: .square,
                    size: 48,
                    animateDrop: false
                )
            }
        }
        .padding(Space.xl)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.accent.opacity(0.45), lineWidth: 1))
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

    @MainActor
    private func exportPosterAndShare() {
        #if canImport(UIKit)
        let exportView = posterCardContent
            .environment(\.mistPalette, palette)
            .frame(width: 360, height: 640)
            .padding(20)
            .background(palette.backgroundMid)

        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            shareImage = image
            isShowingShareSheet = true
        }
        #endif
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

#if canImport(UIKit)
private struct RecapShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
