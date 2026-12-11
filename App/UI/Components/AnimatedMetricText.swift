import SwiftUI

/// 克制博物館風格數據欄位（Dynamic Type + 單一強調色）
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
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                Image(systemName: icon)
                    .font(MistType.caption)
                    .foregroundStyle(accent ?? palette.accent)
                Text(label)
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            Text(value)
                .font(MistType.metricCompact)
                .foregroundStyle(palette.primaryText)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.25), value: value)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 克制扁平膠囊標籤（純色微淡底，無厚重邊框）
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
        HStack(spacing: Space.xs) {
            if let icon {
                Image(systemName: icon)
                    .font(MistType.caption)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }
            Text(title)
                .font(MistType.caption)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, Space.s)
        .padding(.vertical, Space.xs)
        .background(
            Capsule()
                .fill(color.opacity(palette.isDark ? 0.14 : 0.10))
        )
    }
}
