import MistCore
import SwiftUI

/// 正八角形御璽外框（用於 UNESCO 世界遺產八角御璽印）
private struct OctagonShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> OctagonShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let cutX = r.width * 0.2929
        let cutY = r.height * 0.2929
        var path = Path()
        path.move(to: CGPoint(x: r.minX + cutX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - cutX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY + cutY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cutY))
        path.addLine(to: CGPoint(x: r.maxX - cutX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX + cutX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.maxY - cutY))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + cutY))
        path.closeSubpath()
        return path
    }
}

/// 五階統一風格克制博物館朱砂認證印章（統一 MistTheme.cinnabar 印泥、思源／宋體刻字與柔和紙紋斑駁）
/// - `.worldHeritage`: 八角雙框御璽印
/// - `.nationalMonument`: 重框大方印
/// - `.municipalMonument`: 點陣古典圓印
/// - `.historicBuilding`: 書卷橢圓藏書印
/// - `.passportStamp`: 雙環旅人郵戳印
public struct CinnabarSealView: View {
    public enum ShapeKind: Sendable {
        case square
        case circular
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mistLanguage) private var lang
    var titleTop: String
    var titleBottom: String
    var grade: SealGrade
    var patronStage: LandmarkUnlockStage?
    var size: CGFloat
    var animateDrop: Bool
    var dropDelay: Double

    @State private var stamped: Bool = false
    @State private var ringBurst: Bool = false

    /// Primary 5-tier museum seal initializer.
    public init(
        titleTop: String = "時代迷霧",
        titleBottom: String = "古蹟認證",
        grade: SealGrade,
        patronStage: LandmarkUnlockStage? = nil,
        size: CGFloat = 76,
        animateDrop: Bool = true,
        dropDelay: Double = 0.28
    ) {
        self.titleTop = titleTop
        self.titleBottom = titleBottom
        self.grade = grade
        self.patronStage = patronStage
        self.size = size
        self.animateDrop = animateDrop
        self.dropDelay = dropDelay
    }

    /// Backward-compatible legacy initializer mapping `.square` / `.circular` to `.nationalMonument` / `.municipalMonument`.
    public init(
        titleTop: String = "時代迷霧",
        titleBottom: String = "古蹟認證",
        shape: ShapeKind = .square,
        size: CGFloat = 76,
        animateDrop: Bool = true,
        dropDelay: Double = 0.28
    ) {
        self.init(
            titleTop: titleTop,
            titleBottom: titleBottom,
            grade: shape == .square ? .nationalMonument : .municipalMonument,
            patronStage: nil,
            size: size,
            animateDrop: animateDrop,
            dropDelay: dropDelay
        )
    }

    private var tiltAngleDegrees: Double {
        switch grade {
        case .worldHeritage: return -4
        case .nationalMonument: return -6
        case .municipalMonument: return -3
        case .historicBuilding: return -5
        case .passportStamp: return -7
        }
    }

    private var localizedTop: String {
        L10n.tr(titleTop, lang: lang)
    }

    private var localizedBottom: String {
        L10n.tr(titleBottom, lang: lang)
    }

    private var sealTracking: CGFloat {
        lang == .english ? -0.35 : 0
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
                .overlay(patronFlourishDots)
                .frame(width: size, height: size)
                .rotationEffect(.degrees(tiltAngleDegrees))
                .scaleEffect(stamped || reduceMotion ? 1.0 : 2.1)
                .opacity(stamped ? 0.94 : 0.0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(grade.displayName(for: lang)) \(L10n.tr(grade.formTitle, lang: lang)): \(localizedTop) \(localizedBottom)")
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
        switch grade {
        case .worldHeritage:
            worldHeritageOctagonSeal
        case .nationalMonument:
            nationalMonumentSquareSeal
        case .municipalMonument:
            municipalMonumentCircularSeal
        case .historicBuilding:
            historicBuildingOvalSeal
        case .passportStamp:
            passportDoubleRingStamp
        }
    }

    // 1. UNESCO 世界遺產：八角雙框御璽印
    private var worldHeritageOctagonSeal: some View {
        ZStack {
            OctagonShape()
                .fill(MistTheme.cinnabar.opacity(0.09))
            OctagonShape()
                .stroke(MistTheme.cinnabar, lineWidth: max(2.2, size * 0.04))
            OctagonShape(insetAmount: size * 0.085)
                .stroke(MistTheme.cinnabar.opacity(0.75), lineWidth: 0.9)

            VStack(spacing: 1.5) {
                Image(systemName: "globe.asia.australia.fill")
                    .font(.caption2)
                Text(localizedTop)
                    .font(MistType.caption)
                    .fontWeight(.bold)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
                Rectangle()
                    .fill(MistTheme.cinnabar.opacity(0.65))
                    .frame(width: size * 0.46, height: 0.8)
                Text(localizedBottom)
                    .font(MistType.caption)
                    .fontWeight(.semibold)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
            }
            .foregroundStyle(MistTheme.cinnabar)
            .minimumScaleFactor(0.42)
            .lineLimit(1)
            .padding(.horizontal, size * 0.14)
        }
        .overlay(weatheredGrain)
    }

    // 2. 國定古蹟：重框大方印（厚外方框＋細內方框＋四角幾何角飾）
    private var nationalMonumentSquareSeal: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.control * 0.55, style: .continuous)
                .fill(MistTheme.cinnabar.opacity(0.08))
            RoundedRectangle(cornerRadius: Radius.control * 0.55, style: .continuous)
                .stroke(MistTheme.cinnabar, lineWidth: max(2.1, size * 0.04))
            RoundedRectangle(cornerRadius: Radius.control * 0.35, style: .continuous)
                .stroke(MistTheme.cinnabar.opacity(0.72), lineWidth: 0.85)
                .padding(size * 0.08)

            // Minimalist 4-corner geometric accents
            Canvas { context, canvasSize in
                let pad = canvasSize.width * 0.145
                let arm = canvasSize.width * 0.085
                var path = Path()
                // Top-left
                path.move(to: CGPoint(x: pad, y: pad + arm))
                path.addLine(to: CGPoint(x: pad, y: pad))
                path.addLine(to: CGPoint(x: pad + arm, y: pad))
                // Top-right
                path.move(to: CGPoint(x: canvasSize.width - pad - arm, y: pad))
                path.addLine(to: CGPoint(x: canvasSize.width - pad, y: pad))
                path.addLine(to: CGPoint(x: canvasSize.width - pad, y: pad + arm))
                // Bottom-left
                path.move(to: CGPoint(x: pad, y: canvasSize.height - pad - arm))
                path.addLine(to: CGPoint(x: pad, y: canvasSize.height - pad))
                path.addLine(to: CGPoint(x: pad + arm, y: canvasSize.height - pad))
                // Bottom-right
                path.move(to: CGPoint(x: canvasSize.width - pad - arm, y: canvasSize.height - pad))
                path.addLine(to: CGPoint(x: canvasSize.width - pad, y: canvasSize.height - pad))
                path.addLine(to: CGPoint(x: canvasSize.width - pad, y: canvasSize.height - pad - arm))
                context.stroke(path, with: .color(MistTheme.cinnabar.opacity(0.75)), lineWidth: 1.0)
            }
            .allowsHitTesting(false)

            VStack(spacing: Space.xs * 0.5) {
                Text(localizedTop)
                    .font(MistType.caption)
                    .fontWeight(.bold)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
                Rectangle()
                    .fill(MistTheme.cinnabar.opacity(0.6))
                    .frame(width: size * 0.52, height: 0.8)
                Text(localizedBottom)
                    .font(MistType.caption)
                    .fontWeight(.semibold)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
            }
            .foregroundStyle(MistTheme.cinnabar)
            .minimumScaleFactor(0.42)
            .lineLimit(1)
            .padding(.horizontal, Space.xs)
        }
        .overlay(weatheredGrain)
    }

    // 3. 市定／縣市定古蹟：點陣古典圓印（呼應點陣迷霧）
    private var municipalMonumentCircularSeal: some View {
        ZStack {
            Circle()
                .fill(MistTheme.cinnabar.opacity(0.08))
            Circle()
                .stroke(MistTheme.cinnabar, lineWidth: max(2.0, size * 0.038))
            Circle()
                .stroke(MistTheme.cinnabar.opacity(0.68), style: StrokeStyle(lineWidth: 0.9, dash: [2.2, 2.2]))
                .padding(size * 0.095)

            VStack(spacing: 1.5) {
                Image(systemName: "building.columns.fill")
                    .font(.caption2)
                Text(localizedTop)
                    .font(MistType.caption)
                    .fontWeight(.bold)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
                Text(localizedBottom)
                    .font(MistType.caption)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
            }
            .foregroundStyle(MistTheme.cinnabar)
            .minimumScaleFactor(0.42)
            .lineLimit(1)
            .padding(.horizontal, size * 0.12)
        }
        .overlay(weatheredGrain)
    }

    // 4. 歷史建築／登錄文資：書卷橢圓藏書印
    private var historicBuildingOvalSeal: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(MistTheme.cinnabar.opacity(0.08))
                .frame(width: size * 0.82, height: size)
            Capsule(style: .continuous)
                .stroke(MistTheme.cinnabar, lineWidth: max(1.8, size * 0.034))
                .frame(width: size * 0.82, height: size)
            Capsule(style: .continuous)
                .stroke(MistTheme.cinnabar.opacity(0.68), lineWidth: 0.8)
                .frame(width: size * 0.68, height: size * 0.86)

            VStack(spacing: 2) {
                Text(localizedTop)
                    .font(MistType.caption)
                    .fontWeight(.bold)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
                Rectangle()
                    .fill(MistTheme.cinnabar.opacity(0.55))
                    .frame(width: size * 0.40, height: 0.8)
                Text(localizedBottom)
                    .font(MistType.caption)
                    .fontWeight(.medium)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
            }
            .foregroundStyle(MistTheme.cinnabar)
            .minimumScaleFactor(0.42)
            .lineLimit(1)
            .padding(.horizontal, size * 0.16)
        }
        .overlay(weatheredGrain)
    }

    // 5. 國家護照／地名由來／成就獎狀：雙環旅人郵戳印
    private var passportDoubleRingStamp: some View {
        ZStack {
            Circle()
                .fill(MistTheme.cinnabar.opacity(0.07))
            Circle()
                .stroke(MistTheme.cinnabar, lineWidth: max(1.9, size * 0.035))
            Circle()
                .stroke(MistTheme.cinnabar.opacity(0.72), lineWidth: 0.9)
                .padding(size * 0.09)

            // Double horizontal postmark date-band lines
            VStack(spacing: size * 0.36) {
                Rectangle()
                    .fill(MistTheme.cinnabar.opacity(0.62))
                    .frame(width: size * 0.72, height: 0.8)
                Rectangle()
                    .fill(MistTheme.cinnabar.opacity(0.62))
                    .frame(width: size * 0.72, height: 0.8)
            }

            VStack(spacing: 1.5) {
                Text(localizedTop)
                    .font(MistType.caption)
                    .fontWeight(.bold)
                    .fontDesign(.serif)
                    .tracking(sealTracking)
                Text(localizedBottom)
                    .font(.caption2.monospaced().weight(.semibold))
            }
            .foregroundStyle(MistTheme.cinnabar)
            .minimumScaleFactor(0.42)
            .lineLimit(1)
            .padding(.horizontal, size * 0.14)
        }
        .overlay(weatheredGrain)
    }

    /// 熟客／守護者極克制框角朱點飾（熟客 1 點、守護者 2 點）
    @ViewBuilder
    private var patronFlourishDots: some View {
        if let patronStage, patronStage == .storyUnlocked || patronStage == .mastered {
            let dotSize = max(3.0, size * 0.055)
            ZStack {
                Circle()
                    .fill(MistTheme.cinnabar)
                    .frame(width: dotSize, height: dotSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(size * 0.03)

                if patronStage == .mastered {
                    Circle()
                        .fill(MistTheme.cinnabar)
                        .frame(width: dotSize, height: dotSize)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(size * 0.03)
                }
            }
            .allowsHitTesting(false)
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
