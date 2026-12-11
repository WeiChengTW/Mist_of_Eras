import SwiftUI

/// 具備數字跳動過渡效果的 HUD 數據欄位（自動適配深色／淺色與多套主題配色）
public struct AnimatedMetricItem: View {
    @Environment(\.mistPalette) private var palette

    let icon: String
    let value: String
    let label: String
    var accent: Color? = nil

    public init(icon: String, value: String, label: String, accent: Color? = nil) {
        self.icon = icon
        self.value = value
        self.label = label
        self.accent = accent
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(accent ?? palette.accent)
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            Text(value)
                .font(MistTheme.metric(14.5, weight: .bold))
                .foregroundStyle(palette.primaryText)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.32), value: value)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 古典金框膠囊標籤（深淺模式高對比自適應）
public struct EraPillBadge: View {
    @Environment(\.mistPalette) private var palette

    let title: String
    let color: Color
    var icon: String? = nil

    public init(title: String, color: Color, icon: String? = nil) {
        self.title = title
        self.color = color
        self.icon = icon
    }

    public var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background(
            Capsule()
                .fill(color.opacity(palette.isDark ? 0.16 : 0.12))
        )
        .overlay(
            Capsule()
                .strokeBorder(color.opacity(palette.isDark ? 0.45 : 0.38), lineWidth: 1)
        )
    }
}
