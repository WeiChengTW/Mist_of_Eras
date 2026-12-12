import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 9:16 克制博物館風格足跡海報分享頁（隨目前主題深／淺色即時切換，含世界填色縮圖、關鍵數據、臺灣 22 縣市與朱砂方印，支援 3x ImageRenderer 高清匯出）
public struct FootprintPosterSheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    let progress: ExplorerProgress
    let totalLandmarksCount: Int

    @State private var renderedImage: UIImage?
    @State private var exportStatusMessage: String?
    @State private var isShowingShareSheet: Bool = false

    public init(progress: ExplorerProgress, totalLandmarksCount: Int) {
        self.progress = progress
        self.totalLandmarksCount = totalLandmarksCount
    }

    private var visitedISOCodes: Set<String> {
        Set(progress.visitedCountries.map { $0.countryCode.uppercased() })
    }

    private var formattedArea: String {
        let area = progress.exploredAreaSquareMeters
        if area >= 1_000_000 {
            return String(format: "%.2f km²", area / 1_000_000.0)
        } else if area >= 10_000 {
            return String(format: "%.1fK m²", area / 1_000.0)
        }
        return String(format: "%.0f m²", area)
    }

    private var formattedDistance: String {
        CoordinateConverter.formatDistance(progress.totalDistanceMeters)
    }

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        f.dateFormat = "yyyy.MM.dd"
        return f.string(from: date)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundMid.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: Space.l) {
                        posterCanvas
                            .aspectRatio(9.0 / 16.0, contentMode: .fit)
                            .frame(maxWidth: 330)
                            .shadow(color: palette.cardShadow, radius: 10, y: 4)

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
                        }

                        VStack(spacing: Space.s) {
                            if let renderedImage {
                                ShareLink(
                                    item: Image(uiImage: renderedImage),
                                    preview: SharePreview(L10n.tr("時代迷霧 · 9:16 足跡海報", lang: lang), image: Image(uiImage: renderedImage))
                                ) {
                                    HStack(spacing: Space.s) {
                                        Image(systemName: "square.and.arrow.up.fill")
                                        Text(L10n.tr("透過系統分享 3x 高清足跡海報", lang: lang))
                                            .font(MistType.headline)
                                    }
                                    .foregroundStyle(palette.accentForeground)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.accent))
                                }
                                .accessibilityIdentifier("poster_sharelink_button")
                            } else {
                                Button {
                                    MistTheme.Haptics.mediumImpact()
                                    renderPoster(presentSheet: true)
                                } label: {
                                    HStack(spacing: Space.s) {
                                        Image(systemName: "square.and.arrow.up.fill")
                                        Text(L10n.tr("匯出並分享 3x 高清足跡海報", lang: lang))
                                            .font(MistType.headline)
                                    }
                                    .foregroundStyle(palette.accentForeground)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(palette.accent))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("poster_export_button")
                            }
                        }
                        .padding(.horizontal, Space.l)
                        .padding(.bottom, Space.xl)
                    }
                    .padding(.top, Space.m)
                }
            }
            .navigationTitle(L10n.tr("典藏足跡海報", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("完成", lang: lang)) { dismiss() }
                        .foregroundStyle(palette.accent)
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("poster_done_button")
                }
            }
            .onAppear {
                renderPoster(presentSheet: false)
            }
            .onChange(of: lang) { _, _ in
                renderPoster(presentSheet: false)
            }
            .sheet(isPresented: $isShowingShareSheet) {
                if let renderedImage {
                    PosterActivitySheet(items: [renderedImage, L10n.tr("我的《時代迷霧》歷史探索足跡海報", lang: lang)])
                }
            }
        }
    }

    private var posterCanvas: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(L10n.tr("MIST OF ERAS · 時代迷霧", lang: lang))
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
                Spacer()
                Text(formattedDate(Date()))
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
            }

            VStack(alignment: .leading, spacing: Space.xs) {
                Text(L10n.tr("歷史探索足跡圖誌", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Text(L10n.fmt("探索者：%@", lang: lang, progress.explorerName))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
            }

            WorldFootprintCanvas(
                shapes: CountryResolver.shared.allShapes,
                visitedISOCodes: visitedISOCodes,
                visitedFill: palette.accent,
                unvisitedFill: palette.elevatedSurface,
                borderColor: palette.subtleBorder
            )
            .aspectRatio(1.9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )

            Divider().overlay(palette.subtleBorder)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.m) {
                posterMetric(label: L10n.tr("撥開面積", lang: lang), value: formattedArea)
                posterMetric(label: L10n.tr("累計距離", lang: lang), value: formattedDistance)
                posterMetric(label: L10n.tr("解鎖古蹟", lang: lang), value: "\(progress.unlockedLandmarks.count) / \(totalLandmarksCount)")
                posterMetric(label: L10n.tr("造訪國家／城市", lang: lang), value: L10n.fmt("%d 國 · %d 城", lang: lang, progress.visitedCountryCount, progress.visitedCityCount))
            }

            HStack(spacing: Space.s) {
                Text(L10n.tr("臺灣 22 縣市制霸", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                Spacer()
                Text("\(progress.taiwanVisitedCityCount) / 22")
                    .font(MistType.metricCompact)
                    .foregroundStyle(palette.accent)
            }

            GeometryReader { proxy in
                let ratio = Double(progress.taiwanVisitedCityCount) / 22.0
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.mistVeil)
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: max(progress.taiwanVisitedCityCount > 0 ? 6 : 0, proxy.size.width * ratio))
                }
            }
            .frame(height: 5)

            Spacer(minLength: Space.xs)

            Divider().overlay(palette.subtleBorder)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(palette.preset.displayName(for: lang))
                        .font(MistType.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text(L10n.tr("走出門，撥開地圖上的迷霧", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: L10n.tr("時代迷霧", lang: lang),
                    titleBottom: L10n.tr("足跡圖誌", lang: lang),
                    shape: .square,
                    size: 50,
                    animateDrop: false
                )
            }
        }
        .padding(Space.xl)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.accent.opacity(0.45), lineWidth: 1))
    }

    private func posterMetric(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(MistType.caption)
                .foregroundStyle(palette.mutedText)
            Text(value)
                .font(MistType.metricCompact)
                .foregroundStyle(palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @MainActor
    private func renderPoster(presentSheet: Bool) {
        #if canImport(UIKit)
        let exportView = posterCanvas
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .frame(width: 360, height: 640)
            .padding(20)
            .background(palette.backgroundMid)

        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage {
            renderedImage = uiImage
            exportStatusMessage = L10n.tr("已備妥 3x 高清 9:16 典藏海報（1080×1920+）", lang: lang)
            if presentSheet {
                isShowingShareSheet = true
            }
        }
        #endif
    }
}

#if canImport(UIKit)
private struct PosterActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
