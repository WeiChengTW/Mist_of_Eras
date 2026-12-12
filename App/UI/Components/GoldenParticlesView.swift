import SwiftUI

/// 解鎖遺跡時的金色星芒與迷霧散開粒子動效（3.2 秒後自動停止重繪，並完整尊重系統 Reduce Motion）
public struct GoldenParticlesView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var accentColor: Color = MistTheme.radiantGold
    var particleCount: Int = 34
    var duration: TimeInterval = 3.2

    @State private var startDate = Date()
    @State private var isPlaying: Bool = true

    public init(
        accentColor: Color = MistTheme.radiantGold,
        particleCount: Int = 34,
        duration: TimeInterval = 3.2
    ) {
        self.accentColor = accentColor
        self.particleCount = particleCount
        self.duration = duration
    }

    public var body: some View {
        if reduceMotion {
            EmptyView()
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                let fadeOutWindow = 0.65
                let overallFade: Double = {
                    if !isPlaying || elapsed >= duration { return 0 }
                    if elapsed > duration - fadeOutWindow {
                        return max(0, (duration - elapsed) / fadeOutWindow)
                    }
                    return 1.0
                }()

                Canvas { context, size in
                    guard overallFade > 0.01 else { return }
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let maxRadius = min(size.width, size.height) * 0.54

                    // Expanding fog-clearing golden ring
                    let waveProgress = min(elapsed / 1.4, 1.0)
                    if waveProgress < 1.0 {
                        let radius = maxRadius * CGFloat(0.18 + waveProgress * 0.92)
                        let ringRect = CGRect(
                            x: center.x - radius,
                            y: center.y - radius,
                            width: radius * 2,
                            height: radius * 2
                        )
                        context.stroke(
                            Path(ellipseIn: ringRect),
                            with: .color(accentColor.opacity((1.0 - waveProgress) * 0.55 * overallFade)),
                            lineWidth: max(1, CGFloat(3.5 * (1.0 - waveProgress)))
                        )
                    }

                    // Drifting golden embers & compass dust
                    for index in 0..<particleCount {
                        let seed = Double(index) * 1.61803398875
                        let baseAngle = (Double(index) / Double(particleCount)) * Double.pi * 2 + sin(seed * 7) * 0.25
                        let speed = 0.22 + (seed.truncatingRemainder(dividingBy: 0.35))
                        let cycle = (elapsed * speed + seed).truncatingRemainder(dividingBy: 1.0)

                        let radial = maxRadius * CGFloat(0.14 + cycle * 0.95)
                        let swirl = baseAngle + cycle * 0.45
                        let x = center.x + cos(swirl) * radial
                        let y = center.y + sin(swirl) * radial - CGFloat(cycle * 14)

                        let alpha = sin(cycle * Double.pi) * 0.85 * overallFade
                        let dotSize = CGFloat(2.0 + (Double(index % 4) * 1.1)) * CGFloat(1.0 - cycle * 0.35)

                        let rect = CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize)
                        let color = index.isMultiple(of: 3) ? MistTheme.parchment : accentColor
                        context.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
                    }
                }
            }
            .allowsHitTesting(false)
            .task {
                startDate = Date()
                isPlaying = true
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                isPlaying = false
            }
        }
    }
}
