import SwiftUI
import MistCore

/// 獎章與獎狀館（支援獎章排序切換、詳盡進度數值與深淺色／6 套主題配色自適應）
public struct AchievementsView: View {
    public enum SectionTab: String, CaseIterable, Identifiable {
        case medals = "榮譽獎章"
        case certificates = "典藏獎狀"

        public var id: String { rawValue }
    }

    @Environment(\.mistPalette) private var palette

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let medals: [Medal]
    let onSelectCertificate: (Certificate) -> Void

    @State private var selectedSection: SectionTab = .medals
    @State private var sortOption: MedalSortOption = .completionDescending

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        medals: [Medal],
        onSelectCertificate: @escaping (Certificate) -> Void
    ) {
        self.progress = progress
        self.landmarks = landmarks
        self.medals = medals
        self.onSelectCertificate = onSelectCertificate
    }

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateFormat = "yyyy/MM/dd"
        return f
    }()

    private var explorerRankTitle: String {
        let unlocked = progress.unlockedLandmarks.count
        switch unlocked {
        case 0: return "見習製圖學徒"
        case 1...2: return "城垣踏查行者"
        case 3...5: return "青銅歷史製圖師"
        case 6...8: return "黃金史蹟典藏家"
        default: return "傳奇時代大航海家"
        }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        explorerHonorsBanner
                        sectionPicker

                        switch selectedSection {
                        case .medals:
                            medalsSection
                        case .certificates:
                            certificatesSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("獎章與獎狀館")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
        }
    }

    private var explorerHonorsBanner: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(palette.accentShimmerGradient)
                    .frame(width: 64, height: 64)
                Circle()
                    .fill(palette.surface)
                    .frame(width: 56, height: 56)
                CompassRoseView(
                    primaryColor: palette.accent,
                    secondaryColor: palette.accentDeep,
                    isAnimated: true
                )
                .frame(width: 44, height: 44)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(progress.explorerName)
                    .font(MistTheme.serifTitle(19, weight: .bold))
                    .foregroundStyle(palette.primaryText)

                EraPillBadge(title: explorerRankTitle, color: palette.accent, icon: "crown.fill")

                HStack(spacing: 14) {
                    Label("\(progress.earnedMedals.count)/\(medals.count) 獎章", systemImage: "medal.fill")
                    Label("\(progress.certificates.count) 張獎狀", systemImage: "scroll.fill")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.secondaryText)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .cartographyGlass(cornerRadius: 20, borderOpacity: 0.42)
    }

    private var sectionPicker: some View {
        HStack(spacing: 6) {
            ForEach(SectionTab.allCases) { tab in
                let isSelected = selectedSection == tab
                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selectedSection = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab == .medals ? "medal.fill" : "scroll.fill")
                        Text(tab.rawValue)
                            .font(.system(size: 14, weight: .bold))
                        Text(tab == .medals ? "\(progress.earnedMedals.count)" : "\(progress.certificates.count)")
                            .font(MistTheme.metric(11.5, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(isSelected ? palette.accentForeground.opacity(0.18) : palette.mistVeil.opacity(0.35))
                            )
                    }
                    .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10.5)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(Color.clear))
                    )
                }
                .accessibilityIdentifier(tab == .medals ? "achievements_tab_medals" : "achievements_tab_certificates")
            }
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border.opacity(0.28), lineWidth: 1))
    }

    private var medalsSection: some View {
        let sortedItems = AchievementEvaluator.sortedMedalItems(
            medals,
            by: sortOption,
            progress: progress,
            landmarks: landmarks
        )

        return VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(MedalSortOption.allCases) { option in
                        let isSelected = sortOption == option
                        Button {
                            MistTheme.Haptics.lightTap()
                            withAnimation(.snappy) { sortOption = option }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.arrow.down")
                                    .font(.system(size: 10, weight: .bold))
                                Text(option.displayName)
                                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                            }
                            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(isSelected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.surface))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? Color.clear : palette.subtleBorder.opacity(0.45), lineWidth: 1)
                            )
                        }
                        .accessibilityIdentifier("medal_sort_\(option.rawValue)")
                    }
                }
                .padding(.vertical, 2)
            }

            HStack {
                Text("點擊任一獎章可 3D 翻轉查看詳細達成條件與分類")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.mutedText)
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(sortedItems) { item in
                    let pct = Int((item.progressFraction * 100).rounded())
                    let progressLabel = item.isUnlocked
                        ? "已達成 · \(item.medal.category.displayName)"
                        : "\(item.currentValueText) (\(pct)%)"
                    MedalMedallionView(
                        title: item.medal.title,
                        subtitle: "【\(item.medal.category.displayName)】\(item.medal.condition.requirementText)",
                        iconName: item.medal.iconName,
                        style: metallicStyle(for: item.medal.tier),
                        isUnlocked: item.isUnlocked,
                        progress: item.progressFraction,
                        progressText: progressLabel,
                        unlockedDateText: item.earnedAt.map { Self.shortDateFormatter.string(from: $0) }
                    )
                }
            }
        }
    }

    private var certificatesSection: some View {
        Group {
            if progress.certificates.isEmpty {
                VStack(spacing: 14) {
                    CompassRoseView(
                        primaryColor: palette.accent,
                        secondaryColor: palette.accentDeep,
                        opacity: 0.45
                    )
                    .frame(width: 84, height: 84)

                    Text("尚無典藏認證獎狀")
                        .font(MistTheme.serifTitle(17, weight: .bold))
                        .foregroundStyle(palette.primaryText)

                    Text("回到探索地圖啟動「虛擬漫步」或匯入範例 GPX 路線，解鎖歷史遺跡與獎章即可獲頒精裝古風認證獎狀。")
                        .font(.system(size: 13.5))
                        .foregroundStyle(palette.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 18)
                }
                .padding(.vertical, 44)
                .frame(maxWidth: .infinity)
                .cartographyGlass(cornerRadius: 20, borderOpacity: 0.30)
            } else {
                LazyVStack(spacing: 14) {
                    ForEach(progress.certificates.reversed()) { certificate in
                        Button {
                            MistTheme.Haptics.lightTap()
                            onSelectCertificate(certificate)
                        } label: {
                            CertificateGalleryCard(
                                certificate: certificate,
                                issuedDateText: Self.shortDateFormatter.string(from: certificate.issuedAt)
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

private struct CertificateGalleryCard: View {
    @Environment(\.mistPalette) private var palette
    let certificate: Certificate
    let issuedDateText: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.parchmentGradient)

            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(MistTheme.goldShimmerGradient, lineWidth: 2)
                .padding(5)

            CornerFiligreeOverlay(color: MistTheme.burnishedBronze.opacity(0.65), inset: 10, armLength: 12)

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(certificate.kind == .landmarkDiscovery ? "史蹟解鎖證書" : "榮譽獎章證書")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(MistTheme.deepCinnabar)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(MistTheme.cinnabar.opacity(0.12)))

                        Text(certificate.certificateNumber)
                            .font(MistTheme.mono(10.5, weight: .semibold))
                            .foregroundStyle(palette.parchmentSepia)
                    }

                    Text(certificate.title)
                        .font(MistTheme.serifTitle(17.5, weight: .bold))
                        .foregroundStyle(palette.parchmentInk)
                        .lineLimit(1)

                    Text("「\(certificate.subjectName)」")
                        .font(MistTheme.serifTitle(13.5, weight: .semibold))
                        .foregroundStyle(MistTheme.deepCinnabar)
                        .lineLimit(1)

                    HStack(spacing: 10) {
                        Label(issuedDateText, systemImage: "calendar")
                        Label("檢視與分享", systemImage: "arrow.up.right.square")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.parchmentSepia)
                    .padding(.top, 2)
                }

                Spacer(minLength: 4)

                CinnabarSealView(
                    titleTop: "時代迷霧",
                    titleBottom: "認證印",
                    shape: certificate.sealStyle == .cinnabarClassic || certificate.sealStyle == .imperialGold ? .square : .circular,
                    size: 54,
                    animateDrop: false
                )
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
        .shadow(color: palette.cardShadow, radius: 12, y: 6)
    }
}
