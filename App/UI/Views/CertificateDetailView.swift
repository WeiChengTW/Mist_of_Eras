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
    @State private var exportedImage: UIImage?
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

                        certificateCanvas(animateSeal: true)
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
                            Button {
                                MistTheme.Haptics.mediumImpact()
                                renderAndShareCertificate()
                            } label: {
                                HStack(spacing: Space.s) {
                                    Image(systemName: "square.and.arrow.up.fill")
                                    Text(L10n.tr("匯出並分享高清獎狀圖片", lang: lang))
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
                            .accessibilityIdentifier("certificate_share_button")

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
            .sheet(isPresented: $isShowingShareSheet) {
                if let exportedImage {
                    let locSubject = certificate.localizedSubjectName(for: lang)
                    ShareActivitySheet(items: [exportedImage, L10n.fmt("我在《時代迷霧》解鎖了「%@」，獲得編號 %@ 認證獎狀！", lang: lang, locSubject, certificate.certificateNumber)])
                }
            }
        }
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
    private func renderAndShareCertificate() {
        #if canImport(UIKit)
        let exportView = certificateCanvas(animateSeal: false)
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .frame(width: 420)
            .padding(20)
            .background(palette.backgroundMid)

        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            exportedImage = image
            isShowingShareSheet = true
            withAnimation {
                exportStatusMessage = L10n.tr("已產生 3x 高清典藏獎狀圖檔", lang: lang)
            }
        }
        #endif
    }
}

#if canImport(UIKit)
private struct ShareActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
