import SwiftUI
import MistCore
#if canImport(UIKit)
import UIKit
#endif

/// 精裝古風歷史遺跡探索獎狀檢視頁（克制博物館背景襯托典藏獎狀，支援 3x ImageRenderer 高清分享匯出）
public struct CertificateDetailView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    let certificate: Certificate
    let explorerNameOverride: String?
    let onUpdateExplorerName: ((String) -> Void)?

    @State private var isEditingName: Bool = false
    @State private var draftName: String = ""
    @State private var selectedFormat: SocialShareFormat = .post4x5
    @State private var shareItems: [Any] = []
    @State private var isShowingShareSheet: Bool = false
    @State private var exportStatusMessage: String?

    public init(
        certificate: Certificate,
        explorerNameOverride: String? = nil,
        onUpdateExplorerName: ((String) -> Void)? = nil
    ) {
        self.certificate = certificate
        self.explorerNameOverride = explorerNameOverride
        self.onUpdateExplorerName = onUpdateExplorerName
    }

    private var effectiveExplorerName: String {
        if let override = explorerNameOverride, !override.isEmpty {
            return override
        }
        return certificate.explorerName
    }

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        switch lang.resolved {
        case .traditionalChinese, .system:
            f.dateFormat = "yyyy年MM月dd日"
        case .japanese:
            f.dateFormat = "yyyy年MM月dd日"
        case .english:
            f.dateStyle = .medium
        }
        return f.string(from: date)
    }

    private var resolvedSealGrade: SealGrade {
        if let explicit = certificate.sealGrade {
            return explicit
        }
        return (certificate.sealStyle == .cinnabarClassic || certificate.sealStyle == .imperialGold)
            ? .nationalMonument
            : .municipalMonument
    }

    private var sealTopAndBottom: (String, String, SealGrade) {
        let grade = resolvedSealGrade
        if certificate.sealGrade != nil {
            return (grade.displayName(for: lang), L10n.tr("認證印", lang: lang), grade)
        }
        let texts = certificate.sealStyle.sealTexts(for: lang)
        return (texts.top, texts.bottom, grade)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Space.l) {
                        HStack(spacing: Space.s) {
                            Image(systemName: "seal.fill")
                                .font(.caption)
                                .foregroundStyle(palette.sealColor)
                            Text("\(resolvedSealGrade.displayName(for: lang)) · \(L10n.tr(resolvedSealGrade.formTitle, lang: lang))")
                                .font(MistType.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                        }
                        .padding(.top, Space.s)

                        SocialShareFormatPicker(selectedFormat: $selectedFormat)
                            .padding(.horizontal, Space.l)

                        certificatePreviewStage
                            .padding(.horizontal, Space.l)

                        if let exportStatusMessage {
                            HStack(spacing: Space.s) {
                                Circle()
                                    .fill(palette.secondaryAccent)
                                    .frame(width: 6, height: 6)
                                Text(exportStatusMessage)
                                    .font(MistType.caption.weight(.semibold))
                                    .foregroundStyle(palette.primaryText)
                            }
                            .padding(.horizontal, Space.m)
                            .padding(.vertical, Space.s)
                            .background(Capsule().fill(palette.surface))
                            .overlay(Capsule().strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                            .transition(.opacity.combined(with: .scale))
                        }

                        VStack(spacing: Space.m) {
                            SocialShareActionButtons(
                                onShareInstagram: { shareToInstagram() },
                                onShareOther: { shareViaSystemSheet() }
                            )

                            if onUpdateExplorerName != nil {
                                Button {
                                    draftName = effectiveExplorerName
                                    isEditingName = true
                                } label: {
                                    HStack(spacing: Space.s) {
                                        Image(systemName: "pencil.line")
                                        Text(L10n.fmt("修改探索者署名（目前：%@）", lang: lang, effectiveExplorerName))
                                            .font(MistType.body.weight(.semibold))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)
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
                            }
                        }
                        .padding(.horizontal, Space.l)
                        .padding(.bottom, Space.xl)
                    }
                }
            }
            .navigationTitle(L10n.tr("典藏認證獎狀", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("完成", lang: lang)) {
                        dismiss()
                    }
                    .foregroundStyle(palette.accent)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("certificate_done_button")
                }
            }
            .alert(L10n.tr("修改探索者署名", lang: lang), isPresented: $isEditingName) {
                TextField(L10n.tr("請輸入您的探索者名稱", lang: lang), text: $draftName)
                Button(L10n.tr("取消", lang: lang), role: .cancel) {}
                Button(L10n.tr("儲存署名", lang: lang)) {
                    let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        onUpdateExplorerName?(trimmed)
                    }
                }
            } message: {
                Text(L10n.tr("新署名將套用於此獎狀與未來頒發的所有歷史認證證書。", lang: lang))
            }
            .onChange(of: selectedFormat) { _, _ in
                exportStatusMessage = nil
            }
            .sheet(isPresented: $isShowingShareSheet) {
                #if canImport(UIKit)
                if !shareItems.isEmpty {
                    SocialActivityShareSheet(items: shareItems)
                }
                #endif
            }
        }
    }

    private var certificatePreviewStage: some View {
        ZStack {
            if selectedFormat.isTransparent {
                TransparencyCheckerboardBackground()
                certificateTransparentSticker(animateSeal: true)
                    .padding(Space.l)
            } else {
                palette.backgroundMid
                certificateCanvas(animateSeal: true)
                    .padding(selectedFormat == .story9x16 ? Space.m : Space.xs)
            }
        }
        .aspectRatio(selectedFormat.aspectRatio, contentMode: .fit)
        .frame(maxWidth: selectedFormat == .story9x16 ? 290 : 350)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
    }

    private func certificateTransparentSticker(animateSeal: Bool) -> some View {
        let seal = sealTopAndBottom
        return VStack(spacing: Space.m) {
            CinnabarSealView(
                titleTop: seal.0,
                titleBottom: seal.1,
                grade: seal.2,
                size: 86,
                animateDrop: animateSeal
            )

            Text(L10n.fmt("「%@」", lang: lang, certificate.localizedSubjectName(for: lang)))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)
                .multilineTextAlignment(.center)

            Text("\(effectiveExplorerName) · \(formattedDate(certificate.issuedAt))")
                .font(MistType.caption.weight(.semibold))
                .foregroundStyle(palette.accent)

            Text(certificate.coordinate.formattedDecimal)
                .font(MistType.mono)
                .foregroundStyle(palette.secondaryText)
        }
        .padding(Space.l)
        .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.16), radius: 3, y: 1)
    }

    @ViewBuilder
    private func exportableCertificateContent(for format: SocialShareFormat) -> some View {
        if format.isTransparent {
            certificateTransparentSticker(animateSeal: false)
        } else {
            certificateCanvas(animateSeal: false)
        }
    }

    private var certificateShareCaption: String {
        L10n.fmt("我在「時代迷霧」解鎖了「%@」典藏認證獎狀！", lang: lang, certificate.localizedSubjectName(for: lang))
    }

    private func certificateCanvas(animateSeal: Bool) -> some View {
        let seal = sealTopAndBottom
        return CertificateCanvasView(
            serialNumber: certificate.certificateNumber,
            explorerName: effectiveExplorerName,
            awardTitle: certificate.localizedTitle(for: lang),
            subjectName: certificate.localizedSubjectName(for: lang),
            commentary: certificate.localizedCommentary(for: lang),
            issuedDateText: formattedDate(certificate.issuedAt),
            coordinateText: certificate.coordinate.formattedDecimal,
            sealTopText: seal.0,
            sealBottomText: seal.1,
            sealGrade: seal.2,
            animateSeal: animateSeal
        )
    }

    @MainActor
    private func shareToInstagram() {
        guard let pngData = SocialShareService.renderPNGData(
            content: exportableCertificateContent(for: selectedFormat),
            format: selectedFormat,
            palette: palette,
            language: lang
        ) else { return }

        let hex = SocialShareService.backdropHexColors(for: palette)
        let result = SocialShareService.shareToInstagramStories(
            pngData: pngData,
            format: selectedFormat,
            topHex: hex.top,
            bottomHex: hex.bottom
        )
        switch result {
        case .opened:
            exportStatusMessage = L10n.tr("正在開啟 Instagram 限時動態…", lang: lang)
        case .notInstalled, .failed:
            exportStatusMessage = L10n.tr("未偵測到 Instagram，已切換為系統分享", lang: lang)
            presentActivitySheet(with: pngData)
        }
    }

    @MainActor
    private func shareViaSystemSheet() {
        guard let pngData = SocialShareService.renderPNGData(
            content: exportableCertificateContent(for: selectedFormat),
            format: selectedFormat,
            palette: palette,
            language: lang
        ) else { return }
        presentActivitySheet(with: pngData)
    }

    @MainActor
    private func presentActivitySheet(with pngData: Data) {
        if let fileURL = SocialShareService.writeTemporaryPNG(pngData, prefix: "MistOfEras_Certificate", format: selectedFormat) {
            shareItems = [fileURL, certificateShareCaption]
        } else {
            #if canImport(UIKit)
            if let image = UIImage(data: pngData) {
                shareItems = [image, certificateShareCaption]
            }
            #endif
        }
        isShowingShareSheet = !shareItems.isEmpty
    }
}
