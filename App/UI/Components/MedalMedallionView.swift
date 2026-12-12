import SwiftUI
import MistCore

/// 克制博物館風格典藏獎章（扁平金屬質感、單一強調色、3D 翻轉查看條件、零漸層與零外發光）
public struct MedalMedallionView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public enum MetallicStyle: String, Sendable {
        case bronze
        case silver
        case gold
        case legendary

        public var label: String {
            switch self {
            case .bronze: return "青銅"
            case .silver: return "白銀"
            case .gold: return "黃金"
            case .legendary: return "傳奇"
            }
        }

        public func label(for lang: AppLanguage) -> String {
            L10n.tr(label, lang: lang)
        }

        public func metalTone(isDark: Bool) -> Color {
            switch self {
            case .bronze: return isDark ? Color(red: 0.82, green: 0.58, blue: 0.40) : Color(red: 0.58, green: 0.35, blue: 0.18)
            case .silver: return isDark ? Color(red: 0.80, green: 0.84, blue: 0.90) : Color(red: 0.38, green: 0.44, blue: 0.52)
            case .gold: return isDark ? MistTheme.antiqueGold : Color(red: 0.64, green: 0.44, blue: 0.12)
            case .legendary: return isDark ? MistTheme.radiantGold : Color(red: 0.56, green: 0.36, blue: 0.10)
            }
        }
    }

    let title: String
    let subtitle: String
    let iconName: String
    let style: MetallicStyle
    let isUnlocked: Bool
    let progress: Double
    let progressText: String
    let unlockedDateText: String?

    @State private var isFlipped: Bool = false

    public init(
        title: String,
        subtitle: String,
        iconName: String,
        style: MetallicStyle,
        isUnlocked: Bool,
        progress: Double,
        progressText: String,
        unlockedDateText: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.style = style
        self.isUnlocked = isUnlocked
        self.progress = min(max(progress, 0), 1)
        self.progressText = progressText
        self.unlockedDateText = unlockedDateText
    }

    public var body: some View {
        Button {
            MistTheme.Haptics.lightTap()
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.18)) {
                    isFlipped.toggle()
                }
            } else {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
                    isFlipped.toggle()
                }
            }
        } label: {
            ZStack {
                frontFace
                    .opacity(isFlipped ? 0 : 1)
                    .rotation3DEffect(.degrees(reduceMotion ? 0 : (isFlipped ? 180 : 0)), axis: (x: 0, y: 1, z: 0))

                backFace
                    .opacity(isFlipped ? 1 : 0)
                    .rotation3DEffect(.degrees(reduceMotion ? 0 : (isFlipped ? 0 : -180)), axis: (x: 0, y: 1, z: 0))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)，\(isUnlocked ? L10n.tr("已獲得", lang: lang) : progressText)")
        .accessibilityHint(L10n.tr("點擊翻轉查看獎章詳細條件", lang: lang))
    }

    private var frontFace: some View {
        let metal = style.metalTone(isDark: palette.isDark)
        return VStack(spacing: Space.m) {
            ZStack {
                Circle()
                    .fill(isUnlocked ? metal.opacity(palette.isDark ? 0.18 : 0.14) : palette.elevatedSurface)
                    .frame(width: 60, height: 60)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isUnlocked ? metal : palette.subtleBorder.opacity(0.4),
                                lineWidth: isUnlocked ? 1.5 : 0.8
                            )
                    )

                Image(systemName: iconName)
                    .font(MistType.title)
                    .foregroundStyle(isUnlocked ? metal : palette.mutedText)

                if !isUnlocked {
                    Image(systemName: "lock.fill")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                        .padding(Space.xs)
                        .background(Circle().fill(palette.surface))
                        .overlay(Circle().strokeBorder(palette.subtleBorder.opacity(0.5), lineWidth: 0.5))
                        .offset(x: 22, y: 22)
                }
            }

            VStack(spacing: Space.xs) {
                Text(style.label(for: lang))
                    .font(MistType.caption)
                    .foregroundStyle(isUnlocked ? palette.accent : palette.mutedText)

                Text(title)
                    .font(MistType.headline)
                    .foregroundStyle(isUnlocked ? palette.primaryText : palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            VStack(spacing: Space.xs) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.mistVeil.opacity(0.32))
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(4, proxy.size.width * progress))
                    }
                }
                .frame(height: 4)

                HStack(spacing: Space.xs) {
                    if isUnlocked {
                        Circle()
                            .fill(palette.secondaryAccent)
                            .frame(width: 6, height: 6)
                    }
                    Text(progressText)
                        .font(MistType.caption)
                        .foregroundStyle(isUnlocked ? palette.primaryText : palette.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer()
                }
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, minHeight: 176)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(
                    isUnlocked ? palette.accent.opacity(0.45) : palette.subtleBorder.opacity(0.35),
                    lineWidth: 0.5
                )
        )
    }

    private var backFace: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text(L10n.fmt("%@獎章", lang: lang, style.label(for: lang)))
                    .font(MistType.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)
                Spacer()
                Image(systemName: "arrow.uturn.backward")
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }

            Text(title)
                .font(MistType.headline)
                .foregroundStyle(palette.primaryText)

            Text(subtitle)
                .font(MistType.caption)
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: Space.xs)

            Divider()

            HStack(spacing: Space.xs) {
                if isUnlocked, let unlockedDateText {
                    Circle()
                        .fill(palette.secondaryAccent)
                        .frame(width: 6, height: 6)
                    Text(L10n.fmt("獲頒於 %@", lang: lang, unlockedDateText))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                } else {
                    Text(progressText)
                        .font(MistType.caption)
                        .foregroundStyle(palette.accent)
                }
                Spacer()
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, minHeight: 176)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.55), lineWidth: 0.8)
        )
    }
}
