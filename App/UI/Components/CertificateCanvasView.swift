import SwiftUI

/// 精裝古風「歷史遺跡探索認證獎狀」可重用畫布（同時供互動預覽與 ImageRenderer 匯出高解析圖片）
public struct CertificateCanvasView: View {
    @Environment(\.mistPalette) private var palette

    let serialNumber: String
    let explorerName: String
    let awardTitle: String
    let subjectName: String
    let commentary: String
    let issuedDateText: String
    let coordinateText: String
    let sealTopText: String
    let sealBottomText: String
    let sealShape: CinnabarSealView.ShapeKind
    let animateSeal: Bool

    public init(
        serialNumber: String,
        explorerName: String,
        awardTitle: String,
        subjectName: String,
        commentary: String,
        issuedDateText: String,
        coordinateText: String,
        sealTopText: String = "時代迷霧",
        sealBottomText: String = "古蹟認證",
        sealShape: CinnabarSealView.ShapeKind = .square,
        animateSeal: Bool = true
    ) {
        self.serialNumber = serialNumber
        self.explorerName = explorerName
        self.awardTitle = awardTitle
        self.subjectName = subjectName
        self.commentary = commentary
        self.issuedDateText = issuedDateText
        self.coordinateText = coordinateText
        self.sealTopText = sealTopText
        self.sealBottomText = sealBottomText
        self.sealShape = sealShape
        self.animateSeal = animateSeal
    }

    public var body: some View {
        ZStack {
            // Warm aged parchment background harmonized with active theme
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.parchmentGradient)

            // Subtle parchment vignette & cartography grid lines
            cartographyBackdrop
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Watermark compass rose
            CompassRoseView(
                primaryColor: MistTheme.burnishedBronze,
                secondaryColor: MistTheme.antiqueGold,
                showsCardinalLabels: true,
                isAnimated: false,
                opacity: 0.085
            )
            .frame(width: 230, height: 230)

            // Double ornate antique gold borders
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(MistTheme.goldShimmerGradient, lineWidth: 3)
                .padding(8)

            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(MistTheme.burnishedBronze.opacity(0.65), lineWidth: 1)
                .padding(14)

            CornerFiligreeOverlay(color: MistTheme.burnishedBronze, inset: 17, armLength: 18)

            // Certificate editorial layout
            VStack(spacing: 14) {
                // Header crest
                VStack(spacing: 5) {
                    HStack(spacing: 8) {
                        ornamentalRule
                        CompassRoseView(
                            primaryColor: MistTheme.burnishedBronze,
                            secondaryColor: MistTheme.antiqueGold,
                            opacity: 0.9
                        )
                        .frame(width: 24, height: 24)
                        ornamentalRule
                    }

                    Text("MIST OF ERAS · 時代迷霧歷史探勘局")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(2.0)
                        .foregroundStyle(MistTheme.sepiaInk)

                    Text(awardTitle)
                        .font(MistTheme.serifTitle(22, weight: .black))
                        .tracking(2.2)
                        .foregroundStyle(MistTheme.inkBlack)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)

                // Recipient
                VStack(spacing: 6) {
                    Text("茲證明探索者")
                        .font(MistTheme.serifTitle(12, weight: .medium))
                        .foregroundStyle(MistTheme.sepiaInk)

                    Text(explorerName.isEmpty ? "時代旅人" : explorerName)
                        .font(MistTheme.serifTitle(26, weight: .bold))
                        .foregroundStyle(MistTheme.inkBlack)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 4)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(MistTheme.burnishedBronze.opacity(0.55))
                                .frame(height: 1.2)
                        }
                }

                // Landmark / Achievement highlight
                VStack(spacing: 6) {
                    Text("親履實境撥開歷史迷霧，成功解鎖典藏史蹟")
                        .font(MistTheme.serifTitle(12, weight: .regular))
                        .foregroundStyle(MistTheme.sepiaInk)

                    Text("「\(subjectName)」")
                        .font(MistTheme.serifTitle(19, weight: .bold))
                        .foregroundStyle(MistTheme.deepCinnabar)
                        .multilineTextAlignment(.center)
                }

                // Historical commentary
                Text(commentary)
                    .font(MistTheme.serifTitle(12.5, weight: .regular))
                    .foregroundStyle(MistTheme.inkBlack.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4.5)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(MistTheme.burnishedBronze.opacity(0.07))
                    )

                // Footer metadata + Cinnabar Seal
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        metadataRow(label: "證書編號", value: serialNumber)
                        metadataRow(label: "頒發日期", value: issuedDateText)
                        metadataRow(label: "地理座標", value: coordinateText)
                    }

                    Spacer(minLength: 4)

                    CinnabarSealView(
                        titleTop: sealTopText,
                        titleBottom: sealBottomText,
                        shape: sealShape,
                        size: 76,
                        animateDrop: animateSeal,
                        dropDelay: 0.25
                    )
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 24)
        }
        .shadow(color: Color.black.opacity(0.45), radius: 22, x: 0, y: 12)
    }

    private var ornamentalRule: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [.clear, MistTheme.burnishedBronze.opacity(0.65), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 48, height: 1)
    }

    private func metadataRow(label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(MistTheme.sepiaInk.opacity(0.85))
            Text(value)
                .font(MistTheme.mono(10.5, weight: .semibold))
                .foregroundStyle(MistTheme.inkBlack)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var cartographyBackdrop: some View {
        Canvas { context, size in
            // Faint latitude/longitude cartographic lines
            let step: CGFloat = 38
            var path = Path()
            var x: CGFloat = step
            while x < size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = step
            while y < size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            context.stroke(path, with: .color(MistTheme.burnishedBronze.opacity(0.06)), lineWidth: 0.6)
        }
        .allowsHitTesting(false)
    }
}
