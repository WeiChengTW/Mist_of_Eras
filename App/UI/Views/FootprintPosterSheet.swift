import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 克制博物館風格多格式足跡海報分享頁（支援 9:16 限動 / 4:5 貼文 / 1:1 方卡 / 透明貼紙 與一鍵 IG 限動直連）
public struct FootprintPosterSheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    let progress: ExplorerProgress
    let totalLandmarksCount: Int

    @State private var selectedFormat: SocialShareFormat = .story9x16
    @State private var shareItems: [Any] = []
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

    private var shareCaption: String {
        let kmText = String(format: "%.1f", progress.totalDistanceMeters / 1_000.0)
        return L10n.fmt(
            "我在「時代迷霧」已探索 %@ 公里、點亮 %lld 座歷史遺跡與 %lld 個國家！",
            lang: lang,
            kmText,
            Int64(progress.unlockedLandmarks.count),
            Int64(progress.visitedCountryCount)
        )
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
                        SocialShareFormatPicker(selectedFormat: $selectedFormat)
                            .padding(.horizontal, Space.l)

                        previewStage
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
                            .transition(.opacity)
                        }

                        SocialShareActionButtons(
                            onShareInstagram: { shareToInstagram() },
                            onShareOther: { shareViaSystemSheet() }
                        )
                        .padding(.horizontal, Space.l)
                        .padding(.bottom, Space.xl)
                    }
                    .padding(.top, Space.m)
                }
            }
            .navigationTitle(L10n.tr("儲存與分享海報", lang: lang))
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

    // MARK: - Live Format Preview Stage

    private var previewStage: some View {
        ZStack {
            if selectedFormat.isTransparent {
                TransparencyCheckerboardBackground()
            } else {
                palette.backgroundMid
            }

            canvasView(for: selectedFormat)
                .padding(selectedFormat.isTransparent ? Space.m : Space.s)
        }
        .aspectRatio(selectedFormat.aspectRatio, contentMode: .fit)
        .frame(maxWidth: selectedFormat == .story9x16 ? 290 : 340)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
        )
        .shadow(color: palette.cardShadow, radius: 10, y: 4)
    }

    @ViewBuilder
    private func canvasView(for format: SocialShareFormat) -> some View {
        switch format {
        case .transparentSticker:
            transparentStickerCanvas
        case .square1x1:
            compactSquareCanvas
        case .post4x5, .story9x16:
            fullPosterCanvas(isCompact: format == .post4x5)
        }
    }

    /// Strava-style transparent sticker: crisp map silhouette + core stats + vermilion seal, zero solid backdrop!
    private var transparentStickerCanvas: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("MIST OF ERAS · 時代迷霧", lang: lang))
                        .font(MistType.mono)
                        .foregroundStyle(palette.accent)
                    Text(progress.explorerName)
                        .font(MistType.headline)
                        .foregroundStyle(palette.primaryText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: L10n.tr("時代迷霧", lang: lang),
                    titleBottom: L10n.tr("足跡圖誌", lang: lang),
                    grade: .passportStamp,
                    size: 46,
                    animateDrop: false
                )
            }

            WorldFootprintCanvas(
                shapes: CountryResolver.shared.allShapes,
                visitedISOCodes: visitedISOCodes,
                visitedFill: palette.accent,
                unvisitedFill: palette.primaryText.opacity(0.14),
                borderColor: palette.primaryText.opacity(0.30)
            )
            .aspectRatio(2.0, contentMode: .fit)

            HStack(spacing: Space.m) {
                posterMetric(label: L10n.tr("累計距離", lang: lang), value: formattedDistance)
                posterMetric(label: L10n.tr("解鎖古蹟", lang: lang), value: "\(progress.unlockedLandmarks.count)")
                posterMetric(label: L10n.tr("造訪國家／城市", lang: lang), value: L10n.fmt("%d 國", lang: lang, progress.visitedCountryCount))
            }
        }
        .padding(Space.m)
        .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.16), radius: 3, y: 1)
    }

    private var compactSquareCanvas: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text(L10n.tr("MIST OF ERAS · 時代迷霧", lang: lang))
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
                Spacer()
                Text(formattedDate(Date()))
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
            }

            WorldFootprintCanvas(
                shapes: CountryResolver.shared.allShapes,
                visitedISOCodes: visitedISOCodes,
                visitedFill: palette.accent,
                unvisitedFill: palette.elevatedSurface,
                borderColor: palette.subtleBorder
            )
            .aspectRatio(2.05, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.s) {
                posterMetric(label: L10n.tr("累計距離", lang: lang), value: formattedDistance)
                posterMetric(label: L10n.tr("解鎖古蹟", lang: lang), value: "\(progress.unlockedLandmarks.count) / \(totalLandmarksCount)")
                posterMetric(label: L10n.tr("撥開面積", lang: lang), value: formattedArea)
                posterMetric(label: L10n.tr("造訪國家／城市", lang: lang), value: L10n.fmt("%d 國 · %d 城", lang: lang, progress.visitedCountryCount, progress.visitedCityCount))
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom) {
                Text(L10n.fmt("探索者：%@", lang: lang, progress.explorerName))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                Spacer()
                CinnabarSealView(
                    titleTop: L10n.tr("時代迷霧", lang: lang),
                    titleBottom: L10n.tr("足跡圖誌", lang: lang),
                    grade: .passportStamp,
                    size: 40,
                    animateDrop: false
                )
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.accent.opacity(0.45), lineWidth: 1))
    }

    private func fullPosterCanvas(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompact ? Space.s : Space.m) {
            HStack {
                Text(L10n.tr("MIST OF ERAS · 時代迷霧", lang: lang))
                    .font(MistType.mono)
                    .foregroundStyle(palette.accent)
                Spacer()
                Text(formattedDate(Date()))
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
            }

            VStack(alignment: .leading, spacing: 2) {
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
            .aspectRatio(isCompact ? 2.0 : 1.9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )

            Divider().overlay(palette.subtleBorder)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: isCompact ? Space.s : Space.m) {
                posterMetric(label: L10n.tr("撥開面積", lang: lang), value: formattedArea)
                posterMetric(label: L10n.tr("累計距離", lang: lang), value: formattedDistance)
                posterMetric(label: L10n.tr("解鎖古蹟", lang: lang), value: "\(progress.unlockedLandmarks.count) / \(totalLandmarksCount)")
                posterMetric(label: L10n.tr("造訪國家／城市", lang: lang), value: L10n.fmt("%d 國 · %d 城", lang: lang, progress.visitedCountryCount, progress.visitedCityCount))
            }

            if !isCompact {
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
            }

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
                    grade: .passportStamp,
                    size: isCompact ? 42 : 48,
                    animateDrop: false
                )
            }
        }
        .padding(isCompact ? Space.l : Space.xl)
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

    // MARK: - Multi-Format Render & Share Actions

    @MainActor
    private func renderCurrentPNG() -> Data? {
        SocialShareService.renderPNGData(
            content: canvasView(for: selectedFormat),
            format: selectedFormat,
            palette: palette,
            language: lang
        )
    }

    @MainActor
    private func shareToInstagram() {
        guard let pngData = renderCurrentPNG() else { return }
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
        guard let pngData = renderCurrentPNG() else { return }
        presentActivitySheet(with: pngData)
    }

    @MainActor
    private func presentActivitySheet(with pngData: Data) {
        if let fileURL = SocialShareService.writeTemporaryPNG(pngData, prefix: "MistOfEras_Footprint", format: selectedFormat) {
            shareItems = [fileURL, shareCaption]
        } else {
            #if canImport(UIKit)
            if let image = UIImage(data: pngData) {
                shareItems = [image, shareCaption]
            }
            #endif
        }
        isShowingShareSheet = !shareItems.isEmpty
    }
}
