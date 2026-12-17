import SwiftUI

/// Hydra's motion tokens as SwiftUI animations, and the Reduce Motion switch (Android's
/// `rememberAnimationsEnabled()`, component/Motion.kt).
///
/// Decorative motion (bursts, pops, parallax, morphs) stays still under Reduce Motion; state
/// changes still happen, just without the movement. Read the setting with
/// `@Environment(\.accessibilityReduceMotion)`, or use `hydraAnimation(_:value:)`.
public enum HydraMotion {
    /// transitions.dev smooth-out, cubic-bezier(0.22, 1, 0.36, 1): fills and colour changes.
    public static let smoothOut = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.22, y: 1),
        endControlPoint: UnitPoint(x: 0.36, y: 1)
    )
    /// transitions.dev pop, cubic-bezier(0.34, 1.96, 0.64, 1): overshooting scale changes.
    public static let popCurve = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.34, y: 1.96),
        endControlPoint: UnitPoint(x: 0.64, y: 1)
    )

    /// Default for state changes (selection, expand/collapse, badges).
    public static let standard = Animation.smooth(duration: 0.3)
    /// Quick feedback: chevrons, sort arrows, toggles of small glyphs.
    public static let quick = Animation.snappy(duration: 0.22)
    /// Glass shapes that morph into each other (add to library, menus): the canvas's
    /// cubic-bezier(.32, 1.3, .5, 1) as a gently bouncy spring.
    public static let morph = Animation.spring(response: 0.42, dampingFraction: 0.74)
    /// Fades for images arriving and banners appearing.
    public static let fade = Animation.easeOut(duration: 0.22)
    /// The favourite heart's fill and colour, 150 ms smooth-out.
    public static let fill = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.15)

    /// `animation`, or nil (no movement) when Reduce Motion is on.
    public static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

extension View {
    /// `.animation(_:value:)` that stays still when Reduce Motion is on.
    public func hydraAnimation<Value: Equatable>(_ animation: Animation = HydraMotion.standard, value: Value) -> some View {
        modifier(ReduceMotionAnimation(animation: animation, value: value))
    }
}

private struct ReduceMotionAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(HydraMotion.animation(animation, reduceMotion: reduceMotion), value: value)
    }
}

/// A cubic Bézier easing curve on 0…1, solved for y at a given x like CSS and Compose's
/// `CubicBezierEasing`. Used where SwiftUI draws frame by frame (the favourite burst).
public struct CubicBezierEasing: Sendable, Equatable {
    public let x1: Double, y1: Double, x2: Double, y2: Double

    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    /// Compose's `EaseOut`.
    public static let easeOut = CubicBezierEasing(0, 0, 0.58, 1)

    public func callAsFunction(_ fraction: Double) -> Double {
        let x = min(max(fraction, 0), 1)
        if x == 0 || x == 1 { return x }
        // Newton–Raphson on x(t), falling back to bisection when the slope flattens.
        var t = x
        for _ in 0..<8 {
            let error = sample(t, x1, x2) - x
            if abs(error) < 1e-6 { return sample(t, y1, y2) }
            let slope = derivative(t, x1, x2)
            if abs(slope) < 1e-6 { break }
            t -= error / slope
        }
        var low = 0.0, high = 1.0
        t = x
        for _ in 0..<32 {
            let value = sample(t, x1, x2)
            if abs(value - x) < 1e-6 { break }
            if value < x { low = t } else { high = t }
            t = (low + high) / 2
        }
        return sample(t, y1, y2)
    }

    private func sample(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t
    }

    private func derivative(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * p1 + 6 * u * t * (p2 - p1) + 3 * t * t * (1 - p2)
    }
}
