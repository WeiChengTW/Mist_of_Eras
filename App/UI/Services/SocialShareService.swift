import MistCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Supported social media export aspect ratios & transparent Strava-style sticker format.
public enum SocialShareFormat: String, CaseIterable, Identifiable, Sendable {
    case story9x16
    case post4x5
    case square1x1
    case transparentSticker

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .story9x16: return "9:16 限動"
        case .post4x5: return "4:5 貼文"
        case .square1x1: return "1:1 方卡"
        case .transparentSticker: return "透明貼紙"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(l10nKey, lang: lang)
    }

    /// Logical SwiftUI canvas size rendered at 3x scale to yield exact 1080px-wide PNGs.
    public var canvasPointSize: CGSize {
        switch self {
        case .story9x16: return CGSize(width: 360, height: 640)
        case .post4x5: return CGSize(width: 360, height: 450)
        case .square1x1: return CGSize(width: 360, height: 360)
        case .transparentSticker: return CGSize(width: 360, height: 360)
        }
    }

    /// Output pixel dimensions at 3x scale (`1080×1920`, `1080×1350`, `1080×1080`).
    public var pixelSize: CGSize {
        CGSize(width: canvasPointSize.width * 3, height: canvasPointSize.height * 3)
    }

    public var aspectRatio: CGFloat {
        canvasPointSize.width / canvasPointSize.height
    }

    public var isTransparent: Bool {
        self == .transparentSticker
    }

    public var fileSuffix: String {
        switch self {
        case .story9x16: return "9x16"
        case .post4x5: return "4x5"
        case .square1x1: return "1x1"
        case .transparentSticker: return "sticker"
        }
    }
}

/// Outcome of attempting to hand off a rendered PNG directly to Instagram Stories.
public enum InstagramShareResult: Equatable, Sendable {
    case opened
    case notInstalled
    case failed
}

/// Centralized PNG rendering (including alpha-channel transparent stickers) and Instagram Stories direct handoff.
@MainActor
public enum SocialShareService {

    /// Renders a SwiftUI view into high-resolution PNG data at exact 3x pixel dimensions.
    public static func renderPNGData<Content: View>(
        content: Content,
        format: SocialShareFormat,
        palette: ThemePalette,
        language: AppLanguage
    ) -> Data? {
        #if canImport(UIKit)
        let targetSize = format.canvasPointSize
        let exportView = ZStack {
            if !format.isTransparent {
                palette.backgroundMid
            }
            content
                .padding(.horizontal, format.isTransparent ? Space.m : Space.l)
                .padding(.top, format == .story9x16 ? 56 : (format.isTransparent ? Space.m : Space.l))
                .padding(.bottom, format == .story9x16 ? 64 : (format.isTransparent ? Space.m : Space.l))
        }
        .frame(width: targetSize.width, height: targetSize.height)
        .environment(\.mistPalette, palette)
        .environment(\.mistLanguage, language)
        .environment(\.locale, language.locale)

        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 3.0
        renderer.isOpaque = !format.isTransparent
        guard let image = renderer.uiImage else { return nil }
        return image.pngData()
        #else
        return nil
        #endif
    }

    /// Writes PNG bytes into a temporary `.png` file URL so `UIActivityViewController` preserves alpha transparency.
    public static func writeTemporaryPNG(
        _ pngData: Data,
        prefix: String,
        format: SocialShareFormat
    ) -> URL? {
        let fileName = "\(prefix)_\(format.fileSuffix)_\(Int(Date().timeIntervalSince1970)).png"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try pngData.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Copies PNG to `UIPasteboard` with 5-minute expiration and opens `instagram-stories://share`.
    public static func shareToInstagramStories(
        pngData: Data,
        format: SocialShareFormat,
        topHex: String,
        bottomHex: String
    ) -> InstagramShareResult {
        #if canImport(UIKit)
        guard let probeURL = URL(string: "instagram-stories://share"),
              UIApplication.shared.canOpenURL(probeURL) else {
            return .notInstalled
        }

        let appID = (Bundle.main.object(forInfoDictionaryKey: "MistMetaAppID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let targetURLString: String
        if !appID.isEmpty,
           let encodedID = appID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            targetURLString = "instagram-stories://share?source_application=\(encodedID)"
        } else {
            targetURLString = "instagram-stories://share"
        }

        guard let openURL = URL(string: targetURLString) else {
            return .failed
        }

        var item: [String: Any]
        if format.isTransparent {
            item = [
                "com.instagram.sharedSticker.stickerImage": pngData
            ]
        } else {
            item = [
                "com.instagram.sharedSticker.backgroundImage": pngData,
                "com.instagram.sharedSticker.backgroundTopColor": topHex,
                "com.instagram.sharedSticker.backgroundBottomColor": bottomHex
            ]
        }

        let options: [UIPasteboard.OptionsKey: Any] = [
            .expirationDate: Date().addingTimeInterval(300)
        ]
        UIPasteboard.general.setItems([item], options: options)
        UIApplication.shared.open(openURL)
        return .opened
        #else
        return .notInstalled
        #endif
    }

    /// Extracts hex top/bottom backdrop colors from the active `ThemePalette`.
    public static func backdropHexColors(for palette: ThemePalette) -> (top: String, bottom: String) {
        #if canImport(UIKit)
        let top = hexString(from: UIColor(palette.backgroundMid))
        let bottom = hexString(from: UIColor(palette.surface))
        return (top, bottom)
        #else
        return ("#12161E", "#1A202C")
        #endif
    }

    #if canImport(UIKit)
    private static func hexString(from color: UIColor) -> String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(
            format: "#%02X%02X%02X",
            Int((max(0, min(1, r)) * 255).rounded()),
            Int((max(0, min(1, g)) * 255).rounded()),
            Int((max(0, min(1, b)) * 255).rounded())
        )
    }
    #endif
}

// MARK: - Shared Restrained Museum Social Share UI Components

/// Subtle archival checkerboard backdrop shown behind `.transparentSticker` previews.
public struct TransparencyCheckerboardBackground: View {
    @Environment(\.mistPalette) private var palette

    public init() {}

    public var body: some View {
        Canvas { context, size in
            let tile: CGFloat = 12
            let light = palette.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
            let dark = palette.isDark ? Color.white.opacity(0.03) : Color.black.opacity(0.02)
            let cols = Int(ceil(size.width / tile))
            let rows = Int(ceil(size.height / tile))
            for row in 0..<rows {
                for col in 0..<cols {
                    let rect = CGRect(x: CGFloat(col) * tile, y: CGFloat(row) * tile, width: tile, height: tile)
                    let isEven = (row + col).isMultiple(of: 2)
                    context.fill(Path(rect), with: .color(isEven ? light : dark))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// 4-format restrained capsule selector (`9:16 限動` / `4:5 貼文` / `1:1 方卡` / `透明貼紙`).
public struct SocialShareFormatPicker: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    @Binding public var selectedFormat: SocialShareFormat

    public init(selectedFormat: Binding<SocialShareFormat>) {
        self._selectedFormat = selectedFormat
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(L10n.tr("社群分享格式", lang: lang))
                .font(MistType.caption.weight(.semibold))
                .foregroundStyle(palette.secondaryText)

            HStack(spacing: Space.xs) {
                ForEach(SocialShareFormat.allCases) { format in
                    let isSelected = selectedFormat == format
                    Button {
                        MistTheme.Haptics.lightTap()
                        withAnimation(.snappy(duration: 0.22)) {
                            selectedFormat = format
                        }
                    } label: {
                        Text(format.displayName(for: lang))
                            .font(MistType.caption.weight(isSelected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Space.s)
                            .padding(.horizontal, Space.xs)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .fill(isSelected ? palette.accent : palette.elevatedSurface)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(format.displayName(for: lang))
                    .accessibilityIdentifier("social_format_\(format.rawValue)")
                }
            }

            if selectedFormat.isTransparent {
                HStack(spacing: Space.xs) {
                    Image(systemName: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(palette.accent)
                    Text(L10n.tr("透明底貼紙可直接疊在現場實景照上使用", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Dual-button social share action row: Instagram Stories direct share + native multi-platform share sheet.
public struct SocialShareActionButtons: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    public let onShareInstagram: () -> Void
    public let onShareOther: () -> Void

    public init(
        onShareInstagram: @escaping () -> Void,
        onShareOther: @escaping () -> Void
    ) {
        self.onShareInstagram = onShareInstagram
        self.onShareOther = onShareOther
    }

    public var body: some View {
        HStack(spacing: Space.s) {
            Button {
                MistTheme.Haptics.mediumImpact()
                onShareInstagram()
            } label: {
                HStack(spacing: Space.xs) {
                    Image(systemName: "camera.aperture")
                        .font(MistType.body)
                    Text(L10n.tr("分享至 IG 限動", lang: lang))
                        .font(MistType.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .foregroundStyle(palette.accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .fill(palette.accent)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("social_share_ig_button")

            Button {
                MistTheme.Haptics.lightTap()
                onShareOther()
            } label: {
                HStack(spacing: Space.xs) {
                    Image(systemName: "square.and.arrow.up")
                        .font(MistType.body)
                    Text(L10n.tr("分享至其他社群", lang: lang))
                        .font(MistType.body.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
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
            .accessibilityIdentifier("social_share_other_button")
        }
    }
}

#if canImport(UIKit)
/// Native `UIActivityViewController` sheet supporting PNG URLs (preserving sticker transparency) and caption text.
public struct SocialActivityShareSheet: UIViewControllerRepresentable {
    public let items: [Any]

    public init(items: [Any]) {
        self.items = items
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
