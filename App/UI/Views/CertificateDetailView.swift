import SwiftUI
import MistCore
#if canImport(UIKit)
import UIKit
#endif

/// 精裝古風歷史遺跡探索獎狀檢視頁（完整適配深淺色與 6 套成套主題，支援 ImageRenderer 高清分享匯出）
public struct CertificateDetailView: View {
    @Environment(\.mistPalette) private var palette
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

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateFormat = "yyyy年MM月dd日"
        return f
    }()

    private var sealTopAndBottom: (String, String, CinnabarSealView.ShapeKind) {
        switch certificate.sealStyle {
        case .cinnabarClassic:
            return ("時代迷霧", "古蹟認證", .square)
        case .imperialGold:
            return ("榮譽典藏", "禦賜金印", .square)
        case .bronzeCompass:
            return ("製圖探勘", "羅盤之章", .circular)
        case .verdantHeritage:
            return ("史蹟人文", "踏查印信", .circular)
        }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        HStack(spacing: 8) {
                            Image(systemName: "seal.fill")
                                .foregroundStyle(palette.sealColor)
                            Text(certificate.sealStyle.displayName)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(palette.accent)
                        }
                        .padding(.top, 8)

                        certificateCanvas(animateSeal: true)
                            .padding(.horizontal, 16)

                        if let exportStatusMessage {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(palette.secondaryAccent)
                                Text(exportStatusMessage)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.primaryText)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(palette.secondaryAccent.opacity(0.18)))
                            .transition(.opacity.combined(with: .scale))
                        }

                        VStack(spacing: 10) {
                            Button {
                                MistTheme.Haptics.mediumImpact()
                                renderAndShareCertificate()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "square.and.arrow.up.fill")
                                    Text("匯出並分享高清獎狀圖片")
                                        .font(.system(size: 15, weight: .bold))
                                }
                                .foregroundStyle(palette.accentForeground)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(palette.accentButtonGradient)
                                )
                            }
                            .accessibilityIdentifier("certificate_share_button")

                            if onUpdateExplorerName != nil {
                                Button {
                                    draftName = effectiveExplorerName
                                    isEditingName = true
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "pencil.line")
                                        Text("修改探索者署名（目前：\(effectiveExplorerName)）")
                                            .font(.system(size: 13.5, weight: .semibold))
                                    }
                                    .foregroundStyle(palette.primaryText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(palette.elevatedSurface)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .strokeBorder(palette.border.opacity(0.36), lineWidth: 1)
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 28)
                    }
                }
            }
            .navigationTitle("典藏認證獎狀")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .foregroundStyle(palette.accent)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("certificate_done_button")
                }
            }
            .alert("修改探索者署名", isPresented: $isEditingName) {
                TextField("請輸入您的探索者名稱", text: $draftName)
                Button("取消", role: .cancel) {}
                Button("儲存署名") {
                    let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        onUpdateExplorerName?(trimmed)
                    }
                }
            } message: {
                Text("新署名將套用於此獎狀與未來頒發的所有歷史認證證書。")
            }
            .sheet(isPresented: $isShowingShareSheet) {
                if let exportedImage {
                    ShareActivitySheet(items: [exportedImage, "我在《時代迷霧》解鎖了「\(certificate.subjectName)」，獲得編號 \(certificate.certificateNumber) 認證獎狀！"])
                }
            }
        }
    }

    private func certificateCanvas(animateSeal: Bool) -> some View {
        let seal = sealTopAndBottom
        return CertificateCanvasView(
            serialNumber: certificate.certificateNumber,
            explorerName: effectiveExplorerName,
            awardTitle: certificate.title,
            subjectName: certificate.subjectName,
            commentary: certificate.historicalCommentary,
            issuedDateText: Self.dateFormatter.string(from: certificate.issuedAt),
            coordinateText: certificate.coordinate.formattedDecimal,
            sealTopText: seal.0,
            sealBottomText: seal.1,
            sealShape: seal.2,
            animateSeal: animateSeal
        )
    }

    @MainActor
    private func renderAndShareCertificate() {
        #if canImport(UIKit)
        let exportView = certificateCanvas(animateSeal: false)
            .environment(\.mistPalette, palette)
            .frame(width: 420)
            .padding(20)
            .background(palette.backgroundMid)

        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            exportedImage = image
            isShowingShareSheet = true
            withAnimation {
                exportStatusMessage = "已產生 3x 高清典藏獎狀圖檔"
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
