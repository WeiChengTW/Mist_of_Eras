import SwiftUI
import MistCore

/// 雜誌級歷史遺跡介紹與故事頁（克制博物館風：初訪全解鎖故事與冷知識、三階熟客印記進度與個人足跡日記）
public struct LandmarkStorySheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    let landmark: HistoricalLandmark
    let unlockRecord: UnlockedLandmarkRecord?
    let unlockStage: LandmarkUnlockStage
    let visitCount: Int
    let certificate: Certificate?
    let isWishlisted: Bool
    let existingNote: LandmarkNote?
    let isSpeechSpeakingThisLandmark: Bool
    let isSpeechPaused: Bool
    let onToggleWishlist: (() -> Void)?
    let onSaveNote: ((String, String) -> Void)?
    let onDeleteNote: (() -> Void)?
    let onSpeakStory: (() -> Void)?
    let onToggleSpeechPause: (() -> Void)?
    let onStopSpeech: (() -> Void)?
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
        isSpeechSpeakingThisLandmark: Bool = false,
        isSpeechPaused: Bool = false,
        onToggleWishlist: (() -> Void)? = nil,
        onSaveNote: ((String, String) -> Void)? = nil,
        onDeleteNote: (() -> Void)? = nil,
        onSpeakStory: (() -> Void)? = nil,
        onToggleSpeechPause: (() -> Void)? = nil,
        onStopSpeech: (() -> Void)? = nil,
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
        self.isSpeechSpeakingThisLandmark = isSpeechSpeakingThisLandmark
        self.isSpeechPaused = isSpeechPaused
        self.onToggleWishlist = onToggleWishlist
        self.onSaveNote = onSaveNote
        self.onDeleteNote = onDeleteNote
        self.onSpeakStory = onSpeakStory
        self.onToggleSpeechPause = onToggleSpeechPause
        self.onStopSpeech = onStopSpeech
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

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: Space.xl) {
                        heroBanner

                        VStack(alignment: .leading, spacing: Space.xl) {
                            discoveryStampCard

                            if onSpeakStory != nil {
                                audioGuideBar
                            }

                            // Editorial summary lead
                            Text(landmark.localizedSummary(for: lang))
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
                                    Text(L10n.fmt("史料出處：%@", lang: lang, L10n.tr(attribution, lang: lang)))
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.mutedText)
                                }
                            }

                            if !landmark.contributors.isEmpty {
                                HStack(alignment: .top, spacing: Space.s) {
                                    Image(systemName: "person.2")
                                        .font(.caption)
                                        .foregroundStyle(palette.mutedText)
                                    Text(L10n.fmt("故事貢獻：%@", lang: lang, landmark.contributors.joined(separator: L10n.tr("、", lang: lang))))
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
                                Text(isWishlisted ? L10n.tr("已收藏", lang: lang) : L10n.tr("想去", lang: lang))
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
                    .accessibilityLabel(L10n.tr("關閉故事頁", lang: lang))
                    .accessibilityIdentifier("story_close_button")
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Restrained Museum Audio Guide Bar

    private var audioGuideBar: some View {
        HStack(spacing: Space.m) {
            Image(systemName: isSpeechSpeakingThisLandmark && !isSpeechPaused ? "speaker.wave.2.fill" : "headphones")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.accent)
                .frame(width: 32, height: 32)
                .background(Circle().fill(palette.accent.opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("語音導覽", lang: lang))
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                Text(isSpeechSpeakingThisLandmark
                     ? (isSpeechPaused ? L10n.tr("已暫停朗讀", lang: lang) : L10n.tr("正在朗讀古蹟故事…", lang: lang))
                     : L10n.tr("依目前語言朗讀，自動輕壓背景音樂", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: Space.xs)

            if isSpeechSpeakingThisLandmark {
                Button {
                    MistTheme.Haptics.lightTap()
                    onToggleSpeechPause?()
                } label: {
                    Image(systemName: isSpeechPaused ? "play.fill" : "pause.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accentForeground)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(palette.accent))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr(isSpeechPaused ? "繼續語音導覽" : "暫停語音導覽", lang: lang))
                .accessibilityIdentifier("story_speech_pause_button")

                Button {
                    MistTheme.Haptics.lightTap()
                    onStopSpeech?()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.primaryText)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(palette.elevatedSurface))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("停止語音導覽", lang: lang))
                .accessibilityIdentifier("story_speech_stop_button")
            } else {
                Button {
                    MistTheme.Haptics.lightTap()
                    onSpeakStory?()
                } label: {
                    Text(L10n.tr("朗讀", lang: lang))
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, Space.m)
                        .padding(.vertical, Space.s)
                        .background(Capsule().fill(palette.accent))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.fmt("開始語音導覽朗讀%@", lang: lang, landmark.localizedName(for: lang)))
                .accessibilityIdentifier("story_speech_play_button")
            }
        }
        .padding(Space.m)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    // MARK: - Story Content & Patron Seal Progression

    private var isLandmarkUnlocked: Bool {
        effectiveStage.unlocksFullContent || unlockRecord != nil
    }

    @ViewBuilder
    private var progressiveStoryContent: some View {
        if isLandmarkUnlocked {
            patronSealProgressCard

            let fullText = landmark.localizedFullStory(for: lang)
            if !fullText.isEmpty {
                VStack(alignment: .leading, spacing: Space.m) {
                    sectionHeading(title: L10n.tr("歷史長卷", lang: lang), icon: "book.closed.fill")
                    Text(fullText)
                        .font(MistType.body)
                        .foregroundStyle(palette.secondaryText)
                        .lineSpacing(7)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let eraLayers = landmark.eraLayers, !eraLayers.isEmpty {
                eraLayersSection(eraLayers)
            }

            if !landmark.architecturalHighlights.isEmpty {
                highlightsListView
            }

            if !landmark.funFact.isEmpty {
                funFactCard
            }
        } else {
            if !landmark.architecturalHighlights.isEmpty {
                highlightsListView
            }

            lockedHintCard(
                stageBadge: landmark.contentTier == .featured ? L10n.tr("尚未踏足", lang: lang) : L10n.tr("登錄古蹟 · 未踏足", lang: lang),
                title: landmark.contentTier == .featured ? L10n.tr("迷霧籠罩中的歷史檔案", lang: lang) : L10n.tr("親臨現場即可點亮此文化資產", lang: lang),
                subtitle: {
                    let layerHint = (landmark.eraLayers?.isEmpty == false)
                        ? L10n.fmt("（收錄 %d 層時代地層剖面）", lang: lang, landmark.eraLayers?.count ?? 0)
                        : ""
                    let effectiveRadius = Int(min(landmark.unlockRadiusMeters, FogConfiguration.default.maxLandmarkUnlockRadiusMeters).rounded())
                    return L10n.fmt("步行或以虛擬漫步靠近「%1$@」%2$d 公尺內，第 1 次抵達即可完整解鎖歷史故事、建築亮點與冷知識%3$@，重訪可累積「初訪 → 熟客 → 守護者」印記。", lang: lang, landmark.localizedName(for: lang), effectiveRadius, layerHint)
                }()
            )
        }
    }

    /// C3 時代地層剖面垂直時間線
    private func eraLayersSection(_ layers: [LandmarkEraLayer]) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            sectionHeading(title: L10n.tr("時代地層", lang: lang), icon: "square.3.layers.3d")

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(layers.enumerated()), id: \.element.id) { index, layer in
                    HStack(alignment: .top, spacing: Space.m) {
                        VStack(spacing: 0) {
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 8, height: 8)
                                .padding(.top, 5)
                            if index < layers.count - 1 {
                                Rectangle()
                                    .fill(palette.subtleBorder)
                                    .frame(width: 1)
                                    .frame(maxHeight: .infinity)
                            }
                        }
                        .frame(width: 10)

                        VStack(alignment: .leading, spacing: Space.xs) {
                            HStack(spacing: Space.xs) {
                                Text(layer.periodLabel)
                                    .font(MistType.editorialNumber)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.accent)
                                Text("· \(layer.era.shortTitle(for: lang))")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                            }

                            Text(layer.title)
                                .font(MistType.headline)
                                .foregroundStyle(palette.primaryText)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(layer.description)
                                .font(MistType.body)
                                .foregroundStyle(palette.secondaryText)
                                .lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.bottom, index < layers.count - 1 ? Space.l : 0)
                    }
                }
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
        .accessibilityIdentifier("story_era_layers_section")
    }

    /// 熟客印記三階進度卡（初訪 1 次 → 熟客 2 次 → 守護者 3+ 次）
    private var patronSealProgressCard: some View {
        let visits = max(1, visitCount)
        let tiers: [(stage: LandmarkUnlockStage, requirement: String, minVisits: Int)] = [
            (.summaryOnly, L10n.tr("1 次", lang: lang), 1),
            (.storyUnlocked, L10n.tr("2 次", lang: lang), 2),
            (.mastered, L10n.tr("3+ 次", lang: lang), 3)
        ]

        let nextHint: String = {
            switch visits {
            case ...1:
                return L10n.tr("已獲得初訪印記並完整解鎖故事與冷知識；再造訪 1 次升級為「熟客印記」。", lang: lang)
            case 2:
                return L10n.tr("已升級為熟客印記；再造訪 1 次即可晉升為「古蹟守護者」。", lang: lang)
            default:
                return L10n.fmt("已晉升「古蹟守護者」，累積造訪 %d 次並永誌守護者方章。", lang: lang, visits)
            }
        }()

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                Image(systemName: visits >= 3 ? "seal.fill" : "seal")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.accent)
                Text(L10n.tr("熟客印記", lang: lang))
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text(visits >= 3 ? L10n.tr("古蹟守護者", lang: lang) : L10n.fmt("已造訪 %d 次", lang: lang, visits))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, Space.s)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accent.opacity(0.12)))
            }

            HStack(spacing: 0) {
                ForEach(Array(tiers.enumerated()), id: \.offset) { idx, tier in
                    let reached = visits >= tier.minVisits
                    VStack(spacing: Space.xs) {
                        ZStack {
                            Circle()
                                .fill(reached ? palette.accent : palette.elevatedSurface)
                                .frame(width: 24, height: 24)
                            Circle()
                                .strokeBorder(reached ? palette.accent : palette.subtleBorder, lineWidth: 1)
                                .frame(width: 24, height: 24)
                            if reached {
                                Image(systemName: tier.stage == .mastered ? "crown.fill" : "checkmark")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(palette.accentForeground)
                            } else {
                                Text("\(tier.minVisits)")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                            }
                        }

                        Text(tier.stage.sealTitle(for: lang))
                            .font(MistType.caption.weight(reached ? .semibold : .regular))
                            .foregroundStyle(reached ? palette.primaryText : palette.mutedText)

                        Text(tier.requirement)
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                    }
                    .frame(maxWidth: .infinity)

                    if idx < tiers.count - 1 {
                        let lineFilled = visits >= tiers[idx + 1].minVisits
                        Rectangle()
                            .fill(lineFilled ? palette.accent : palette.mistVeil)
                            .frame(height: 2)
                            .padding(.bottom, 30)
                    }
                }
            }

            Divider().overlay(palette.subtleBorder)

            Text(nextHint)
                .font(MistType.caption)
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(3.5)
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
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
        .accessibilityIdentifier("story_patron_seal_card")
    }

    private func lockedHintCard(stageBadge: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            EraPillBadge(title: stageBadge, color: palette.accent, icon: "lock.fill")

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
            sectionHeading(title: L10n.tr("建築與文化亮點", lang: lang), icon: "building.columns.fill")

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
                Text(L10n.tr("歷史冷知識 · 檔案筆記", lang: lang))
                    .font(MistType.headline)
                    .foregroundStyle(palette.primaryText)
                Spacer()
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
            if let category = landmark.localizedCategory(for: lang) {
                HStack(spacing: Space.s) {
                    Image(systemName: "rosette")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text(L10n.fmt("文資級別：%@", lang: lang, category))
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
                    Text(L10n.fmt("地點位址：%@", lang: lang, address))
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
                sectionHeading(title: L10n.tr("我的足跡日記", lang: lang), icon: "pencil.and.outline")
                if noteSavedBanner {
                    HStack(spacing: Space.xs) {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 6, height: 6)
                        Text(L10n.tr("已儲存", lang: lang))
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
                            Text(L10n.tr(mood, lang: lang))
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

            TextField(L10n.fmt("記錄你造訪「%@」的心情、天氣或旅途故事…", lang: lang, landmark.localizedName(for: lang)), text: $draftNoteText, axis: .vertical)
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
                    Label(L10n.tr("儲存日記", lang: lang), systemImage: "checkmark.circle.fill")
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
                        Label(L10n.tr("清除", lang: lang), systemImage: "trash")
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
                    Text(formattedDate(updated))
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
                    EraPillBadge(title: landmark.era.displayName(for: lang), color: Color.white, icon: landmark.era.symbolName)
                    EraPillBadge(
                        title: landmark.contentTier == .featured ? L10n.tr("典藏故事", lang: lang) : L10n.tr("登錄古蹟", lang: lang),
                        color: Color.white,
                        icon: landmark.contentTier == .featured ? "star.fill" : "building.columns"
                    )
                }

                Text(landmark.localizedName(for: lang))
                    .font(MistType.display)
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text(landmark.localizedSubtitle(for: lang))
                    .font(MistType.body)
                    .foregroundStyle(Color.white.opacity(0.90))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: Space.l) {
                    Label(landmark.localizedYearBuilt(for: lang), systemImage: "calendar")
                    Label("\(landmark.localizedCountry(for: lang)) · \(landmark.city)", systemImage: "mappin.and.ellipse")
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
                    Text(unlockRecord != nil ? L10n.fmt("%1$@ · 已造訪 %2$d 次", lang: lang, effectiveStage.displayName(for: lang), max(1, visitCount)) : L10n.tr("尚未踏足此處迷霧", lang: lang))
                        .font(MistType.headline)
                        .foregroundStyle(palette.primaryText)
                }

                if let unlockRecord {
                    Text(L10n.fmt("初訪解鎖：%@", lang: lang, formattedDate(unlockRecord.unlockedAt)))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                } else {
                    let effectiveRadius = Int(min(landmark.unlockRadiusMeters, FogConfiguration.default.maxLandmarkUnlockRadiusMeters).rounded())
                    Text(L10n.fmt("解鎖半徑：距離目標 %d 公尺內自動解鎖", lang: lang, effectiveRadius))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                Text(L10n.fmt("座標戳記：%@", lang: lang, landmark.coordinate.formattedDecimal))
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
            }

            Spacer(minLength: Space.xs)

            if unlockRecord != nil {
                let sealSpec: (top: String, bottom: String) = {
                    switch effectiveStage {
                    case .mastered:
                        return (landmark.sealGrade.displayName(for: lang), L10n.tr("守護者", lang: lang))
                    case .storyUnlocked:
                        return (landmark.sealGrade.displayName(for: lang), L10n.tr("熟客", lang: lang))
                    case .summaryOnly, .locked:
                        return (landmark.sealGrade.displayName(for: lang), L10n.tr("初訪", lang: lang))
                    }
                }()
                CinnabarSealView(
                    titleTop: sealSpec.top,
                    titleBottom: sealSpec.bottom,
                    grade: landmark.sealGrade,
                    patronStage: effectiveStage,
                    size: 56,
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
                        Text(L10n.fmt("查看專屬認證獎狀（%@）", lang: lang, certificate.certificateNumber))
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
                        Text(L10n.tr("飛往地圖位置", lang: lang))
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
