import CoreGraphics
import Foundation
import MapKit
import MistCore
import UIKit

/// High-performance `MKOverlayRenderer` that draws the historical fog-of-war veil, carves
/// clearings aligned 1:1 with `MistCore`'s Web Mercator `FogTileKey` grid (supporting both
/// `.stippledDotMatrix` engraved halftone dots and `.softFeathered` radial mist gradients),
/// and paints uniform tiered warmth over revisited paths (`VisitDepthLevel`) via transparency layers.
public final class FogOverlayRenderer: MKOverlayRenderer {

    private struct StippleSample {
        let mapPoint: MKMapPoint
        var normalizedDistance: Double
    }

    private let fogOverlay: FogOverlay
    private let clearGradient: CGGradient?

    private let gradientLock = NSLock()
    private var cachedBaseColor: UIColor?
    private var cachedPeakColor: UIColor?
    private var familiarHeatGradient: CGGradient?
    private var wellTroddenHeatGradient: CGGradient?
    private var legendaryHeatGradient: CGGradient?

    /// Minimum screen-point radius for cleared cells when zoomed far out so explored paths stay visible.
    private let minimumScreenPointRadius: CGFloat = 1.6

    public init(overlay: FogOverlay) {
        self.fogOverlay = overlay

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let clearColors: [CGColor] = [
            UIColor(white: 1.0, alpha: 1.0).cgColor,
            UIColor(white: 1.0, alpha: 0.72).cgColor,
            UIColor(white: 1.0, alpha: 0.0).cgColor
        ]
        self.clearGradient = CGGradient(
            colorsSpace: colorSpace,
            colors: clearColors as CFArray,
            locations: [0.0, 0.45, 1.0]
        )

        super.init(overlay: overlay)
    }

    /// Generates full-alpha gradients used inside per-tier `CGContext` transparency layers
    /// so adjacent cells coalesce into a uniform, blotch-free ribbon at exact tier opacity.
    private func resolvedHeatGradients() -> (familiar: CGGradient?, wellTrodden: CGGradient?, legendary: CGGradient?) {
        let baseColor = fogOverlay.visitHeatBaseColor
        let peakColor = fogOverlay.visitHeatPeakColor

        gradientLock.lock()
        defer { gradientLock.unlock() }

        if cachedBaseColor != baseColor || cachedPeakColor != peakColor || familiarHeatGradient == nil {
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let midColor = Self.blend(baseColor, with: peakColor, fraction: 0.48)

            familiarHeatGradient = Self.makeLayerHeatGradient(colorSpace: colorSpace, color: baseColor)
            wellTroddenHeatGradient = Self.makeLayerHeatGradient(colorSpace: colorSpace, color: midColor)
            legendaryHeatGradient = Self.makeLayerHeatGradient(colorSpace: colorSpace, color: peakColor)
            cachedBaseColor = baseColor
            cachedPeakColor = peakColor
        }

        return (familiarHeatGradient, wellTroddenHeatGradient, legendaryHeatGradient)
    }

    private static func blend(_ lhs: UIColor, with rhs: UIColor, fraction: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        lhs.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        rhs.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = min(1, max(0, fraction))
        return UIColor(
            red: r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue: b1 + (b2 - b1) * t,
            alpha: a1 + (a2 - a1) * t
        )
    }

    private static func makeLayerHeatGradient(
        colorSpace: CGColorSpace,
        color: UIColor
    ) -> CGGradient? {
        let solid = color.withAlphaComponent(1.0)
        let colors: [CGColor] = [
            solid.cgColor,
            solid.cgColor,
            solid.withAlphaComponent(0.0).cgColor
        ]
        return CGGradient(
            colorsSpace: colorSpace,
            colors: colors as CFArray,
            locations: [0.0, 0.72, 1.0]
        )
    }

    public override func canDraw(_ mapRect: MKMapRect, zoomScale: MKZoomScale) -> Bool {
        true
    }

    public override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let cgBounds = rect(for: mapRect)
        guard !cgBounds.isNull, !cgBounds.isEmpty else { return }

        context.saveGState()
        defer { context.restoreGState() }

        // 1. Paint the atmospheric historical mist over the requested map tile.
        context.setFillColor(fogOverlay.fogColor.cgColor)
        context.fill(cgBounds)

        // 2. Query only explored grid cells visible inside `mapRect` (with feather/stipple margin).
        let tileMapWidth = MKMapSize.world.width / Double(1 << fogOverlay.zoomLevel)
        let outerHaloMapPoints = tileMapWidth * 1.36
        let expandedMapRect = mapRect.insetBy(
            dx: -outerHaloMapPoints,
            dy: -outerHaloMapPoints
        )

        let visibleCells = fogOverlay.visibleExploredCells(in: expandedMapRect, paddingTiles: 2)
        guard !visibleCells.isEmpty else { return }

        // 3. Carve clearings using `.destinationOut`.
        context.setBlendMode(.destinationOut)

        let safeZoomScale = max(zoomScale, 0.00001)
        let sampleRect = rect(for: MKMapRect(x: 0, y: 0, width: tileMapWidth, height: tileMapWidth))
        let tileCGWidth = abs(sampleRect.width)
        let cgUnitsPerMapPoint = tileCGWidth / CGFloat(tileMapWidth)
        let tileScreenWidth = tileCGWidth * safeZoomScale

        let edgeStyle = fogOverlay.edgeStyle
        let useStippledEdge = (edgeStyle == .stippledDotMatrix) && (tileScreenWidth >= 10.0)
        var revisitedCenters: [(center: CGPoint, depth: VisitDepthLevel)] = []

        if useStippledEdge {
            revisitedCenters = drawStippledClearings(
                visibleCells: visibleCells,
                cgBounds: cgBounds,
                tileMapWidth: tileMapWidth,
                tileScreenWidth: tileScreenWidth,
                cgUnitsPerMapPoint: cgUnitsPerMapPoint,
                in: context
            )
        } else {
            revisitedCenters = drawFeatheredClearings(
                visibleCells: visibleCells,
                tileMapWidth: tileMapWidth,
                cgUnitsPerMapPoint: cgUnitsPerMapPoint,
                safeZoomScale: safeZoomScale,
                in: context
            )
        }

        // 4. Paint cumulative transparency-layered familiarity warmth over revisited paths:
        //    1x = 0% (pure map), 2-3x = ~22%, 4-7x = ~41%, 8+x = ~58%
        if !revisitedCenters.isEmpty && fogOverlay.showsVisitDepthHeat {
            drawVisitDepthLayers(
                revisitedCenters: revisitedCenters,
                cgBounds: cgBounds,
                tileCGWidth: tileCGWidth,
                safeZoomScale: safeZoomScale,
                in: context
            )
        }
    }

    private func drawVisitDepthLayers(
        revisitedCenters: [(center: CGPoint, depth: VisitDepthLevel)],
        cgBounds: CGRect,
        tileCGWidth: CGFloat,
        safeZoomScale: CGFloat,
        in context: CGContext
    ) {
        let gradients = resolvedHeatGradients()
        let heatRadiusCG = max(tileCGWidth * 1.08, CGFloat(1.8 / safeZoomScale))

        context.saveGState()
        context.clip(to: cgBounds)
        context.setBlendMode(.normal)

        let tiers: [(minDepth: VisitDepthLevel, alpha: CGFloat, gradient: CGGradient?)] = [
            (.familiar, 0.22, gradients.familiar),
            (.wellTrodden, 0.24, gradients.wellTrodden),
            (.legendaryRegular, 0.30, gradients.legendary)
        ]

        for tier in tiers {
            guard let gradient = tier.gradient else { continue }
            let centers = revisitedCenters.compactMap { $0.depth >= tier.minDepth ? $0.center : nil }
            guard !centers.isEmpty else { continue }

            context.saveGState()
            context.setAlpha(tier.alpha)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            for center in centers {
                context.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: heatRadiusCG,
                    options: []
                )
            }
            context.endTransparencyLayer()
            context.restoreGState()
        }

        context.restoreGState()
    }

    // MARK: - Stippled Dot-Matrix Carving

    private func drawStippledClearings(
        visibleCells: [ExploredCell],
        cgBounds: CGRect,
        tileMapWidth: Double,
        tileScreenWidth: CGFloat,
        cgUnitsPerMapPoint: CGFloat,
        in context: CGContext
    ) -> [(center: CGPoint, depth: VisitDepthLevel)] {
        let coreRadiusMapPoints = tileMapWidth * 0.64
        let innerAnnulusMapPoints = tileMapWidth * 0.56
        let outerRadiusMapPoints = tileMapWidth * 1.32
        let annulusSpan = outerRadiusMapPoints - innerAnnulusMapPoints
        let coreRadiusCG = CGFloat(coreRadiusMapPoints) * cgUnitsPerMapPoint

        // World-aligned integer lattice pitch (doubled at medium zoom to prevent moiré or clutter).
        let subdivisions = tileScreenWidth >= 20.0 ? 4.0 : 2.0
        let latticeStep = tileMapWidth / subdivisions
        let latticeStepCG = CGFloat(latticeStep) * cgUnitsPerMapPoint

        var stippleSamples: [UInt64: StippleSample] = [:]
        stippleSamples.reserveCapacity(min(visibleCells.count * 12, 8192))

        var revisitedCenters: [(center: CGPoint, depth: VisitDepthLevel)] = []
        context.setFillColor(UIColor(white: 1.0, alpha: 1.0).cgColor)

        for cell in visibleCells {
            let centerMP = CoordinateConverter.centerMapPoint(of: cell.key)
            let centerCG = point(for: centerMP)

            if cell.visitCount >= 2 {
                revisitedCenters.append((centerCG, cell.depthLevel))
            }

            let coreRect = CGRect(
                x: centerCG.x - coreRadiusCG,
                y: centerCG.y - coreRadiusCG,
                width: coreRadiusCG * 2.0,
                height: coreRadiusCG * 2.0
            )
            context.fillEllipse(in: coreRect)

            let minGX = Int64(floor((centerMP.x - outerRadiusMapPoints) / latticeStep))
            let maxGX = Int64(floor((centerMP.x + outerRadiusMapPoints) / latticeStep))
            let minGY = Int64(floor((centerMP.y - outerRadiusMapPoints) / latticeStep))
            let maxGY = Int64(floor((centerMP.y + outerRadiusMapPoints) / latticeStep))

            for gx in minGX...maxGX {
                for gy in minGY...maxGY {
                    let jitter = Self.deterministicJitter(gx: gx, gy: gy)
                    let dotMPX = (Double(gx) + 0.5 + jitter.dx * 0.26) * latticeStep
                    let dotMPY = (Double(gy) + 0.5 + jitter.dy * 0.26) * latticeStep

                    let dist = hypot(dotMPX - centerMP.x, dotMPY - centerMP.y)
                    guard dist > innerAnnulusMapPoints, dist < outerRadiusMapPoints else { continue }

                    let t = (dist - innerAnnulusMapPoints) / annulusSpan
                    let packed = (UInt64(UInt32(truncatingIfNeeded: gx)) << 32)
                        | UInt64(UInt32(truncatingIfNeeded: gy))

                    if let existing = stippleSamples[packed] {
                        if t < existing.normalizedDistance {
                            stippleSamples[packed] = StippleSample(
                                mapPoint: existing.mapPoint,
                                normalizedDistance: t
                            )
                        }
                    } else {
                        stippleSamples[packed] = StippleSample(
                            mapPoint: MKMapPoint(x: dotMPX, y: dotMPY),
                            normalizedDistance: t
                        )
                    }
                }
            }
        }

        let maxDotRadiusCG = latticeStepCG * 0.48
        let drawBounds = cgBounds.insetBy(dx: -maxDotRadiusCG, dy: -maxDotRadiusCG)

        for sample in stippleSamples.values {
            let dotCG = point(for: sample.mapPoint)
            guard drawBounds.contains(dotCG) else { continue }

            let t = sample.normalizedDistance
            let radiusFactor = pow(max(0.0, 1.0 - t), 0.88)
            let radiusCG = maxDotRadiusCG * CGFloat(radiusFactor)
            guard radiusCG >= 0.45 else { continue }

            let alpha = CGFloat(max(0.55, 0.96 - t * 0.34))
            context.setFillColor(UIColor(white: 1.0, alpha: alpha).cgColor)
            let dotRect = CGRect(
                x: dotCG.x - radiusCG,
                y: dotCG.y - radiusCG,
                width: radiusCG * 2.0,
                height: radiusCG * 2.0
            )
            context.fillEllipse(in: dotRect)
        }

        return revisitedCenters
    }

    /// Pure deterministic pseudo-random offset in `[-1, 1]` derived from world integer lattice coordinates.
    private static func deterministicJitter(gx: Int64, gy: Int64) -> (dx: Double, dy: Double) {
        var h = UInt64(bitPattern: gx) &* 0x9E3779B97F4A7C15
        h ^= UInt64(bitPattern: gy) &* 0xBF58476D1CE4E5B9
        h = (h ^ (h >> 30)) &* 0xBF58476D1CE4E5B9
        h = (h ^ (h >> 27)) &* 0x94D049BB133111EB
        h ^= (h >> 31)

        let u1 = Double(h & 0xFFFF) / 65535.0
        let u2 = Double((h >> 16) & 0xFFFF) / 65535.0
        return (dx: u1 * 2.0 - 1.0, dy: u2 * 2.0 - 1.0)
    }

    // MARK: - Soft Feathered Clearing

    private func drawFeatheredClearings(
        visibleCells: [ExploredCell],
        tileMapWidth: Double,
        cgUnitsPerMapPoint: CGFloat,
        safeZoomScale: CGFloat,
        in context: CGContext
    ) -> [(center: CGPoint, depth: VisitDepthLevel)] {
        let featherRadiusMapPoints = tileMapWidth * 1.18
        let minMapPointRadius = Double(minimumScreenPointRadius / safeZoomScale)
        let innerRadiusMapPoints = max(tileMapWidth * 0.68, minMapPointRadius * 0.65)
        let outerRadiusMapPoints = max(featherRadiusMapPoints, minMapPointRadius)

        let innerRadiusCG = CGFloat(innerRadiusMapPoints) * cgUnitsPerMapPoint
        let outerRadiusCG = CGFloat(outerRadiusMapPoints) * cgUnitsPerMapPoint
        let outerRadiusScreenPoints = outerRadiusCG * safeZoomScale

        let useGradient = outerRadiusScreenPoints >= 3.0 && clearGradient != nil
        var visitedScreenBuckets: Set<UInt64> = []
        let shouldCoalesce = outerRadiusScreenPoints < 2.5
        if shouldCoalesce {
            visitedScreenBuckets.reserveCapacity(min(visibleCells.count, 4096))
        }

        if !useGradient {
            context.setFillColor(UIColor(white: 1.0, alpha: 0.92).cgColor)
        }

        let bucketCellDrawingUnits = max(1.0, 1.5 / safeZoomScale)
        var revisitedCenters: [(center: CGPoint, depth: VisitDepthLevel)] = []

        for cell in visibleCells {
            let centerMapPoint = CoordinateConverter.centerMapPoint(of: cell.key)
            let centerCG = point(for: centerMapPoint)

            if cell.visitCount >= 2 {
                revisitedCenters.append((centerCG, cell.depthLevel))
            }

            if shouldCoalesce {
                let rawX = floor(centerCG.x / bucketCellDrawingUnits)
                let rawY = floor(centerCG.y / bucketCellDrawingUnits)
                let bucketX = rawX.isFinite ? Int32(clamping: Int64(rawX)) : 0
                let bucketY = rawY.isFinite ? Int32(clamping: Int64(rawY)) : 0
                let packed = (UInt64(bitPattern: Int64(bucketX)) << 32) | UInt64(UInt32(bitPattern: bucketY))
                if !visitedScreenBuckets.insert(packed).inserted {
                    continue
                }
            }

            if useGradient, let gradient = clearGradient {
                context.drawRadialGradient(
                    gradient,
                    startCenter: centerCG,
                    startRadius: innerRadiusCG,
                    endCenter: centerCG,
                    endRadius: outerRadiusCG,
                    options: [.drawsBeforeStartLocation]
                )
            } else {
                let ellipseRect = CGRect(
                    x: centerCG.x - outerRadiusCG,
                    y: centerCG.y - outerRadiusCG,
                    width: outerRadiusCG * 2.0,
                    height: outerRadiusCG * 2.0
                )
                context.fillEllipse(in: ellipseRect)
            }
        }

        return revisitedCenters
    }

    /// Triggers an incremental redraw only for the `MKMapRect` covering newly cleared or revisited tiles.
    public func refreshTiles(_ tiles: [FogTileKey]) {
        guard let dirtyRect = fogOverlay.dirtyMapRect(for: tiles) else { return }
        setNeedsDisplay(dirtyRect)
    }

    /// Triggers a full redraw of the fog overlay (e.g., after reset, edge style switch, or progress reload).
    public func refreshAll() {
        setNeedsDisplay(MKMapRect.world)
    }
}
