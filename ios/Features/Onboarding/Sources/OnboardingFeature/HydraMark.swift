import SwiftUI
import HydraDesign

/// The Hydra mark as separate sub-paths, so the splash can trace them one by one.
enum HydraMark {
    static let viewport = HydraLogoShape.viewport

    /// Each sub-path in the mark's 55×49 viewport, in file order (`HydraLogoShape(part:)`'s paths).
    static let parts: [Path] = HydraIconPaths.logoParts.map { (try? SVGPath.path($0)) ?? Path() }

    /// Outline length of each sub-path, in viewport units (Android's `PathMeasure.length`).
    static let lengths: [Double] = parts.map(length(of:))

    /// Trace start per sub-path (file order): the body first, then horns, upper, lower and bottom heads.
    static let traceDelays: [Double] = [550, 550, 450, 450, 650, 650, 150, 350, 350, 280, 280]

    static let traceDuration: Double = 1_300

    /// Length of the traced dash, in viewport units (the design's stroke-dasharray).
    static let dash: Double = 140

    /// The design's #5FE0EA and #3DD6E9, which are Hydra Cloud's text and border colours.
    static let traceColor = HydraColors.cloudText
    static let glowColor = HydraColors.cloudBorder

    /// Maps the 55×49 viewport onto `bounds`, keeping the ratio and centring (like an <img> of hydra.svg).
    static func transform(into bounds: CGRect) -> (CGAffineTransform, scale: CGFloat) {
        let scale = min(bounds.width / viewport.width, bounds.height / viewport.height)
        let dx = bounds.minX + (bounds.width - viewport.width * scale) / 2
        let dy = bounds.minY + (bounds.height - viewport.height * scale) / 2
        return (CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: dx, ty: dy), scale)
    }

    /// Filled mark. The tile and the flying logo both draw through this, so the hand-off is pixel-identical.
    static func draw(in context: GraphicsContext, bounds: CGRect, color: Color = .white, opacity: Double = 1) {
        guard opacity > 0 else { return }
        let (transform, _) = transform(into: bounds)
        for part in parts {
            context.fill(part.applying(transform), with: .color(color.opacity(opacity)))
        }
    }

    /// Splash draw-in at `time` ms: each sub-path traces its outline (0–55%), fills in
    /// while the outline dims (55–80%), then the outline fades out (80–100%).
    static func drawTrace(in context: GraphicsContext, bounds: CGRect, time: Double) {
        let (transform, scale) = transform(into: bounds)
        for (index, part) in parts.enumerated() {
            let p = progress(time, traceDelays[index], traceDuration)
            guard p > 0 else { continue }
            let trace = Ease.draw(progress(p, 0, 0.55))
            let fillIn = Ease.draw(progress(p, 0.55, 0.25))
            let fadeOut = Ease.draw(progress(p, 0.8, 0.2))
            let fill = p < 0.55 ? 0 : p < 0.8 ? fillIn : 1
            let strokeOpacity = p < 0.55 ? 1 : p < 0.8 ? lerp(1, 0.7, fillIn) : lerp(0.7, 0, fadeOut)
            if fill > 0 {
                context.fill(part.applying(transform), with: .color(.white.opacity(fill)))
            }
            if strokeOpacity > 0, lengths[index] > 0 {
                let end = min(1, dash * trace / lengths[index])
                guard end > 0 else { continue }
                context.stroke(
                    part.trimmedPath(from: 0, to: end).applying(transform),
                    with: .color(traceColor.opacity(strokeOpacity)),
                    style: StrokeStyle(lineWidth: 0.5 * scale, lineJoin: .round)
                )
            }
        }
    }

    /// Fill-only version of the trace, for the blurred glow behind it.
    static func drawTraceFill(in context: GraphicsContext, bounds: CGRect, time: Double, color: Color) {
        let (transform, _) = transform(into: bounds)
        for (index, part) in parts.enumerated() {
            let p = progress(time, traceDelays[index], traceDuration)
            let fill = p < 0.55 ? 0 : p < 0.8 ? Ease.draw(progress(p, 0.55, 0.25)) : 1
            if fill > 0 { context.fill(part.applying(transform), with: .color(color.opacity(fill))) }
        }
    }

    /// Arc length of `path`, curves flattened into short chords.
    static func length(of path: Path) -> Double {
        var total = 0.0
        var current = CGPoint.zero
        var start = CGPoint.zero
        func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(b.x - a.x, b.y - a.y) }
        func flatten(_ point: (Double) -> CGPoint) {
            var previous = current
            for step in 1...24 {
                let next = point(Double(step) / 24)
                total += distance(previous, next)
                previous = next
            }
        }
        path.forEach { element in
            switch element {
            case let .move(to):
                current = to
                start = to
            case let .line(to):
                total += distance(current, to)
                current = to
            case let .quadCurve(to, control):
                let from = current
                flatten { t in
                    let u = 1 - t
                    return CGPoint(
                        x: u * u * from.x + 2 * u * t * control.x + t * t * to.x,
                        y: u * u * from.y + 2 * u * t * control.y + t * t * to.y
                    )
                }
                current = to
            case let .curve(to, control1, control2):
                let from = current
                flatten { t in
                    let u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    return CGPoint(
                        x: a * from.x + b * control1.x + c * control2.x + d * to.x,
                        y: a * from.y + b * control1.y + c * control2.y + d * to.y
                    )
                }
                current = to
            case .closeSubpath:
                total += distance(current, start)
                current = start
            }
        }
        return total
    }
}
