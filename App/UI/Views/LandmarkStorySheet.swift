import SwiftUI
import MistCore

/// 雜誌級歷史遺跡介紹與故事頁（完整適配深淺色與 6 套成套主題配色）
public struct LandmarkStorySheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let landmark: HistoricalLandmark
    let unlockRecord: UnlockedLandmarkRecord?
    let certificate: Certificate?
    let isWishlisted: Bool
    let onToggleWishlist: (() -> Void)?
    let onOpenCertificate: ((Certificate) -> Void)?
    let onFlyToMap: ((HistoricalLandmark) -> Void)?

    public init(
        landmark: HistoricalLandmark,
        unlockRecord: UnlockedLandmarkRecord?,
        certificate: Certificate?,
        isWishlisted: Bool = false,
        onToggleWishlist: (() -> Void)? = nil,
        onOpenCertificate: ((Certificate) -> Void)? = nil,
        onFlyToMap: ((HistoricalLandmark) -> Void)? = nil
    ) {
        self.landmark = landmark
        self.unlockRecord = unlockRecord
        self.certificate = certificate
        self.isWishlisted = isWishlisted
        self.onToggleWishlist = onToggleWishlist
        self.onOpenCertificate = onOpenCertificate
        self.onFlyToMap = onFlyToMap
    }

    private var eraColor: Color {
        MistTheme.color(forHex: landmark.era.accentHex)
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

                            VStack(alignment: .leading, spacing: 10) {
                                sectionHeading(title: "歷史長卷", icon: "book.closed.fill")
                                Text(landmark.fullStory)
                                    .font(.system(size: 15.5, weight: .regular))
                                    .foregroundStyle(palette.secondaryText)
                                    .lineSpacing(7.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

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

                            // Historical Fun Fact (Parchment Callout — authentic editorial card)
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Image(systemName: "lightbulb.max.fill")
                                        .foregroundStyle(MistTheme.deepCinnabar)
                                    Text("歷史冷知識 · 檔案筆記")
                                        .font(MistTheme.serifTitle(15, weight: .bold))
                                        .foregroundStyle(palette.parchmentInk)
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

                            actionButtons
                                .padding(.top, 4)
                                .padding(.bottom, 28)
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .ignoresSafeArea(edges: .top)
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

            // Scrim for guaranteed WCAG AAA legibility of white banner typography
            LinearGradient(
                colors: [Color.black.opacity(0.15), Color.black.opacity(0.55)],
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
                    EraPillBadge(title: "\(landmark.country) · \(landmark.region)", color: Color.white, icon: "mappin.and.ellipse")
                }

                Text(landmark.name)
                    .font(MistTheme.serifTitle(28, weight: .black))
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 3)

                Text(landmark.subtitle)
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))

                HStack(spacing: 14) {
                    Label(landmark.yearBuilt, systemImage: "calendar")
                    Label(landmark.era.timeSpanDescription, systemImage: "hourglass")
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
                    Text(unlockRecord != nil ? "已親履解鎖此歷史遺跡" : "尚未踏足此處迷霧")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                }

                if let unlockRecord {
                    Text("解鎖時間：\(Self.dateFormatter.string(from: unlockRecord.unlockedAt))")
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
                    titleTop: "踏查",
                    titleBottom: "已解鎖",
                    shape: .circular,
                    size: 54,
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
                .font(MistTheme.serifTitle(18, weight: .bold))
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
