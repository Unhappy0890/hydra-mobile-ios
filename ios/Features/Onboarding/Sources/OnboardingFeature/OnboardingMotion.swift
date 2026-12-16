import Foundation
import HydraDesign

/// Timings of the first-entrance intro, in ms from the moment the splash starts.
/// They mirror the approved design canvas: the splash runs for `splash`, then the
/// reveal hands the logo over to step 1 while its art bursts in.
enum Intro {
    static let splash: Double = 2_300
    static let reveal: Double = 1_100

    /// Reveal-relative: the flying logo lands on the tile and the tile's own logo takes over.
    static let landing: Double = 800

    /// Past this every entrance animation of step 1 has finished.
    static let end: Double = splash + 1_800
}

/// The intro's easing curves, the same control points as Android's `CubicBezierEasing`s.
enum Ease {
    static let out = CubicBezierEasing(0, 0, 0.58, 1)
    static let `in` = CubicBezierEasing(0.42, 0, 1, 1)
    static let standard = CubicBezierEasing(0.25, 0.1, 0.25, 1)
    static let expoOut = CubicBezierEasing(0.16, 1, 0.3, 1)
    static let pop = CubicBezierEasing(0.2, 0.8, 0.2, 1)
    static let flight = CubicBezierEasing(0.65, 0, 0.35, 1)
    static let draw = CubicBezierEasing(0.45, 0, 0.25, 1)
    /// Android guards this curve near 1 because Compose's solver can't find a root there; the
    /// HydraDesign solver falls back to bisection, so it's used as is.
    static let warp = CubicBezierEasing(0.55, 0, 0.9, 0.4)
}

/// 0 before `start`, 1 after `start` + `duration`.
func progress(_ time: Double, _ start: Double, _ duration: Double) -> Double {
    min(max((time - start) / duration, 0), 1)
}

func eased(_ time: Double, _ start: Double, _ duration: Double, _ easing: CubicBezierEasing) -> Double {
    easing(progress(time, start, duration))
}

func lerp(_ from: Double, _ to: Double, _ fraction: Double) -> Double {
    from + (to - from) * fraction
}

/// Kotlin's `Float.mod(1f)`: the fractional part, always in 0..<1, negative values included.
func fractionalPart(_ value: Double) -> Double {
    value - value.rounded(.down)
}

/// Gentle up-and-down float, 0 → -`amplitude` → 0 every `period` ms (like an ease-in-out keyframe loop).
func bob(_ timeMs: Double, period: Double, phase: Double, amplitude: Double) -> Double {
    let cycle = fractionalPart((timeMs + phase) / period)
    return -amplitude * (1 - cos(2 * .pi * cycle)) / 2
}

/// Back-and-forth 0 → 1 → 0 over 2 × `halfPeriod` ms, eased at both ends.
func pingPong(_ timeMs: Double, halfPeriod: Double, phase: Double = 0) -> Double {
    let cycle = fractionalPart((timeMs + phase) / (2 * halfPeriod))
    return (1 - cos(2 * .pi * cycle)) / 2
}

/// The two clocks the onboarding draws from, read at a frame's date. Android's
/// `rememberFrameTime` (`time`) and the intro's `Animatable` (`clock`).
struct OnboardingTimeline: Equatable {
    /// When the screen appeared: `time` counts from here.
    var origin: Date
    /// When the splash started (covers warmed, or the wait ran out). Nil until then.
    var introStart: Date?
    /// The intro has played (or is skipped under Reduce Motion): `clock` sits at its end.
    var introDone: Bool
    /// Reduce Motion: nothing drifts, `time` stays 0.
    var still: Bool
    /// Debug builds: holds `clock` at this many ms, to look at one frame of the intro.
    var frozenClock: Double?

    /// Milliseconds since the screen appeared; 0 when nothing should move.
    func time(at date: Date) -> Double {
        still ? 0 : max(0, date.timeIntervalSince(origin) * 1_000)
    }

    /// The intro's clock, 0…`Intro.end` ms.
    func clock(at date: Date) -> Double {
        if let frozenClock { return frozenClock }
        if introDone { return Intro.end }
        guard let introStart else { return 0 }
        return min(Intro.end, max(0, date.timeIntervalSince(introStart) * 1_000))
    }

    /// Reveal-relative clock: negative during the splash.
    func reveal(at date: Date) -> Double {
        clock(at: date) - Intro.splash
    }

    /// Whether anything on screen still changes from frame to frame.
    var animating: Bool {
        !still || (!introDone && frozenClock == nil)
    }
}
