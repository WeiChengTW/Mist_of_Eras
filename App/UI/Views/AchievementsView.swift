import SwiftUI
import MistCore

/// 獎章、獎狀與足跡護照館（克制博物館風：頂部探索特展入口＋典藏室、三段切換獎章／獎狀／足跡護照、單層平面卡片與 Dynamic Type）
public struct AchievementsView: View {
    public enum SectionTab: String, CaseIterable, Identifiable {
        case medals = "榮譽獎章"
        case certificates = "典藏獎狀"
        case passport = "足跡護照"

        public var id: String { rawValue }

        var iconName: String {
            switch self {
            case .medals: return "medal.fill"
            case .certificates: return "scroll.fill"
            case .passport: return "globe.asia.australia.fill"
            }
        }

        public func title(for lang: AppLanguage) -> String {
            L10n.tr(rawValue, lang: lang)
        }
    }

    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let medals: [Medal]
    let recapEntries: [RecapPeriodEntry]
    let hasUnreadRecap: Bool
    let onSelectCertificate: (Certificate) -> Void
    let onOpenRecap: ((RecapPeriodEntry) -> Void)?
    let onFlyToCoordinate: ((GeoCoordinate) -> Void)?
    let onOpenPoster: (() -> Void)?
    let onOpenFlightLog: (() -> Void)?

    @State private var selectedSection: SectionTab = .medals
    @State private var sortOption: MedalSortOption = .completionDescending
    @State private var isArchiveExpanded: Bool = false

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        medals: [Medal],
        recapEntries: [RecapPeriodEntry] = [],
        hasUnreadRecap: Bool = false,
        onSelectCertificate: @escaping (Certificate) -> Void,
        onOpenRecap: ((RecapPeriodEntry) -> Void)? = nil,
        onFlyToCoordinate: ((GeoCoordinate) -> Void)? = nil,
        onOpenPoster: (() -> Void)? = nil,
        onOpenFlightLog: (() -> Void)? = nil
    ) {
        self.progress = progress
        self.landmarks = landmarks
        self.medals = medals
        self.recapEntries = recapEntries
        self.hasUnreadRecap = hasUnreadRecap
        self.onSelectCertificate = onSelectCertificate
        self.onOpenRecap = onOpenRecap
        self.onFlyToCoordinate = onFlyToCoordinate
        self.onOpenPoster = onOpenPoster
        self.onOpenFlightLog = onOpenFlightLog
    }

    private func shortDateText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        f.dateFormat = "yyyy/MM/dd"
        return f.string(from: date)
    }

    private var explorerRankTitle: String {
        let unlocked = progress.unlockedLandmarks.count
        let key: String
        switch unlocked {
        case 0: key = "見習製圖學徒"
        case 1...2: key = "城垣踏查行者"
        case 3...5: key = "青銅歷史製圖師"
        case 6...8: key = "黃金史蹟典藏家"
        default: key = "傳奇時代大航海家"
        }
        return L10n.tr(key, lang: lang)
    }

    private var featuredRecapEntry: RecapPeriodEntry? {
        recapEntries.first(where: { $0.summary.isEligible }) ?? recapEntries.first
    }

    private var archiveRecapEntries: [RecapPeriodEntry] {
        guard let featured = featuredRecapEntry else { return [] }
        return recapEntries.filter { $0.id != featured.id && $0.summary.isEligible }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Space.l) {
                        if let featured = featuredRecapEntry {
                            exhibitionEntranceSection(featured: featured)
                        }

                        explorerHonorsBanner
                        sectionPicker

                        switch selectedSection {
                        case .medals:
                            medalsSection
                        case .certificates:
                            certificatesSection
                        case .passport:
                            FootprintPassportView(
                                progress: progress,
                                onFlyToCoordinate: onFlyToCoordinate,
                                onOpenPoster: onOpenPoster,
                                onOpenFlightLog: onOpenFlightLog
                            )
                        }
                    }
                    .padding(.horizontal, Space.l)
                    .padding(.top, Space.s)
                    .padding(.bottom, 108)
                }
            }
            .navigationTitle(L10n.tr("獎章與護照館", lang: lang))
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
        }
    }

    // MARK: - Exhibition Entrance & Archive Room

    private func exhibitionEntranceSection(featured: RecapPeriodEntry) -> some View {
        let eligible = featured.summary.isEligible
        let remaining = max(0, 3 - featured.summary.journeyCount)

        return VStack(alignment: .leading, spacing: Space.m) {
            Button {
                if eligible {
                    onOpenRecap?(featured)
                }
            } label: {
                VStack(alignment: .leading, spacing: Space.m) {
                    HStack(spacing: Space.s) {
                        Image(systemName: "building.columns.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.accent)
                        Text(L10n.tr(eligible ? "探索特展 · 已開幕" : "探索特展 · 籌備中", lang: lang))
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                        if eligible && hasUnreadRecap {
                            Circle()
                                .fill(palette.sealColor)
                                .frame(width: 7, height: 7)
                                .accessibilityLabel(L10n.tr("有未閱讀的新一期特展", lang: lang))
                        }
                        Spacer()
                        if eligible {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                        }
                    }

                    Text(featured.summary.localizedPeriodLabel(for: lang))
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)

                    if eligible {
                        Text(L10n.fmt("本期共完成 %d 趟真實探索，點此漫步 11 展廳年度／季度特展與 9:16 典藏海報。", lang: lang, featured.summary.journeyCount))
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                            .multilineTextAlignment(.leading)
                    } else {
                        Text(L10n.fmt("再完成 %d 趟真實探索（GPS 或匯入軌跡）即可開展本期特展。", lang: lang, remaining))
                            .font(MistType.body)
                            .foregroundStyle(palette.secondaryText)
                            .multilineTextAlignment(.leading)
                    }
                }
                .padding(Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(eligible ? palette.accent.opacity(0.45) : palette.subtleBorder, lineWidth: eligible ? 1 : 0.5)
                )
            }
            .buttonStyle(.plain)
            .disabled(!eligible)
            .accessibilityIdentifier("achievements_recap_entrance_card")

            if !archiveRecapEntries.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        MistTheme.Haptics.lightTap()
                        withAnimation(.snappy(duration: 0.24)) {
                            isArchiveExpanded.toggle()
                        }
                    } label: {
                        HStack {
                            Text(L10n.fmt("特展典藏室（過去 %d 期）", lang: lang, archiveRecapEntries.count))
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.secondaryText)
                            Spacer()
                            Image(systemName: isArchiveExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.mutedText)
                        }
                        .padding(.vertical, Space.m)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("展開或收合特展典藏室", lang: lang))

                    if isArchiveExpanded {
                        ForEach(archiveRecapEntries) { entry in
                            Divider().overlay(palette.subtleBorder)
                            Button {
                                onOpenRecap?(entry)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.summary.localizedPeriodLabel(for: lang))
                                            .font(MistType.body.weight(.medium))
                                            .foregroundStyle(palette.primaryText)
                                        Text(L10n.fmt("%d 趟旅程 · %.1f km", lang: lang, entry.summary.journeyCount, entry.summary.totalDistanceMeters / 1_000.0))
                                            .font(MistType.caption)
                                            .foregroundStyle(palette.mutedText)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(palette.accent)
                                }
                                .padding(.vertical, Space.m)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, Space.l)
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
            }
        }
    }

    // MARK: - Explorer Honors Card (Flat 1-Layer)

    private var explorerHonorsBanner: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.m) {
                Circle()
                    .fill(palette.accent.opacity(0.12))
                    .frame(width: 48, height: 48)
                    .overlay(
                        Image(systemName: "safari")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(palette.accent)
                    )

                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(progress.explorerName)
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(2)

                    EraPillBadge(title: explorerRankTitle, color: palette.accent, icon: "crown.fill")
                }

                Spacer(minLength: 0)
            }

            Divider().overlay(palette.subtleBorder)

            HStack(spacing: Space.l) {
                HStack(spacing: Space.xs) {
                    Circle()
                        .fill(palette.secondaryAccent)
                        .frame(width: 6, height: 6)
                    Text(L10n.fmt("%d/%d 獎章", lang: lang, progress.earnedMedals.count, medals.count))
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.primaryText)
                }

                HStack(spacing: Space.xs) {
                    Image(systemName: "scroll.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text(L10n.fmt("%d 獎狀", lang: lang, progress.certificates.count))
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.secondaryText)
                }

                HStack(spacing: Space.xs) {
                    Image(systemName: "globe.asia.australia.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text(L10n.fmt("%d 國", lang: lang, progress.visitedCountryCount))
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.secondaryText)
                }

                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .padding(Space.l)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
    }

    // MARK: - Section Switcher (Medals / Certificates / Footprint Passport)

    private var sectionPicker: some View {
        HStack(spacing: Space.xs) {
            ForEach(SectionTab.allCases) { tab in
                let isSelected = selectedSection == tab
                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.snappy(duration: 0.28)) {
                        selectedSection = tab
                    }
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: tab.iconName)
                            .font(.caption.weight(.semibold))
                        Text(tab.title(for: lang))
                            .font(MistType.caption.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? palette.accent : palette.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(isSelected ? palette.accent.opacity(0.12) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("achievements_tab_\(tabIdentifier(tab))")
            }
        }
        .padding(Space.xs)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
    }

    private func tabIdentifier(_ tab: SectionTab) -> String {
        switch tab {
        case .medals: return "medals"
        case .certificates: return "certificates"
        case .passport: return "passport"
        }
    }

    // MARK: - Medals Grid

    private var medalsSection: some View {
        let sortedItems = AchievementEvaluator.sortedMedalItems(
            medals,
            by: sortOption,
            progress: progress,
            landmarks: landmarks
        )

        return VStack(alignment: .leading, spacing: Space.m) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    ForEach(MedalSortOption.allCases) { option in
                        let isSelected = sortOption == option
                        Button {
                            MistTheme.Haptics.lightTap()
                            withAnimation(.snappy) { sortOption = option }
                        } label: {
                            HStack(spacing: Space.xs) {
                                Image(systemName: "arrow.up.arrow.down")
                                    .font(.caption2.weight(.semibold))
                                Text(option.displayName(for: lang))
                                    .font(MistType.caption.weight(isSelected ? .semibold : .medium))
                            }
                            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                            .padding(.horizontal, Space.m)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(isSelected ? palette.accent : palette.surface)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? Color.clear : palette.subtleBorder, lineWidth: 0.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("medal_sort_\(option.rawValue)")
                    }
                }
                .padding(.vertical, 2)
            }

            Text(L10n.tr("點擊任一獎章可翻轉查看詳細達成條件與分類", lang: lang))
                .font(MistType.caption)
                .foregroundStyle(palette.mutedText)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: Space.m), GridItem(.flexible(), spacing: Space.m)],
                spacing: Space.m
            ) {
                ForEach(sortedItems) { item in
                    let pct = Int((item.progressFraction * 100).rounded())
                    let catName = item.medal.category.displayName(for: lang)
                    let progressLabel = item.isUnlocked
                        ? L10n.fmt("已達成 · %@", lang: lang, catName)
                        : "\(item.currentValueText) (\(pct)%)"
                    MedalMedallionView(
                        title: item.medal.localizedTitle(for: lang),
                        subtitle: L10n.fmt("【%@】%@", lang: lang, catName, item.medal.condition.requirementText(for: lang)),
                        iconName: item.medal.iconName,
                        style: metallicStyle(for: item.medal.tier),
                        isUnlocked: item.isUnlocked,
                        progress: item.progressFraction,
                        progressText: progressLabel,
                        unlockedDateText: item.earnedAt.map { shortDateText($0) }
                    )
                }
            }
        }
    }

    // MARK: - Certificates List

    private var certificatesSection: some View {
        Group {
            if progress.certificates.isEmpty {
                VStack(spacing: Space.m) {
                    Image(systemName: "scroll")
                        .font(.largeTitle)
                        .foregroundStyle(palette.mutedText)

                    Text(L10n.tr("尚無典藏認證獎狀", lang: lang))
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)

                    Text(L10n.tr("回到探索地圖啟動「虛擬漫步」或匯入範例 GPX 路線，解鎖歷史遺跡與獎章即可獲頒精裝古風認證獎狀。", lang: lang))
                        .font(MistType.body)
                        .foregroundStyle(palette.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, Space.l)
                }
                .padding(.vertical, 40)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                )
            } else {
                LazyVStack(spacing: Space.m) {
                    ForEach(progress.certificates.reversed()) { certificate in
                        Button {
                            MistTheme.Haptics.lightTap()
                            onSelectCertificate(certificate)
                        } label: {
                            CertificateGalleryCard(
                                certificate: certificate,
                                issuedDateText: shortDateText(certificate.issuedAt),
                                landmarks: landmarks
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("certificate_card_\(certificate.certificateNumber)")
                    }
                }
            }
        }
    }

    private func metallicStyle(for tier: MedalTier) -> MedalMedallionView.MetallicStyle {
        switch tier {
        case .bronze: return .bronze
        case .silver: return .silver
        case .gold: return .gold
        case .legendary: return .legendary
        }
    }
}

/// 典藏獎狀列表卡片（保留古典羊皮紙漸層、四角飾線與朱砂印章）
private struct CertificateGalleryCard: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    let certificate: Certificate
    let issuedDateText: String
    let landmarks: [HistoricalLandmark]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.parchmentGradient)

            RoundedRectangle(cornerRadius: Radius.card - 3, style: .continuous)
                .strokeBorder(MistTheme.burnishedBronze.opacity(0.65), lineWidth: 1.5)
                .padding(5)

            CornerFiligreeOverlay(color: MistTheme.burnishedBronze.opacity(0.55), inset: 10, armLength: 12)

            HStack(spacing: Space.m) {
                VStack(alignment: .leading, spacing: Space.xs + 2) {
                    HStack(spacing: Space.s) {
                        Text(L10n.tr(certificate.kind == .landmarkDiscovery ? "史蹟解鎖證書" : "榮譽獎章證書", lang: lang))
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.sealDeepColor)
                            .padding(.horizontal, Space.s)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.sealColor.opacity(0.12)))

                        Text(certificate.certificateNumber)
                            .font(MistType.mono)
                            .foregroundStyle(palette.parchmentSepia)
                            .lineLimit(1)
                    }

                    Text(certificate.localizedTitle(for: lang, landmarks: landmarks))
                        .font(MistType.title)
                        .foregroundStyle(palette.parchmentInk)
                        .lineLimit(2)

                    Text(L10n.fmt("「%@」", lang: lang, certificate.localizedSubjectName(for: lang, landmarks: landmarks)))
                        .font(MistType.headline)
                        .foregroundStyle(palette.sealDeepColor)
                        .lineLimit(1)

                    HStack(spacing: Space.m) {
                        Label(issuedDateText, systemImage: "calendar")
                        Label(L10n.tr("檢視與分享", lang: lang), systemImage: "arrow.up.right.square")
                    }
                    .font(MistType.caption)
                    .foregroundStyle(palette.parchmentSepia)
                    .padding(.top, 2)
                }

                Spacer(minLength: Space.xs)

                let certGrade: SealGrade = certificate.sealGrade
                    ?? (certificate.landmarkID.flatMap { lid in landmarks.first(where: { $0.id == lid })?.sealGrade })
                    ?? .passportStamp
                CinnabarSealView(
                    titleTop: certGrade.displayName(for: lang),
                    titleBottom: L10n.tr("認證印", lang: lang),
                    grade: certGrade,
                    size: 54,
                    animateDrop: false
                )
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.l)
        }
        .shadow(color: palette.cardShadow, radius: 8, y: 3)
    }
}
