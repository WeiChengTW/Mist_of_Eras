import SwiftUI
import MistCore

/// 雜誌級歷史遺跡介紹與故事頁（支援重訪漸進解鎖 3 階段、雙層古蹟內容、個人足跡日記與資料出處標註）
public struct LandmarkStorySheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let landmark: HistoricalLandmark
    let unlockRecord: UnlockedLandmarkRecord?
    let unlockStage: LandmarkUnlockStage
    let visitCount: Int
    let certificate: Certificate?
    let isWishlisted: Bool
    let existingNote: LandmarkNote?
    let onToggleWishlist: (() -> Void)?
    let onSaveNote: ((String, String) -> Void)?
    let onDeleteNote: (() -> Void)?
    let onOpenCertificate: ((Certificate) -> Void)?
    let onFlyToMap: ((HistoricalLandmark) -> Void)?

    @State private var draftNoteText: String = ""
    @State private var draftMood: String = "🏛️ 感動巡禮"
    @State private var noteSavedBanner: Bool = false

    private static let moodPresets = [
        "🏛️ 感動巡禮",
        "☕ 慢步老街",
        "📸 攝影留念",
        "🌅 夕陽時刻",
        "📖 歷史沉思"
    ]

    public init(
        landmark: HistoricalLandmark,
        unlockRecord: UnlockedLandmarkRecord?,
        unlockStage: LandmarkUnlockStage = .locked,
        visitCount: Int = 0,
        certificate: Certificate?,
        isWishlisted: Bool = false,
        existingNote: LandmarkNote? = nil,
        onToggleWishlist: (() -> Void)? = nil,
        onSaveNote: ((String, String) -> Void)? = nil,
        onDeleteNote: (() -> Void)? = nil,
        onOpenCertificate: ((Certificate) -> Void)? = nil,
        onFlyToMap: ((HistoricalLandmark) -> Void)? = nil
    ) {
        self.landmark = landmark
        self.unlockRecord = unlockRecord
        self.unlockStage = unlockStage
        self.visitCount = visitCount
        self.certificate = certificate
        self.isWishlisted = isWishlisted
        self.existingNote = existingNote
        self.onToggleWishlist = onToggleWishlist
        self.onSaveNote = onSaveNote
        self.onDeleteNote = onDeleteNote
        self.onOpenCertificate = onOpenCertificate
        self.onFlyToMap = onFlyToMap
    }

    private var eraColor: Color {
        MistTheme.color(forHex: landmark.era.accentHex)
    }

    private var effectiveStage: LandmarkUnlockStage {
        if unlockStage != .locked { return unlockStage }
        return unlockRecord != nil ? .summaryOnly : .locked
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateFormat = "yyyy年MM月dd日 HH:mm"
        return f
    }()

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        heroBanner

                        VStack(alignment: .leading, spacing: 22) {
                            discoveryStampCard

                            // Editorial summary lead (always visible once unlocked, or previewed)
                            Text(landmark.summary)
                                .font(MistTheme.serifTitle(16.5, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .lineSpacing(6)
                                .padding(.leading, 14)
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(palette.accentShimmerGradient)
                                        .frame(width: 3.5)
                                }

                            // Standard/Featured metadata details (category, address, city)
                            if landmark.address != nil || landmark.category != nil {
                                archiveMetadataCard
                            }

                            // Progressive unlock content for Featured landmarks (or standard info)
                            progressiveStoryContent

                            // Personal Travel Journal ("我的足跡日記")
                            if onSaveNote != nil {
                                personalJournalCard
                            }

                            // Source attribution footnote
                            if let attribution = landmark.sourceAttribution, !attribution.isEmpty {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.text.magnifyingglass")
                                        .font(.system(size: 11))
                                        .foregroundStyle(palette.mutedText)
                                    Text("史料出處：\(attribution)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(palette.mutedText)
                                }
                            }

                            actionButtons
                                .padding(.top, 4)
                                .padding(.bottom, 28)
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .ignoresSafeArea(edges: .top)
            }
            .onAppear {
                if let existingNote {
                    draftNoteText = existingNote.content
                    draftMood = existingNote.mood
                }
            }
            .toolbar {
                if let onToggleWishlist {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            MistTheme.Haptics.lightTap()
                            onToggleWishlist()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: isWishlisted ? "heart.fill" : "heart")
                                Text(isWishlisted ? "已加入想去清單" : "想去")
                                    .font(.system(size: 12.5, weight: .bold))
                            }
                            .foregroundStyle(isWishlisted ? MistTheme.cinnabar : Color.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.black.opacity(0.52)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                        }
                        .accessibilityIdentifier("story_wishlist_button")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, Color.black.opacity(0.55))
                    }
                    .accessibilityIdentifier("story_close_button")
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Progressive Story Unlock Sections

    @ViewBuilder
    private var progressiveStoryContent: some View {
        if landmark.contentTier == .featured {
            // Stage 2+: Full historical story & architectural highlights
            if effectiveStage >= .storyUnlocked {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeading(title: "歷史長卷", icon: "book.closed.fill")
                    Text(landmark.fullStory)
                        .font(.system(size: 15.5, weight: .regular))
                        .foregroundStyle(palette.secondaryText)
                        .lineSpacing(7.5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !landmark.architecturalHighlights.isEmpty {
                    highlightsListView
                }

                // Stage 3: Mastered fun fact or Stage 2 nudge
                if effectiveStage >= .mastered {
                    funFactParchmentCard
                } else {
                    progressiveLockPrompt(
                        stageBadge: "重訪進度 \(max(visitCount, 2)) / 3",
                        title: "第 3 次造訪解鎖「深度歷史冷知識」與古蹟熟客金印",
                        subtitle: "再次路過「\(landmark.name)」周邊（距離 \(Int(landmark.unlockRadiusMeters)) 公尺內），即可解鎖檔案冷知識筆記並升級為熟客！"
                    )
                }
            } else if effectiveStage == .summaryOnly {
                // Stage 1: Summary + Highlights preview + Nudge for 2nd visit
                if !landmark.architecturalHighlights.isEmpty {
                    highlightsListView
                }

                progressiveLockPrompt(
                    stageBadge: "重訪進度 1 / 2",
                    title: "再次重訪即可解鎖「完整歷史長卷」",
                    subtitle: "初訪已收錄古蹟簡介與建築亮點；第 2 次重返「\(landmark.name)」將揭開完整歷史故事，第 3 次更可解鎖隱藏冷知識與熟客金印！"
                )
            } else {
                // Locked (0 visits)
                progressiveLockPrompt(
                    stageBadge: "尚未踏足",
                    title: "迷霧籠罩中的歷史長卷",
                    subtitle: "步行或以虛擬漫步靠近「\(landmark.name)」\(Int(landmark.unlockRadiusMeters)) 公尺內，即可逐層解鎖簡介、完整歷史故事與深度冷知識。"
                )
            }
        } else {
            // Standard Tier Landmark: 1st visit reveals full verified cultural asset profile
            if !landmark.architecturalHighlights.isEmpty {
                highlightsListView
            }
            if effectiveStage == .locked {
                progressiveLockPrompt(
                    stageBadge: "登錄古蹟 · 未踏足",
                    title: "親臨現場即可點亮此文化資產",
                    subtitle: "靠近「\(landmark.name)」\(Int(landmark.unlockRadiusMeters)) 公尺內即可解鎖認證獎狀並累積造訪紀錄。"
                )
            }
        }
    }

    private func progressiveLockPrompt(stageBadge: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(palette.accent)
                EraPillBadge(title: stageBadge, color: palette.accent, icon: "lock.open.rotation")
                Spacer()
            }

            Text(title)
                .font(MistTheme.serifTitle(16, weight: .bold))
                .foregroundStyle(palette.primaryText)

            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.accent.opacity(palette.isDark ? 0.12 : 0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
        )
        .accessibilityIdentifier("story_progressive_lock_card")
    }

    private var highlightsListView: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading(title: "建築與文化亮點", icon: "building.columns.fill")

            VStack(spacing: 10) {
                ForEach(Array(landmark.architecturalHighlights.enumerated()), id: \.offset) { idx, highlight in
                    HStack(alignment: .top, spacing: 12) {
                        Text("0\(idx + 1)")
                            .font(MistTheme.metric(12.5, weight: .bold))
                            .foregroundStyle(palette.accentForeground)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(palette.accentButtonGradient))

                        Text(highlight)
                            .font(.system(size: 14.5))
                            .foregroundStyle(palette.primaryText)
                            .lineSpacing(4.5)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(palette.border.opacity(0.28), lineWidth: 1)
                    )
                }
            }
        }
    }

    private var funFactParchmentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.max.fill")
                    .foregroundStyle(MistTheme.deepCinnabar)
                Text("歷史冷知識 · 檔案筆記")
                    .font(MistTheme.serifTitle(15, weight: .bold))
                    .foregroundStyle(palette.parchmentInk)
                Spacer()
                Text("古蹟熟客專屬")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(MistTheme.deepCinnabar)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(MistTheme.cinnabar.opacity(0.14)))
            }

            Text(landmark.funFact)
                .font(MistTheme.serifTitle(14.5, weight: .regular))
                .foregroundStyle(palette.parchmentInk.opacity(0.90))
                .lineSpacing(5.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.parchmentGradient)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(MistTheme.burnishedBronze.opacity(0.65), lineWidth: 1.5)
        )
        .overlay(CornerFiligreeOverlay(color: MistTheme.burnishedBronze.opacity(0.6), inset: 8, armLength: 12))
    }

    private var archiveMetadataCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let category = landmark.category {
                HStack(spacing: 8) {
                    Image(systemName: "rosette")
                        .foregroundStyle(palette.accent)
                    Text("文資級別：\(category)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                }
            }
            if let address = landmark.address {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "mappin.circle.fill")
                        .foregroundStyle(palette.secondaryAccent)
                    Text("地點位址：\(address)")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.secondaryText)
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.subtleBorder.opacity(0.4), lineWidth: 1))
    }

    // MARK: - Personal Travel Journal Card

    private var personalJournalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionHeading(title: "我的足跡日記", icon: "pencil.and.outline")
                if noteSavedBanner {
                    Text("已儲存")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(palette.secondaryAccent)
                        .transition(.opacity)
                }
            }

            // Mood tags
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(Self.moodPresets, id: \.self) { mood in
                        let selected = draftMood == mood
                        Button {
                            MistTheme.Haptics.lightTap()
                            draftMood = mood
                        } label: {
                            Text(mood)
                                .font(.system(size: 12, weight: selected ? .bold : .medium))
                                .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(selected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.elevatedSurface))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Note text field
            TextField("記錄你造訪「\(landmark.name)」的心情、天氣或旅途故事…", text: $draftNoteText, axis: .vertical)
                .lineLimit(3...6)
                .font(.system(size: 14))
                .foregroundStyle(palette.primaryText)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.elevatedSurface))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border.opacity(0.32), lineWidth: 1))
                .accessibilityIdentifier("story_journal_textfield")

            HStack(spacing: 10) {
                Button {
                    MistTheme.Haptics.mediumImpact()
                    onSaveNote?(draftNoteText, draftMood)
                    withAnimation { noteSavedBanner = true }
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(2.2))
                        withAnimation { noteSavedBanner = false }
                    }
                } label: {
                    Label("儲存日記", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8.5)
                        .background(Capsule().fill(palette.accentButtonGradient))
                }
                .accessibilityIdentifier("story_save_note_button")

                if existingNote != nil, let onDeleteNote {
                    Button(role: .destructive) {
                        MistTheme.Haptics.lightTap()
                        draftNoteText = ""
                        onDeleteNote()
                    } label: {
                        Label("清除", systemImage: "trash")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.sealColor)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .background(Capsule().fill(palette.sealColor.opacity(0.14)))
                    }
                }

                Spacer()

                if let updated = existingNote?.updatedAt {
                    Text(Self.dateFormatter.string(from: updated))
                        .font(MistTheme.mono(10))
                        .foregroundStyle(palette.mutedText)
                }
            }
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border.opacity(0.34), lineWidth: 1))
    }

    // MARK: - Hero Banner & Discovery Stamp

    private var heroBanner: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [
                    eraColor.opacity(0.95),
                    eraColor.opacity(0.68),
                    palette.isDark ? palette.backgroundMid : eraColor.opacity(0.88)
                ],
                startPoint: .topTrailing,
                endPoint: .bottomLeading
            )
            .frame(height: 274)

            LinearGradient(
                colors: [Color.black.opacity(0.15), Color.black.opacity(0.58)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 274)

            CompassRoseView(
                primaryColor: Color.white,
                secondaryColor: MistTheme.radiantGold,
                showsCardinalLabels: true,
                opacity: 0.16
            )
            .frame(width: 240, height: 240)
            .offset(x: 195, y: -24)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    EraPillBadge(title: landmark.era.displayName, color: MistTheme.radiantGold, icon: landmark.era.symbolName)
                    EraPillBadge(
                        title: landmark.contentTier == .featured ? "典藏故事" : "登錄古蹟",
                        color: Color.white,
                        icon: landmark.contentTier == .featured ? "star.fill" : "building.columns"
                    )
                }

                Text(landmark.name)
                    .font(MistTheme.serifTitle(27, weight: .black))
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 3)

                Text(landmark.subtitle)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))

                HStack(spacing: 14) {
                    Label(landmark.yearBuilt, systemImage: "calendar")
                    Label("\(landmark.country) · \(landmark.city)", systemImage: "mappin.and.ellipse")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(MistTheme.radiantGold)
                .padding(.top, 2)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
            .padding(.top, 70)
        }
    }

    private var discoveryStampCard: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: unlockRecord != nil ? "checkmark.seal.fill" : "lock.fill")
                        .foregroundStyle(unlockRecord != nil ? palette.secondaryAccent : palette.accent)
                    Text(unlockRecord != nil ? "\(effectiveStage.displayName) · 已造訪 \(max(1, visitCount)) 次" : "尚未踏足此處迷霧")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                }

                if let unlockRecord {
                    Text("初訪解鎖：\(Self.dateFormatter.string(from: unlockRecord.unlockedAt))")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.secondaryText)
                } else {
                    Text("解鎖半徑：距離目標 \(Int(landmark.unlockRadiusMeters)) 公尺內自動解鎖")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.secondaryText)
                }

                Text("座標戳記：\(landmark.coordinate.formattedDecimal)")
                    .font(MistTheme.mono(11.5))
                    .foregroundStyle(palette.accent)
            }

            Spacer(minLength: 4)

            if unlockRecord != nil {
                CinnabarSealView(
                    titleTop: effectiveStage == .mastered ? "古蹟" : "踏查",
                    titleBottom: effectiveStage == .mastered ? "熟客金印" : "已解鎖",
                    shape: effectiveStage == .mastered ? .square : .circular,
                    size: 56,
                    animateDrop: false
                )
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border.opacity(0.36), lineWidth: 1)
        )
    }

    private func sectionHeading(title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.accent)
            Text(title)
                .font(MistTheme.serifTitle(17.5, weight: .bold))
                .foregroundStyle(palette.primaryText)
            Spacer()
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 11) {
            if let certificate, let onOpenCertificate {
                Button {
                    MistTheme.Haptics.mediumImpact()
                    dismiss()
                    onOpenCertificate(certificate)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "scroll.fill")
                        Text("查看專屬認證獎狀（\(certificate.certificateNumber)）")
                            .font(.system(size: 14.5, weight: .bold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.accentButtonGradient)
                    )
                }
                .accessibilityIdentifier("story_open_certificate_button")
            }

            if let onFlyToMap {
                Button {
                    MistTheme.Haptics.lightTap()
                    dismiss()
                    onFlyToMap(landmark)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "map.fill")
                        Text("飛往地圖位置")
                            .font(.system(size: 14.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.elevatedSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(palette.border.opacity(0.38), lineWidth: 1)
                    )
                }
                .accessibilityIdentifier("story_fly_to_map_button")
            }
        }
    }
}
