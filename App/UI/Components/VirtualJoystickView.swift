import MistCore
import SwiftUI

/// 克制博物館風圓形羅盤虛擬搖桿（僅於模擬探索模式開啟時顯示）
/// 支援連續 360° 方向與推力控制、鬆手平滑回彈歸零、巡航鎖定與 Reduce Motion / VoiceOver 無障礙。
public struct VirtualJoystickView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let dialDiameter: CGFloat
    public let onInputChanged: (_ headingDegrees: Double, _ throttle: Double) -> Void

    @Binding public var isCruiseLocked: Bool

    @State private var knobOffset: CGSize = .zero
    @State private var isDragging: Bool = false
    @State private var activeHeadingDegrees: Double = 0.0
    @State private var activeThrottle: Double = 0.0

    private let deadZoneFraction: Double = 0.08
    private var knobDiameter: CGFloat { 42 }
    private var maxTravel: CGFloat { (dialDiameter - knobDiameter) * 0.5 - 4 }

    public init(
        dialDiameter: CGFloat = 112,
        isCruiseLocked: Binding<Bool>,
        onInputChanged: @escaping (_ headingDegrees: Double, _ throttle: Double) -> Void
    ) {
        self.dialDiameter = dialDiameter
        self._isCruiseLocked = isCruiseLocked
        self.onInputChanged = onInputChanged
    }

    private var isMoving: Bool {
        activeThrottle > deadZoneFraction
    }

    public var body: some View {
        VStack(spacing: Space.xs) {
            ZStack {
                // Restrained glass compass disc
                Circle()
                    .fill(.regularMaterial)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isMoving ? palette.accent.opacity(0.65) : palette.subtleBorder,
                                lineWidth: isMoving ? 1.0 : 0.5
                            )
                    )

                // Subtle inner orbit ring
                Circle()
                    .strokeBorder(
                        palette.accent.opacity(isMoving ? 0.35 : 0.16),
                        lineWidth: 0.8
                    )
                    .padding(Space.m)

                // Subtle crosshair ticks
                Path { path in
                    let center = dialDiameter / 2
                    let inner: CGFloat = 14
                    let outer: CGFloat = dialDiameter / 2 - 18
                    path.move(to: CGPoint(x: center, y: center - outer))
                    path.addLine(to: CGPoint(x: center, y: center - inner))
                    path.move(to: CGPoint(x: center, y: center + inner))
                    path.addLine(to: CGPoint(x: center, y: center + outer))
                    path.move(to: CGPoint(x: center - outer, y: center))
                    path.addLine(to: CGPoint(x: center - inner, y: center))
                    path.move(to: CGPoint(x: center + inner, y: center))
                    path.addLine(to: CGPoint(x: center + outer, y: center))
                }
                .stroke(palette.subtleBorder, lineWidth: 0.5)

                // Cardinal markers (N / E / S / W)
                cardinalMarker("N", alignment: .top, isNorth: true)
                cardinalMarker("S", alignment: .bottom, isNorth: false)
                cardinalMarker("W", alignment: .leading, isNorth: false)
                cardinalMarker("E", alignment: .trailing, isNorth: false)

                // Draggable thumb knob
                Circle()
                    .fill(isMoving ? palette.accent : palette.elevatedSurface)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isMoving ? palette.accent : palette.subtleBorder,
                                lineWidth: 1.0
                            )
                    )
                    .overlay {
                        Image(systemName: isMoving ? "location.north.fill" : "safari")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isMoving ? palette.accentForeground : palette.accent)
                            .rotationEffect(.degrees(isMoving ? activeHeadingDegrees : 0))
                    }
                    .frame(width: knobDiameter, height: knobDiameter)
                    .offset(knobOffset)
                    .shadow(color: Color.black.opacity(0.16), radius: 4, y: 2)
            }
            .frame(width: dialDiameter, height: dialDiameter)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        handleDragChanged(location: value.location)
                    }
                    .onEnded { _ in
                        handleDragEnded()
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                isMoving
                    ? L10n.fmt("虛擬方向搖桿，正朝 %d 度方向移動", lang: lang, Int(activeHeadingDegrees.rounded()))
                    : L10n.tr("虛擬方向搖桿，拖曳控制模擬移動方向，放開即停止", lang: lang)
            )
            .accessibilityIdentifier("virtual_joystick_pad")

            // Compact Cruise Lock Pill
            Button {
                toggleCruiseLock()
            } label: {
                HStack(spacing: Space.xs) {
                    Image(systemName: isCruiseLocked ? "lock.fill" : "location.north.line")
                        .font(.caption2.weight(.semibold))
                    Text(L10n.tr(isCruiseLocked ? "停止巡航" : "巡航鎖定", lang: lang))
                        .font(MistType.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(isCruiseLocked ? palette.accentForeground : palette.primaryText)
                .padding(.horizontal, Space.m)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isCruiseLocked ? palette.accent : palette.surface.opacity(0.92))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isCruiseLocked ? palette.accent : palette.subtleBorder, lineWidth: 0.5)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr(isCruiseLocked ? "取消定速巡航並停止移動" : "鎖定目前方向持續巡航", lang: lang))
            .accessibilityIdentifier("virtual_joystick_cruise_button")
        }
        .onChange(of: isCruiseLocked) { _, locked in
            if !locked && !isDragging {
                snapKnobToCenter()
            }
        }
        .onDisappear {
            if isMoving {
                activeThrottle = 0
                knobOffset = .zero
                onInputChanged(activeHeadingDegrees, 0)
            }
        }
    }

    private func cardinalMarker(_ text: String, alignment: Alignment, isNorth: Bool) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isNorth ? palette.accent : palette.mutedText)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .padding(6)
    }

    private func handleDragChanged(location: CGPoint) {
        let center = dialDiameter / 2
        let dx = location.x - center
        let dy = location.y - center
        let distance = hypot(dx, dy)
        let clampedDistance = min(distance, maxTravel)
        let rawThrottle = maxTravel > 0 ? min(1.0, Double(distance / maxTravel)) : 0.0

        if !isDragging {
            isDragging = true
            MistTheme.Haptics.lightTap()
        }

        if distance > 0.001 {
            let scale = clampedDistance / distance
            knobOffset = CGSize(width: dx * scale, height: dy * scale)
            let radians = atan2(Double(dx), Double(-dy))
            var degrees = radians * 180.0 / .pi
            if degrees < 0 { degrees += 360.0 }
            activeHeadingDegrees = degrees
        } else {
            knobOffset = .zero
        }

        let effectiveThrottle = rawThrottle < deadZoneFraction ? 0.0 : rawThrottle
        activeThrottle = effectiveThrottle
        onInputChanged(activeHeadingDegrees, effectiveThrottle)
    }

    private func handleDragEnded() {
        isDragging = false
        if isCruiseLocked {
            // Keep cruising along the newly steered heading at full throttle (or stop if released inside dead zone).
            let lockedThrottle = activeThrottle >= deadZoneFraction ? 1.0 : 0.0
            if lockedThrottle > 0 {
                let rad = activeHeadingDegrees * .pi / 180.0
                let targetOffset = CGSize(
                    width: CGFloat(sin(rad)) * maxTravel,
                    height: CGFloat(-cos(rad)) * maxTravel
                )
                withAnimation(reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.24, dampingFraction: 0.78)) {
                    knobOffset = targetOffset
                }
                activeThrottle = 1.0
                onInputChanged(activeHeadingDegrees, 1.0)
            } else {
                isCruiseLocked = false
                snapKnobToCenter()
            }
        } else {
            snapKnobToCenter()
        }
    }

    private func toggleCruiseLock() {
        MistTheme.Haptics.lightTap()
        if isCruiseLocked {
            isCruiseLocked = false
            snapKnobToCenter()
        } else {
            isCruiseLocked = true
            let rad = activeHeadingDegrees * .pi / 180.0
            let targetOffset = CGSize(
                width: CGFloat(sin(rad)) * maxTravel,
                height: CGFloat(-cos(rad)) * maxTravel
            )
            withAnimation(reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.26, dampingFraction: 0.78)) {
                knobOffset = targetOffset
            }
            activeThrottle = 1.0
            onInputChanged(activeHeadingDegrees, 1.0)
        }
    }

    private func snapKnobToCenter() {
        withAnimation(reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.26, dampingFraction: 0.75)) {
            knobOffset = .zero
        }
        activeThrottle = 0.0
        onInputChanged(activeHeadingDegrees, 0.0)
    }
}
