import SwiftUI
import MistCore

/// 精裝古風「歷史遺跡探索認證獎狀」可重用畫布（保留羊皮紙漸層與四角飾線，全面改用 Dynamic Type）
public struct CertificateCanvasView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    let serialNumber: String
    let explorerName: String
    let awardTitle: String
    let subjectName: String
    let commentary: String
    let issuedDateText: String
    let coordinateText: String
    let sealTopText: String
    let sealBottomText: String
    let sealGrade: SealGrade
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
        sealGrade: SealGrade? = nil,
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
        self.sealGrade = sealGrade ?? (sealShape == .square ? .nationalMonument : .municipalMonument)
        self.animateSeal = animateSeal
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.parchmentGradient)

            cartographyBackdrop
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))

            CompassRoseView(
                primaryColor: MistTheme.burnishedBronze,
                secondaryColor: MistTheme.antiqueGold,
                showsCardinalLabels: true,
                isAnimated: false,
                opacity: 0.08
            )
            .frame(width: 220, height: 220)

            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(MistTheme.burnishedBronze.opacity(0.85), lineWidth: 2)
                .padding(Space.s)

            RoundedRectangle(cornerRadius: Space.s, style: .continuous)
                .strokeBorder(MistTheme.burnishedBronze.opacity(0.55), lineWidth: 0.8)
                .padding(Space.m + 2)

            CornerFiligreeOverlay(color: MistTheme.burnishedBronze, inset: Space.l + 2, armLength: 16)

            VStack(spacing: Space.l) {
                VStack(spacing: Space.s) {
                    HStack(spacing: Space.s) {
                        ornamentalRule
                        CompassRoseView(
                            primaryColor: MistTheme.burnishedBronze,
                            secondaryColor: MistTheme.antiqueGold,
                            opacity: 0.85
                        )
                        .frame(width: 22, height: 22)
                        ornamentalRule
                    }

                    Text(L10n.tr("MIST OF ERAS · 時代迷霧歷史探勘局", lang: lang))
                        .font(MistType.caption)
                        .tracking(1.5)
                        .foregroundStyle(palette.parchmentSepia)

                    Text(awardTitle)
                        .font(MistType.title)
                        .foregroundStyle(palette.parchmentInk)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, Space.s)

                VStack(spacing: Space.xs) {
                    Text(L10n.tr("茲證明探索者", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.parchmentSepia)

                    Text(explorerName.isEmpty ? L10n.tr("時代旅人", lang: lang) : explorerName)
                        .font(MistType.display)
                        .foregroundStyle(palette.parchmentInk)
                        .padding(.horizontal, Space.l)
                        .padding(.bottom, Space.xs)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(MistTheme.burnishedBronze.opacity(0.5))
                                .frame(height: 1)
                        }
                }

                VStack(spacing: Space.xs) {
                    Text(L10n.tr("親履實境撥開歷史迷霧，成功解鎖典藏史蹟", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.parchmentSepia)

                    Text(L10n.fmt("「%@」", lang: lang, subjectName))
                        .font(MistType.title)
                        .foregroundStyle(MistTheme.deepCinnabar)
                        .multilineTextAlignment(.center)
                }

                Text(commentary)
                    .font(MistType.body)
                    .foregroundStyle(palette.parchmentInk.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.s)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(MistTheme.burnishedBronze.opacity(0.07))
                    )

                HStack(alignment: .bottom, spacing: Space.m) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        metadataRow(label: L10n.tr("證書編號", lang: lang), value: serialNumber)
                        metadataRow(label: L10n.tr("頒發日期", lang: lang), value: issuedDateText)
                        metadataRow(label: L10n.tr("地理座標", lang: lang), value: coordinateText)
                    }

                    Spacer(minLength: Space.xs)

                    CinnabarSealView(
                        titleTop: sealTopText,
                        titleBottom: sealBottomText,
                        grade: sealGrade,
                        size: 72,
                        animateDrop: animateSeal,
                        dropDelay: 0.25
                    )
                }
                .padding(.top, Space.xs)
            }
            .padding(.horizontal, Space.xl)
            .padding(.vertical, Space.xl)
        }
        .shadow(color: Color.black.opacity(0.12), radius: 8, x: 0, y: 4)
    }

    private var ornamentalRule: some View {
        Rectangle()
            .fill(MistTheme.burnishedBronze.opacity(0.45))
            .frame(width: 44, height: 1)
    }

    private func metadataRow(label: String, value: String) -> some View {
        HStack(spacing: Space.xs) {
            Text(label)
                .font(MistType.caption)
                .foregroundStyle(palette.parchmentSepia)
            Text(value)
                .font(MistType.mono)
                .foregroundStyle(palette.parchmentInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var cartographyBackdrop: some View {
        Canvas { context, size in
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
