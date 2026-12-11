import SwiftUI
import MistCore

/// 雜誌級歷史遺跡介紹與故事頁（克制博物館風：單層卡片、Noto Serif TC 標題 + PingFang 舒適正文、重訪漸進解鎖與個人足跡日記）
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
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: Space.xl) {
                        heroBanner

                        VStack(alignment: .leading, spacing: Space.xl) {
                            discoveryStampCard

                            // Editorial summary lead
                            Text(landmark.summary)
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                                .lineSpacing(6)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.leading, Space.m)
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(palette.accent)
                                        .frame(width: 3)
                                }

                            if landmark.address != nil || landmark.category != nil {
                                archiveMetadataCard
                            }

                            progressiveStoryContent

                            if onSaveNote != nil {
                                personalJournalCard
                            }

                            if let attribution = landmark.sourceAttribution, !attribution.isEmpty {
                                HStack(alignment: .top, spacing: Space.s) {
                                    Image(systemName: "doc.text.magnifyingglass")
                                        .font(.caption)
                                        .foregroundStyle(palette.mutedText)
                                    Text("史料出處：\(attribution)")
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.mutedText)
                                }
                            }

                            actionButtons
                                .padding(.top, Space.xs)
                                .padding(.bottom, Space.xl)
                        }
                        .padding(.horizontal, Space.l)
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
                            HStack(spacing: Space.xs) {
                                Image(systemName: isWishlisted ? "heart.fill" : "heart")
                                    .font(.caption.weight(.semibold))
                                Text(isWishlisted ? "已收藏" : "想去")
                                    .font(MistType.caption.weight(.semibold))
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, Space.m)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(isWishlisted ? palette.accent : Color.black.opacity(0.45)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
                        }
                        .accessibilityIdentifier("story_wishlist_button")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, Color.black.opacity(0.50))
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
            if effectiveStage >= .storyUnlocked {
                VStack(alignment: .leading, spacing: Space.m) {
                    sectionHeading(title: "歷史長卷", icon: "book.closed.fill")
                    Text(landmark.fullStory)
                        .font(MistType.body)
                        .foregroundStyle(palette.secondaryText)
                        .lineSpacing(7)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !landmark.architecturalHighlights.isEmpty {
                    highlightsListView
                }

                if effectiveStage >= .mastered {
                    funFactCard
                } else {
                    progressiveLockPrompt(
                        stageBadge: "重訪進度 \(max(visitCount, 2)) / 3",
                        title: "第 3 次造訪解鎖「深度歷史冷知識」與古蹟熟客金印",
                        subtitle: "再次路過「\(landmark.name)」周邊（距離 \(Int(landmark.unlockRadiusMeters)) 公尺內），即可解鎖檔案冷知識筆記並升級為熟客。"
                    )
                }
            } else if effectiveStage == .summaryOnly {
                if !landmark.architecturalHighlights.isEmpty {
                    highlightsListView
                }

                progressiveLockPrompt(
                    stageBadge: "重訪進度 1 / 2",
                    title: "再次重訪即可解鎖「完整歷史長卷」",
                    subtitle: "初訪已收錄古蹟簡介與建築亮點；第 2 次重返「\(landmark.name)」將揭開完整歷史故事，第 3 次更可解鎖隱藏冷知識與熟客金印。"
                )
            } else {
                progressiveLockPrompt(
                    stageBadge: "尚未踏足",
                    title: "迷霧籠罩中的歷史長卷",
                    subtitle: "步行或以虛擬漫步靠近「\(landmark.name)」\(Int(landmark.unlockRadiusMeters)) 公尺內，即可逐層解鎖簡介、完整歷史故事與深度冷知識。"
                )
            }
        } else {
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
        VStack(alignment: .leading, spacing: Space.s) {
            EraPillBadge(title: stageBadge, color: palette.accent, icon: "lock.open.rotation")

            Text(title)
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            Text(subtitle)
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
        .accessibilityIdentifier("story_progressive_lock_card")
    }

    /// 建築與文化亮點（單層卡片 + Divider 分隔，消除巢狀卡片）
    private var highlightsListView: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            sectionHeading(title: "建築與文化亮點", icon: "building.columns.fill")

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(landmark.architecturalHighlights.enumerated()), id: \.offset) { idx, highlight in
                    HStack(alignment: .top, spacing: Space.m) {
                        Text(String(format: "%02d", idx + 1))
                            .font(MistType.editorialNumber.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .frame(minWidth: 24, alignment: .leading)

                        Text(highlight)
                            .font(MistType.body)
                            .foregroundStyle(palette.primaryText)
                            .lineSpacing(4.5)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, Space.m)

                    if idx < landmark.architecturalHighlights.count - 1 {
                        Divider().overlay(palette.subtleBorder)
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .background(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )
        }
    }

    /// 深度歷史冷知識（克制博物館卡片，移除羊皮紙與四角飾線——四角飾線僅保留於獎狀）
    private var funFactCard: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                Image(systemName: "lightbulb.fill")
                    .font(.subheadline)
                    .foregroundStyle(palette.accent)
                Text("歷史冷知識 · 檔案筆記")
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text("古蹟熟客專屬")
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, Space.s)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accent.opacity(0.12)))
            }

            Text(landmark.funFact)
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(5.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2)
                .fill(palette.accent)
                .frame(width: 3)
                .padding(.vertical, Space.m)
                .padding(.leading, 1)
        }
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
    }

    private var archiveMetadataCard: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if let category = landmark.category {
                HStack(spacing: Space.s) {
                    Image(systemName: "rosette")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text("文資級別：\(category)")
                        .font(MistType.body.weight(.medium))
                        .foregroundStyle(palette.primaryText)
                }
            }
            if let address = landmark.address {
                if landmark.category != nil {
                    Divider().overlay(palette.subtleBorder)
                }
                HStack(alignment: .top, spacing: Space.s) {
                    Image(systemName: "mappin.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text("地點位址：\(address)")
                        .font(MistType.body)
                        .foregroundStyle(palette.secondaryText)
                }
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
    }

    // MARK: - Personal Travel Journal Card

    private var personalJournalCard: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                sectionHeading(title: "我的足跡日記", icon: "pencil.and.outline")
                if noteSavedBanner {
                    HStack(spacing: Space.xs) {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 6, height: 6)
                        Text("已儲存")
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.primaryText)
                    }
                    .transition(.opacity)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    ForEach(Self.moodPresets, id: \.self) { mood in
                        let selected = draftMood == mood
                        Button {
                            MistTheme.Haptics.lightTap()
                            draftMood = mood
                        } label: {
                            Text(mood)
                                .font(MistType.caption.weight(selected ? .semibold : .regular))
                                .foregroundStyle(selected ? palette.accentForeground : palette.secondaryText)
                                .padding(.horizontal, Space.m)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(selected ? palette.accent : palette.elevatedSurface)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            TextField("記錄你造訪「\(landmark.name)」的心情、天氣或旅途故事…", text: $draftNoteText, axis: .vertical)
                .lineLimit(3...6)
                .font(MistType.body)
                .foregroundStyle(palette.primaryText)
                .padding(Space.m)
                .background(
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .fill(palette.elevatedSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                )
                .accessibilityIdentifier("story_journal_textfield")

            HStack(spacing: Space.m) {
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
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, Space.l)
                        .padding(.vertical, Space.s)
                        .background(Capsule().fill(palette.accent))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("story_save_note_button")

                if existingNote != nil, let onDeleteNote {
                    Button(role: .destructive) {
                        MistTheme.Haptics.lightTap()
                        draftNoteText = ""
                        onDeleteNote()
                    } label: {
                        Label("清除", systemImage: "trash")
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.sealColor)
                            .padding(.horizontal, Space.m)
                            .padding(.vertical, Space.s)
                            .background(Capsule().fill(palette.sealColor.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if let updated = existingNote?.updatedAt {
                    Text(Self.dateFormatter.string(from: updated))
                        .font(MistType.mono)
                        .foregroundStyle(palette.mutedText)
                }
            }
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

    // MARK: - Hero Banner & Discovery Stamp

    private var heroBanner: some View {
        ZStack(alignment: .bottomLeading) {
            eraColor
                .overlay(
                    LinearGradient(
                        colors: [Color.black.opacity(0.22), Color.black.opacity(0.62)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.s) {
                    EraPillBadge(title: landmark.era.displayName, color: Color.white, icon: landmark.era.symbolName)
                    EraPillBadge(
                        title: landmark.contentTier == .featured ? "典藏故事" : "登錄古蹟",
                        color: Color.white,
                        icon: landmark.contentTier == .featured ? "star.fill" : "building.columns"
                    )
                }

                Text(landmark.name)
                    .font(MistType.display)
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text(landmark.subtitle)
                    .font(MistType.body)
                    .foregroundStyle(Color.white.opacity(0.90))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: Space.l) {
                    Label(landmark.yearBuilt, systemImage: "calendar")
                    Label("\(landmark.country) · \(landmark.city)", systemImage: "mappin.and.ellipse")
                }
                .font(MistType.caption.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.85))
                .padding(.top, Space.xs)
            }
            .padding(.horizontal, Space.l)
            .padding(.bottom, Space.xl)
            .padding(.top, 84)
        }
        .frame(maxWidth: .infinity, minHeight: 230, alignment: .bottomLeading)
    }

    private var discoveryStampCard: some View {
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs + 2) {
                HStack(spacing: Space.s) {
                    if unlockRecord != nil {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 7, height: 7)
                    } else {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(palette.accent)
                    }
                    Text(unlockRecord != nil ? "\(effectiveStage.displayName) · 已造訪 \(max(1, visitCount)) 次" : "尚未踏足此處迷霧")
                        .font(MistType.headline)
                        .foregroundStyle(palette.primaryText)
                }

                if let unlockRecord {
                    Text("初訪解鎖：\(Self.dateFormatter.string(from: unlockRecord.unlockedAt))")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                } else {
                    Text("解鎖半徑：距離目標 \(Int(landmark.unlockRadiusMeters)) 公尺內自動解鎖")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Text("座標戳記：\(landmark.coordinate.formattedDecimal)")
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
            }

            Spacer(minLength: Space.xs)

            if unlockRecord != nil {
                CinnabarSealView(
                    titleTop: effectiveStage == .mastered ? "古蹟" : "踏查",
                    titleBottom: effectiveStage == .mastered ? "熟客金印" : "已解鎖",
                    shape: effectiveStage == .mastered ? .square : .circular,
                    size: 54,
                    animateDrop: false
                )
            }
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

    private func sectionHeading(title: String, icon: String) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.accent)
            Text(title)
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)
            Spacer()
        }
    }

    private var actionButtons: some View {
        VStack(spacing: Space.m) {
            if let certificate, let onOpenCertificate {
                Button {
                    MistTheme.Haptics.mediumImpact()
                    dismiss()
                    onOpenCertificate(certificate)
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "scroll.fill")
                        Text("查看專屬認證獎狀（\(certificate.certificateNumber)）")
                            .font(MistType.headline)
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(palette.accent)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("story_open_certificate_button")
            }

            if let onFlyToMap {
                Button {
                    MistTheme.Haptics.lightTap()
                    dismiss()
                    onFlyToMap(landmark)
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "map.fill")
                        Text("飛往地圖位置")
                            .font(MistType.headline)
                    }
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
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
                .accessibilityIdentifier("story_fly_to_map_button")
            }
        }
    }
}
