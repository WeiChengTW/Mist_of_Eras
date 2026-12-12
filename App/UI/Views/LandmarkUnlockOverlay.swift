import SwiftUI
import MistCore

/// 歷史遺跡解鎖慶祝動畫覆蓋層（保留 GoldenParticlesView 慶祝時刻與朱砂落印，採用單一強調色與 Dynamic Type）
public struct LandmarkUnlockOverlay: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let landmark: HistoricalLandmark
    let certificate: Certificate?
    let queueIndex: Int
    let queueTotal: Int
    let onReadStory: () -> Void
    let onViewCertificate: () -> Void
    let onDismiss: () -> Void

    @State private var fogParted: Bool = false
    @State private var cardVisible: Bool = false
    @State private var emblemScaled: Bool = false

    public init(
        landmark: HistoricalLandmark,
        certificate: Certificate?,
        queueIndex: Int = 1,
        queueTotal: Int = 1,
        onReadStory: @escaping () -> Void,
        onViewCertificate: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.landmark = landmark
        self.certificate = certificate
        self.queueIndex = queueIndex
        self.queueTotal = queueTotal
        self.onReadStory = onReadStory
        self.onViewCertificate = onViewCertificate
        self.onDismiss = onDismiss
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(fogParted ? (palette.isDark ? 0.68 : 0.48) : 0.84)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            // Celebratory particle burst & subtle compass aura (kept exclusively for landmark unlock moment)
            ZStack {
                CompassRoseView(
                    primaryColor: palette.accent,
                    secondaryColor: palette.accentDeep,
                    showsCardinalLabels: false,
                    isAnimated: !reduceMotion,
                    opacity: fogParted ? 0.16 : 0.0
                )
                .frame(width: 300, height: 300)
                .scaleEffect(fogParted || reduceMotion ? 1.0 : 0.6)

                if !reduceMotion {
                    GoldenParticlesView(accentColor: palette.accentBright, particleCount: 30)
                        .frame(width: 340, height: 340)
                }
            }
            .allowsHitTesting(false)

            VStack(spacing: Space.l) {
                HStack {
                    Text(L10n.tr("史蹟解鎖 · 初訪印記", lang: lang))
                        .font(MistType.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accent)
                    Spacer()
                    if queueTotal > 1 {
                        Text("\(queueIndex) / \(queueTotal)")
                            .font(MistType.caption)
                            .foregroundStyle(palette.secondaryText)
                    }
                }

                // Landmark crest + Cinnabar seal stamp
                ZStack {
                    Circle()
                        .fill(palette.accent.opacity(0.14))
                        .frame(width: 88, height: 88)
                        .overlay(
                            Circle()
                                .strokeBorder(palette.accent, lineWidth: 1.5)
                        )

                    Image(systemName: landmark.badgeIconName)
                        .font(MistType.display)
                        .foregroundStyle(palette.accent)
                        .scaleEffect(emblemScaled || reduceMotion ? 1.0 : 0.5)

                    CinnabarSealView(
                        titleTop: landmark.sealGrade.displayName(for: lang),
                        titleBottom: L10n.tr("認證落印", lang: lang),
                        grade: landmark.sealGrade,
                        size: 56,
                        animateDrop: true,
                        dropDelay: 0.30
                    )
                    .offset(x: 44, y: 26)
                }

                VStack(spacing: Space.xs) {
                    Text("\(landmark.era.displayName(for: lang)) · \(landmark.localizedYearBuilt(for: lang))")
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)

                    Text(landmark.localizedName(for: lang))
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)
                        .multilineTextAlignment(.center)

                    Text(landmark.localizedSubtitle(for: lang))
                        .font(MistType.body)
                        .foregroundStyle(palette.accent)
                        .multilineTextAlignment(.center)
                }

                Text(landmark.localizedSummary(for: lang))
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)

                if let certificate {
                    Divider()
                    HStack(spacing: Space.s) {
                        Image(systemName: "scroll")
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.fmt("已頒發：%@", lang: lang, landmark.localizedCertificateTitle(for: lang)))
                                .font(MistType.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                            Text(certificate.certificateNumber)
                                .font(MistType.mono)
                                .foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                    }
                }

                VStack(spacing: Space.s) {
                    Button {
                        MistTheme.Haptics.mediumImpact()
                        onReadStory()
                    } label: {
                        Text(L10n.tr("閱讀歷史故事", lang: lang))
                            .font(MistType.headline)
                            .foregroundStyle(palette.accentForeground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Space.m)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .fill(palette.accent)
                            )
                    }
                    .accessibilityIdentifier("unlock_read_story_button")

                    HStack(spacing: Space.s) {
                        if certificate != nil {
                            Button {
                                MistTheme.Haptics.lightTap()
                                onViewCertificate()
                            } label: {
                                Text(L10n.tr("查看獎狀", lang: lang))
                                    .font(MistType.body)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.accent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, Space.m)
                                    .background(
                                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                            .fill(palette.accent.opacity(0.12))
                                    )
                            }
                            .accessibilityIdentifier("unlock_view_certificate_button")
                        }

                        Button {
                            MistTheme.Haptics.lightTap()
                            onDismiss()
                        } label: {
                            Text(queueIndex < queueTotal ? L10n.tr("下一個", lang: lang) : L10n.tr("繼續探索", lang: lang))
                                .font(MistType.body)
                                .foregroundStyle(palette.secondaryText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, Space.m)
                                .background(
                                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                        .fill(palette.elevatedSurface)
                                )
                        }
                        .accessibilityIdentifier("unlock_dismiss_button")
                    }
                }
            }
            .padding(Space.xl)
            .cartographyGlass(cornerRadius: Radius.card)
            .padding(.horizontal, Space.xl)
            .scaleEffect(cardVisible || reduceMotion ? 1.0 : 0.90)
            .opacity(cardVisible ? 1.0 : 0.0)
        }
        .onAppear {
            MistTheme.Haptics.celebration()
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.2)) {
                    fogParted = true
                    cardVisible = true
                    emblemScaled = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.55)) { fogParted = true }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.80).delay(0.06)) { cardVisible = true }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.68).delay(0.14)) { emblemScaled = true }
            }
        }
    }
}
