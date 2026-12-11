import SwiftUI

/// 中式朱砂認證印章（支援方形古印 / 圓形典藏印與動態蓋章落印彈跳動畫）
public struct CinnabarSealView: View {
    public enum ShapeKind: Sendable {
        case square
        case circular
    }

    var titleTop: String
    var titleBottom: String
    var shape: ShapeKind
    var size: CGFloat
    var animateDrop: Bool
    var dropDelay: Double

    @State private var stamped: Bool = false
    @State private var ringBurst: Bool = false

    public init(
        titleTop: String = "時代迷霧",
        titleBottom: String = "古蹟認證",
        shape: ShapeKind = .square,
        size: CGFloat = 78,
        animateDrop: Bool = true,
        dropDelay: Double = 0.28
    ) {
        self.titleTop = titleTop
        self.titleBottom = titleBottom
        self.shape = shape
        self.size = size
        self.animateDrop = animateDrop
        self.dropDelay = dropDelay
    }

    public var body: some View {
        ZStack {
            // Subtle crimson ink halo on stamp impact
            if ringBurst {
                Circle()
                    .stroke(MistTheme.cinnabar.opacity(0.45), lineWidth: 2)
                    .frame(width: size * 1.45, height: size * 1.45)
                    .scaleEffect(ringBurst ? 1.25 : 0.65)
                    .opacity(0)
                    .transition(.opacity)
            }

            sealBody
                .frame(width: size, height: size)
                .rotationEffect(.degrees(shape == .square ? -7 : -4))
                .scaleEffect(stamped ? 1.0 : 2.35)
                .opacity(stamped ? 0.94 : 0.0)
        }
        .task {
            if animateDrop {
                stamped = false
                ringBurst = false
                try? await Task.sleep(for: .seconds(dropDelay))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.36, dampingFraction: 0.58, blendDuration: 0.1)) {
                    stamped = true
                }
                MistTheme.Haptics.sealStamp()
                withAnimation(.easeOut(duration: 0.45)) {
                    ringBurst = true
                }
            } else {
                stamped = true
            }
        }
    }

    @ViewBuilder
    private var sealBody: some View {
        switch shape {
        case .square:
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                    .fill(MistTheme.cinnabar.opacity(0.10))
                RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                    .stroke(MistTheme.cinnabar, lineWidth: max(2.2, size * 0.042))
                RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                    .stroke(MistTheme.cinnabar.opacity(0.75), lineWidth: 1)
                    .padding(size * 0.075)

                VStack(spacing: size * 0.03) {
                    Text(titleTop)
                        .font(MistTheme.serifTitle(size * 0.185, weight: .black))
                        .tracking(size * 0.025)
                    Rectangle()
                        .fill(MistTheme.cinnabar.opacity(0.65))
                        .frame(width: size * 0.56, height: 1)
                    Text(titleBottom)
                        .font(MistTheme.serifTitle(size * 0.17, weight: .bold))
                        .tracking(size * 0.025)
                }
                .foregroundStyle(MistTheme.cinnabar)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .padding(.horizontal, size * 0.09)
            }
            .overlay(weatheredGrain)

        case .circular:
            ZStack {
                Circle()
                    .fill(MistTheme.cinnabar.opacity(0.09))
                Circle()
                    .stroke(MistTheme.cinnabar, lineWidth: max(2.2, size * 0.042))
                Circle()
                    .stroke(MistTheme.cinnabar.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [2.5, 2]))
                    .padding(size * 0.09)

                VStack(spacing: size * 0.025) {
                    Image(systemName: "seal.fill")
                        .font(.system(size: size * 0.16))
                    Text(titleTop)
                        .font(MistTheme.serifTitle(size * 0.165, weight: .black))
                    Text(titleBottom)
                        .font(MistTheme.serifTitle(size * 0.135, weight: .bold))
                }
                .foregroundStyle(MistTheme.cinnabar)
                .minimumScaleFactor(0.65)
                .lineLimit(1)
                .padding(.horizontal, size * 0.12)
            }
            .overlay(weatheredGrain)
        }
    }

    private var weatheredGrain: some View {
        Canvas { context, canvasSize in
            // Deterministic subtle ink-texture flecks for authentic hand-stamped feel
            let seeds: [(CGFloat, CGFloat, CGFloat)] = [
                (0.18, 0.22, 1.4), (0.76, 0.19, 1.1), (0.83, 0.67, 1.5),
                (0.24, 0.81, 1.2), (0.52, 0.14, 1.0), (0.64, 0.86, 1.3),
                (0.13, 0.55, 1.1), (0.88, 0.42, 1.2)
            ]
            for (rx, ry, r) in seeds {
                let rect = CGRect(x: canvasSize.width * rx, y: canvasSize.height * ry, width: r, height: r)
                context.fill(Path(ellipseIn: rect), with: .color(MistTheme.parchment.opacity(0.35)))
            }
        }
        .allowsHitTesting(false)
    }
}
