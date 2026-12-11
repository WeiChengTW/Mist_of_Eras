import SwiftUI

/// 立體金屬光澤獎章（支援點擊 3D 翻轉查看達成條件、金屬掃光微動效與深淺色主題自適應）
public struct MedalMedallionView: View {
    @Environment(\.mistPalette) private var palette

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

        public var ringGradient: LinearGradient {
            switch self {
            case .bronze:
                return LinearGradient(
                    colors: [
                        Color(red: 0.80, green: 0.54, blue: 0.36),
                        Color(red: 0.56, green: 0.34, blue: 0.20),
                        Color(red: 0.87, green: 0.64, blue: 0.45)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .silver:
                return LinearGradient(
                    colors: [
                        Color(red: 0.85, green: 0.89, blue: 0.94),
                        Color(red: 0.52, green: 0.58, blue: 0.66),
                        Color(red: 0.78, green: 0.83, blue: 0.90)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .gold:
                return LinearGradient(
                    colors: [
                        MistTheme.radiantGold,
                        MistTheme.antiqueGold,
                        Color(red: 0.68, green: 0.49, blue: 0.21),
                        MistTheme.radiantGold
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .legendary:
                return LinearGradient(
                    colors: [
                        Color(red: 0.99, green: 0.86, blue: 0.52),
                        Color(red: 0.86, green: 0.39, blue: 0.33),
                        Color(red: 0.64, green: 0.48, blue: 0.96),
                        MistTheme.radiantGold
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }

        public func labelColor(isDark: Bool) -> Color {
            switch self {
            case .bronze: return isDark ? Color(red: 0.86, green: 0.62, blue: 0.43) : Color(red: 0.58, green: 0.34, blue: 0.16)
            case .silver: return isDark ? Color(red: 0.82, green: 0.87, blue: 0.95) : Color(red: 0.34, green: 0.41, blue: 0.50)
            case .gold: return isDark ? MistTheme.radiantGold : Color(red: 0.64, green: 0.44, blue: 0.10)
            case .legendary: return isDark ? Color(red: 0.96, green: 0.60, blue: 0.45) : Color(red: 0.70, green: 0.22, blue: 0.18)
            }
        }

        public var glowColor: Color {
            switch self {
            case .bronze: return Color(red: 0.80, green: 0.54, blue: 0.36)
            case .silver: return Color(red: 0.72, green: 0.78, blue: 0.88)
            case .gold: return MistTheme.radiantGold
            case .legendary: return Color(red: 0.95, green: 0.58, blue: 0.42)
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
    @State private var sheenPhase: CGFloat = -1.2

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
            withAnimation(.spring(response: 0.52, dampingFraction: 0.74)) {
                isFlipped.toggle()
            }
        } label: {
            ZStack {
                frontFace
                    .opacity(isFlipped ? 0 : 1)
                    .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))

                backFace
                    .opacity(isFlipped ? 1 : 0)
                    .rotation3DEffect(.degrees(isFlipped ? 0 : -180), axis: (x: 0, y: 1, z: 0))
            }
        }
        .buttonStyle(.plain)
        .onAppear {
            guard isUnlocked else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: false).delay(0.6)) {
                sheenPhase = 1.4
            }
        }
    }

    private var frontFace: some View {
        let tierTint = style.labelColor(isDark: palette.isDark)
        return VStack(spacing: 10) {
            ZStack {
                if isUnlocked {
                    Circle()
                        .fill(style.glowColor.opacity(palette.isDark ? 0.22 : 0.28))
                        .frame(width: 82, height: 82)
                        .blur(radius: 10)
                }

                Circle()
                    .fill(isUnlocked ? AnyShapeStyle(style.ringGradient) : AnyShapeStyle(palette.mistVeil.opacity(0.45)))
                    .frame(width: 72, height: 72)
                    .shadow(color: isUnlocked ? style.glowColor.opacity(0.32) : .clear, radius: 8, y: 4)

                Circle()
                    .fill(
                        isUnlocked
                            ? LinearGradient(
                                colors: [palette.elevatedSurface, palette.surface],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: [palette.surface, palette.backgroundMid],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
                    .frame(width: 58, height: 58)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isUnlocked ? tierTint.opacity(0.70) : palette.mutedText.opacity(0.28),
                                style: StrokeStyle(lineWidth: 1, dash: [2.5, 2.5])
                            )
                            .padding(3)
                    )

                Image(systemName: iconName)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(
                        isUnlocked
                            ? AnyShapeStyle(style.ringGradient)
                            : AnyShapeStyle(palette.mutedText.opacity(0.55))
                    )

                if isUnlocked {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, Color.white.opacity(0.42), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 72, height: 72)
                        .offset(x: sheenPhase * 68, y: sheenPhase * 28)
                        .mask(Circle().frame(width: 72, height: 72))
                        .allowsHitTesting(false)
                }

                if !isUnlocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .padding(5)
                        .background(Circle().fill(palette.surface))
                        .overlay(Circle().strokeBorder(palette.subtleBorder.opacity(0.6), lineWidth: 1))
                        .offset(x: 24, y: 24)
                }
            }
            .padding(.top, 4)

            VStack(spacing: 3) {
                Text(style.label)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(isUnlocked ? tierTint : palette.mutedText)

                Text(title)
                    .font(MistTheme.serifTitle(14.5, weight: .bold))
                    .foregroundStyle(isUnlocked ? palette.primaryText : palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }

            VStack(spacing: 4) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.mistVeil.opacity(0.36))
                        Capsule()
                            .fill(isUnlocked ? AnyShapeStyle(style.ringGradient) : AnyShapeStyle(palette.accentButtonGradient))
                            .frame(width: max(4, proxy.size.width * progress))
                    }
                }
                .frame(height: 5)

                HStack {
                    Text(progressText)
                        .font(MistTheme.metric(10.5, weight: .medium))
                        .foregroundStyle(isUnlocked ? palette.accent : palette.mutedText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer()
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9))
                        .foregroundStyle(palette.mutedText.opacity(0.8))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 182)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(palette.surface.opacity(isUnlocked ? 0.98 : (palette.isDark ? 0.72 : 0.90)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    isUnlocked ? tierTint.opacity(0.55) : palette.subtleBorder.opacity(0.42),
                    lineWidth: isUnlocked ? 1.2 : 1
                )
        )
        .shadow(color: palette.cardShadow.opacity(0.55), radius: 8, y: 4)
    }

    private var backFace: some View {
        let tierTint = style.labelColor(isDark: palette.isDark)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                EraPillBadge(title: "\(style.label)獎章", color: tierTint, icon: iconName)
                Spacer()
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.mutedText)
            }

            Text(title)
                .font(MistTheme.serifTitle(15, weight: .bold))
                .foregroundStyle(palette.primaryText)

            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Divider()
                .overlay(palette.border.opacity(0.26))

            HStack {
                if isUnlocked, let unlockedDateText {
                    Label("獲頒於 \(unlockedDateText)", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.secondaryAccent)
                } else {
                    Label("進度 \(progressText)", systemImage: "hourglass")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 182)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(palette.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(tierTint.opacity(0.60), lineWidth: 1.2)
        )
        .shadow(color: palette.cardShadow.opacity(0.55), radius: 8, y: 4)
    }
}
