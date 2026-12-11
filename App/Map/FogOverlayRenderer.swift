import CoreGraphics
import Foundation
import MapKit
import MistCore
import UIKit

/// High-performance `MKOverlayRenderer` that draws the historical fog-of-war veil, carves
/// soft-feathered clearings aligned 1:1 with `MistCore`'s Web Mercator `FogTileKey` grid,
/// and paints theme-aware familiarity warmth over frequently revisited paths (`VisitDepthLevel`).
public final class FogOverlayRenderer: MKOverlayRenderer {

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

    private func resolvedHeatGradients() -> (familiar: CGGradient?, wellTrodden: CGGradient?, legendary: CGGradient?) {
        let baseColor = fogOverlay.visitHeatBaseColor
        let peakColor = fogOverlay.visitHeatPeakColor

        gradientLock.lock()
        defer { gradientLock.unlock() }

        if cachedBaseColor != baseColor || cachedPeakColor != peakColor || familiarHeatGradient == nil {
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let midColor = Self.blend(baseColor, with: peakColor, fraction: 0.45)

            familiarHeatGradient = Self.makeHeatGradient(
                colorSpace: colorSpace,
                color: baseColor,
                centerAlpha: 0.075
            )
            wellTroddenHeatGradient = Self.makeHeatGradient(
                colorSpace: colorSpace,
                color: midColor,
                centerAlpha: 0.135
            )
            legendaryHeatGradient = Self.makeHeatGradient(
                colorSpace: colorSpace,
                color: peakColor,
                centerAlpha: 0.200
            )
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

    private static func makeHeatGradient(
        colorSpace: CGColorSpace,
        color: UIColor,
        centerAlpha: CGFloat
    ) -> CGGradient? {
        let colors: [CGColor] = [
            color.withAlphaComponent(centerAlpha).cgColor,
            color.withAlphaComponent(centerAlpha * 0.45).cgColor,
            color.withAlphaComponent(0.0).cgColor
        ]
        return CGGradient(
            colorsSpace: colorSpace,
            colors: colors as CFArray,
            locations: [0.0, 0.55, 1.0]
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

        // 2. Query only explored grid cells visible inside `mapRect` (with feather margin).
        let tileMapWidth = MKMapSize.world.width / Double(1 << fogOverlay.zoomLevel)
        let featherRadiusMapPoints = tileMapWidth * 1.18
        let expandedMapRect = mapRect.insetBy(
            dx: -featherRadiusMapPoints,
            dy: -featherRadiusMapPoints
        )

        let visibleCells = fogOverlay.visibleExploredCells(in: expandedMapRect, paddingTiles: 2)
        guard !visibleCells.isEmpty else { return }

        // 3. Carve clearings using `.destinationOut` so overlapping feathered halos compose smoothly.
        context.setBlendMode(.destinationOut)

        let minMapPointRadius = Double(minimumScreenPointRadius / max(zoomScale, 0.00001))
        let innerRadiusMapPoints = max(tileMapWidth * 0.68, minMapPointRadius * 0.65)
        let outerRadiusMapPoints = max(featherRadiusMapPoints, minMapPointRadius)

        let sampleRect = rect(for: MKMapRect(x: 0, y: 0, width: tileMapWidth, height: tileMapWidth))
        let tileCGWidth = abs(sampleRect.width)
        let cgUnitsPerMapPoint = tileCGWidth / CGFloat(tileMapWidth)
        let innerRadiusCG = CGFloat(innerRadiusMapPoints) * cgUnitsPerMapPoint
        let outerRadiusCG = CGFloat(outerRadiusMapPoints) * cgUnitsPerMapPoint

        let safeZoomScale = max(zoomScale, 0.00001)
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

            if cell.visitCount >= 2 && useGradient && fogOverlay.showsVisitDepthHeat {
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

        // 4. Optional Pass: Paint subtle theme-matched familiarity glow over revisited paths.
        if !revisitedCenters.isEmpty {
            let gradients = resolvedHeatGradients()
            context.setBlendMode(.normal)
            let heatRadiusCG = tileCGWidth * 0.92
            for item in revisitedCenters {
                let gradient: CGGradient?
                switch item.depth {
                case .firstVisit:
                    gradient = nil
                case .familiar:
                    gradient = gradients.familiar
                case .wellTrodden:
                    gradient = gradients.wellTrodden
                case .legendaryRegular:
                    gradient = gradients.legendary
                }
                guard let gradient else { continue }
                context.drawRadialGradient(
                    gradient,
                    startCenter: item.center,
                    startRadius: 0,
                    endCenter: item.center,
                    endRadius: heatRadiusCG,
                    options: []
                )
            }
        }
    }

    /// Triggers an incremental redraw only for the `MKMapRect` covering newly cleared or revisited tiles.
    public func refreshTiles(_ tiles: [FogTileKey]) {
        guard let dirtyRect = fogOverlay.dirtyMapRect(for: tiles) else { return }
        setNeedsDisplay(dirtyRect)
    }

    /// Triggers a full redraw of the fog overlay (e.g., after reset, theme switch, or progress reload).
    public func refreshAll() {
        setNeedsDisplay(MKMapRect.world)
    }
}
