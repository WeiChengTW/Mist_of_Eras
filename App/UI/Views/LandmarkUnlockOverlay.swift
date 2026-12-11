import SwiftUI
import MistCore

/// 歷史遺跡解鎖慶祝動畫覆蓋層（深淺色與多套主題自適應）
public struct LandmarkUnlockOverlay: View {
    @Environment(\.mistPalette) private var palette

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

    private var eraColor: Color {
        MistTheme.color(forHex: landmark.era.accentHex)
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(fogParted ? (palette.isDark ? 0.72 : 0.56) : 0.88)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            RadialGradient(
                colors: [
                    palette.accentBright.opacity(fogParted ? 0.36 : 0.05),
                    eraColor.opacity(fogParted ? 0.22 : 0.02),
                    Color.clear
                ],
                center: .center,
                startRadius: 20,
                endRadius: fogParted ? 300 : 80
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            ZStack {
                CompassRoseView(
                    primaryColor: palette.accentBright,
                    secondaryColor: eraColor,
                    showsCardinalLabels: true,
                    isAnimated: true,
                    opacity: fogParted ? 0.24 : 0.0
                )
                .frame(width: 340, height: 340)
                .scaleEffect(fogParted ? 1.0 : 0.55)

                GoldenParticlesView(accentColor: palette.accentBright, particleCount: 38)
                    .frame(width: 360, height: 360)
            }
            .allowsHitTesting(false)

            VStack(spacing: 18) {
                HStack {
                    Label("迷霧消散 · 史蹟重現", systemImage: "sparkles")
                        .font(.system(size: 11.5, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(palette.accent)

                    Spacer()

                    if queueTotal > 1 {
                        Text("\(queueIndex) / \(queueTotal)")
                            .font(MistTheme.metric(11.5, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.accent.opacity(0.22)))
                    }
                }

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [eraColor.opacity(0.82), eraColor.opacity(0.45)],
                                center: .center,
                                startRadius: 8,
                                endRadius: 56
                            )
                        )
                        .frame(width: 106, height: 106)
                        .overlay(
                            Circle()
                                .strokeBorder(palette.accentShimmerGradient, lineWidth: 2.5)
                        )
                        .shadow(color: palette.accent.opacity(0.45), radius: 18)

                    Image(systemName: landmark.badgeIconName)
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .scaleEffect(emblemScaled ? 1.0 : 0.4)

                    CinnabarSealView(
                        titleTop: "史蹟解鎖",
                        titleBottom: "認證落印",
                        shape: .square,
                        size: 58,
                        animateDrop: true,
                        dropDelay: 0.35
                    )
                    .offset(x: 48, y: 30)
                }
                .padding(.top, 4)

                HStack(spacing: 8) {
                    EraPillBadge(title: landmark.era.displayName, color: eraColor, icon: landmark.era.symbolName)
                    Text(landmark.yearBuilt)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                        .lineLimit(1)
                }

                VStack(spacing: 6) {
                    Text(landmark.name)
                        .font(MistTheme.serifTitle(24, weight: .black))
                        .foregroundStyle(palette.primaryText)
                        .multilineTextAlignment(.center)

                    Text(landmark.subtitle)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .multilineTextAlignment(.center)
                }

                Text(landmark.summary)
                    .font(.system(size: 13.5))
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .lineLimit(3)
                    .padding(.horizontal, 4)

                if let certificate {
                    HStack(spacing: 8) {
                        Image(systemName: "scroll.fill")
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("已頒發典藏獎狀：\(certificate.title)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                            Text("證書編號 \(certificate.certificateNumber)")
                                .font(MistTheme.mono(10.5))
                                .foregroundStyle(palette.accent)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.accent.opacity(palette.isDark ? 0.12 : 0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(palette.border.opacity(0.36), lineWidth: 1)
                    )
                }

                VStack(spacing: 10) {
                    Button {
                        MistTheme.Haptics.mediumImpact()
                        onReadStory()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "book.pages.fill")
                            Text("閱讀歷史故事")
                                .font(.system(size: 15.5, weight: .bold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13.5)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(palette.accentButtonGradient)
                        )
                    }
                    .accessibilityIdentifier("unlock_read_story_button")

                    HStack(spacing: 10) {
                        if certificate != nil {
                            Button {
                                MistTheme.Haptics.lightTap()
                                onViewCertificate()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.richtext.fill")
                                    Text("查看專屬獎狀")
                                        .font(.system(size: 14, weight: .semibold))
                                }
                                .foregroundStyle(Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(palette.sealGradient)
                                )
                            }
                            .accessibilityIdentifier("unlock_view_certificate_button")
                        }

                        Button {
                            MistTheme.Haptics.lightTap()
                            onDismiss()
                        } label: {
                            Text(queueIndex < queueTotal ? "下一個解鎖" : "繼續探索")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(palette.elevatedSurface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .strokeBorder(palette.border.opacity(0.32), lineWidth: 1)
                                )
                        }
                        .accessibilityIdentifier("unlock_dismiss_button")
                    }
                }
                .padding(.top, 4)
            }
            .padding(22)
            .cartographyGlass(cornerRadius: 26, borderOpacity: 0.55, shadowRadius: 28)
            .overlay(CornerFiligreeOverlay(color: palette.border.opacity(0.55), inset: 12, armLength: 14))
            .padding(.horizontal, 22)
            .scaleEffect(cardVisible ? 1.0 : 0.86)
            .opacity(cardVisible ? 1.0 : 0.0)
        }
        .onAppear {
            MistTheme.Haptics.celebration()
            withAnimation(.easeOut(duration: 0.65)) {
                fogParted = true
            }
            withAnimation(.spring(response: 0.52, dampingFraction: 0.78).delay(0.08)) {
                cardVisible = true
            }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.62).delay(0.18)) {
                emblemScaled = true
            }
        }
    }
}
