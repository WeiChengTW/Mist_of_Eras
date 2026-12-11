import SwiftUI

/// 古典製圖學羅盤玫瑰向量圖騰（支援浮水印與動態緩慢自轉）
public struct CompassRoseView: View {
    var primaryColor: Color = MistTheme.antiqueGold
    var secondaryColor: Color = MistTheme.burnishedBronze
    var showsCardinalLabels: Bool = false
    var isAnimated: Bool = false
    var opacity: Double = 1.0

    @State private var rotationDegrees: Double = 0

    public init(
        primaryColor: Color = MistTheme.antiqueGold,
        secondaryColor: Color = MistTheme.burnishedBronze,
        showsCardinalLabels: Bool = false,
        isAnimated: Bool = false,
        opacity: Double = 1.0
    ) {
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.showsCardinalLabels = showsCardinalLabels
        self.isAnimated = isAnimated
        self.opacity = opacity
    }

    public var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let outerRadius = size * 0.46
            let innerRadius = size * 0.34
            let coreRadius = size * 0.11

            ZStack {
                Canvas { context, _ in
                    // Outer double cartography ring
                    let outerCircle = Path(ellipseIn: CGRect(
                        x: center.x - outerRadius,
                        y: center.y - outerRadius,
                        width: outerRadius * 2,
                        height: outerRadius * 2
                    ))
                    context.stroke(outerCircle, with: .color(primaryColor.opacity(0.6)), lineWidth: max(1, size * 0.012))

                    let midCircle = Path(ellipseIn: CGRect(
                        x: center.x - innerRadius,
                        y: center.y - innerRadius,
                        width: innerRadius * 2,
                        height: innerRadius * 2
                    ))
                    context.stroke(midCircle, with: .color(secondaryColor.opacity(0.45)), style: StrokeStyle(lineWidth: max(0.8, size * 0.008), dash: [3, 3]))

                    // 16 degree ticks
                    for i in 0..<16 {
                        let angle = Double(i) * (Double.pi * 2 / 16)
                        let r1 = i.isMultiple(of: 4) ? outerRadius * 0.86 : outerRadius * 0.92
                        let p1 = CGPoint(x: center.x + cos(angle) * r1, y: center.y + sin(angle) * r1)
                        let p2 = CGPoint(x: center.x + cos(angle) * outerRadius, y: center.y + sin(angle) * outerRadius)
                        var tick = Path()
                        tick.move(to: p1)
                        tick.addLine(to: p2)
                        context.stroke(tick, with: .color(primaryColor.opacity(0.55)), lineWidth: max(0.8, size * 0.008))
                    }

                    // Intercardinal 4-point star (NE, SE, SW, NW)
                    drawStarPoints(
                        in: &context,
                        center: center,
                        angles: [Double.pi / 4, 3 * Double.pi / 4, 5 * Double.pi / 4, 7 * Double.pi / 4],
                        tipRadius: innerRadius * 0.92,
                        waistRadius: coreRadius * 0.85,
                        lightColor: secondaryColor.opacity(0.85),
                        darkColor: secondaryColor.opacity(0.42)
                    )

                    // Cardinal 4-point star (N, E, S, W)
                    drawStarPoints(
                        in: &context,
                        center: center,
                        angles: [-Double.pi / 2, 0, Double.pi / 2, Double.pi],
                        tipRadius: outerRadius * 0.98,
                        waistRadius: coreRadius * 1.15,
                        lightColor: primaryColor,
                        darkColor: secondaryColor
                    )

                    // Center jewel
                    let hub = Path(ellipseIn: CGRect(
                        x: center.x - coreRadius * 0.42,
                        y: center.y - coreRadius * 0.42,
                        width: coreRadius * 0.84,
                        height: coreRadius * 0.84
                    ))
                    context.fill(hub, with: .color(primaryColor))
                    context.stroke(hub, with: .color(Color.black.opacity(0.25)), lineWidth: 1)
                }
                .rotationEffect(.degrees(rotationDegrees))

                if showsCardinalLabels {
                    VStack {
                        Text("N")
                            .font(MistTheme.serifTitle(max(9, size * 0.095), weight: .bold))
                            .foregroundStyle(primaryColor)
                        Spacer()
                        Text("S")
                            .font(MistTheme.serifTitle(max(8, size * 0.085), weight: .semibold))
                            .foregroundStyle(primaryColor.opacity(0.75))
                    }
                    .padding(.vertical, size * 0.01)

                    HStack {
                        Text("W")
                            .font(MistTheme.serifTitle(max(8, size * 0.085), weight: .semibold))
                            .foregroundStyle(primaryColor.opacity(0.75))
                        Spacer()
                        Text("E")
                            .font(MistTheme.serifTitle(max(8, size * 0.085), weight: .semibold))
                            .foregroundStyle(primaryColor.opacity(0.75))
                    }
                    .padding(.horizontal, size * 0.01)
                }
            }
            .opacity(opacity)
            .onAppear {
                guard isAnimated else { return }
                withAnimation(.linear(duration: 38).repeatForever(autoreverses: false)) {
                    rotationDegrees = 360
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func drawStarPoints(
        in context: inout GraphicsContext,
        center: CGPoint,
        angles: [Double],
        tipRadius: CGFloat,
        waistRadius: CGFloat,
        lightColor: Color,
        darkColor: Color
    ) {
        let halfSpread = Double.pi / 4
        for angle in angles {
            let tip = CGPoint(x: center.x + cos(angle) * tipRadius, y: center.y + sin(angle) * tipRadius)
            let leftWaist = CGPoint(
                x: center.x + cos(angle - halfSpread) * waistRadius,
                y: center.y + sin(angle - halfSpread) * waistRadius
            )
            let rightWaist = CGPoint(
                x: center.x + cos(angle + halfSpread) * waistRadius,
                y: center.y + sin(angle + halfSpread) * waistRadius
            )

            var leftHalf = Path()
            leftHalf.move(to: center)
            leftHalf.addLine(to: tip)
            leftHalf.addLine(to: leftWaist)
            leftHalf.closeSubpath()
            context.fill(leftHalf, with: .color(lightColor))

            var rightHalf = Path()
            rightHalf.move(to: center)
            rightHalf.addLine(to: tip)
            rightHalf.addLine(to: rightWaist)
            rightHalf.closeSubpath()
            context.fill(rightHalf, with: .color(darkColor))
        }
    }
}
