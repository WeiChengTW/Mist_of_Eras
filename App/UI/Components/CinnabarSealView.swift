import SwiftUI

/// 中式朱砂認證印章（僅用於獎狀與解鎖認證落印，採用 Dynamic Type 並自動縮放適配尺寸）
public struct CinnabarSealView: View {
    public enum ShapeKind: Sendable {
        case square
        case circular
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        size: CGFloat = 76,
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
            if ringBurst {
                Circle()
                    .stroke(MistTheme.cinnabar.opacity(0.42), lineWidth: 1.5)
                    .frame(width: size * 1.4, height: size * 1.4)
                    .scaleEffect(ringBurst ? 1.2 : 0.7)
                    .opacity(0)
                    .transition(.opacity)
            }

            sealBody
                .frame(width: size, height: size)
                .rotationEffect(.degrees(shape == .square ? -6 : -3))
                .scaleEffect(stamped || reduceMotion ? 1.0 : 2.1)
                .opacity(stamped ? 0.94 : 0.0)
        }
        .task {
            if animateDrop && !reduceMotion {
                stamped = false
                ringBurst = false
                try? await Task.sleep(for: .seconds(dropDelay))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.36, dampingFraction: 0.62, blendDuration: 0.1)) {
                    stamped = true
                }
                MistTheme.Haptics.sealStamp()
                withAnimation(.easeOut(duration: 0.45)) {
                    ringBurst = true
                }
            } else {
                withAnimation(.easeOut(duration: reduceMotion ? 0.15 : 0.0)) {
                    stamped = true
                }
            }
        }
    }

    @ViewBuilder
    private var sealBody: some View {
        switch shape {
        case .square:
            ZStack {
                RoundedRectangle(cornerRadius: Radius.control * 0.6, style: .continuous)
                    .fill(MistTheme.cinnabar.opacity(0.08))
                RoundedRectangle(cornerRadius: Radius.control * 0.6, style: .continuous)
                    .stroke(MistTheme.cinnabar, lineWidth: max(2, size * 0.038))
                RoundedRectangle(cornerRadius: Radius.control * 0.4, style: .continuous)
                    .stroke(MistTheme.cinnabar.opacity(0.70), lineWidth: 0.8)
                    .padding(size * 0.075)

                VStack(spacing: Space.xs * 0.5) {
                    Text(titleTop)
                        .font(MistType.caption)
                        .fontWeight(.bold)
                        .fontDesign(.serif)
                    Rectangle()
                        .fill(MistTheme.cinnabar.opacity(0.6))
                        .frame(width: size * 0.54, height: 0.8)
                    Text(titleBottom)
                        .font(MistType.caption)
                        .fontWeight(.semibold)
                        .fontDesign(.serif)
                }
                .foregroundStyle(MistTheme.cinnabar)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .padding(.horizontal, Space.xs)
            }
            .overlay(weatheredGrain)

        case .circular:
            ZStack {
                Circle()
                    .fill(MistTheme.cinnabar.opacity(0.08))
                Circle()
                    .stroke(MistTheme.cinnabar, lineWidth: max(2, size * 0.038))
                Circle()
                    .stroke(MistTheme.cinnabar.opacity(0.65), style: StrokeStyle(lineWidth: 0.8, dash: [2.5, 2]))
                    .padding(size * 0.09)

                VStack(spacing: 2) {
                    Image(systemName: "seal.fill")
                        .font(MistType.caption)
                    Text(titleTop)
                        .font(MistType.caption)
                        .fontWeight(.bold)
                        .fontDesign(.serif)
                    Text(titleBottom)
                        .font(MistType.caption)
                        .fontDesign(.serif)
                }
                .foregroundStyle(MistTheme.cinnabar)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(.horizontal, Space.xs)
            }
            .overlay(weatheredGrain)
        }
    }

    private var weatheredGrain: some View {
        Canvas { context, canvasSize in
            let seeds: [(CGFloat, CGFloat, CGFloat)] = [
                (0.18, 0.22, 1.3), (0.76, 0.19, 1.1), (0.83, 0.67, 1.4),
                (0.24, 0.81, 1.2), (0.52, 0.14, 1.0), (0.64, 0.86, 1.2),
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
