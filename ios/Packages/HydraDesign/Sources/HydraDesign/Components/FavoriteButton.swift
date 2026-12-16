import SwiftUI

/// Android's `HydraFavoriteButton`: an outline heart that plays the transitions.dev "Like button"
/// when tapped. The heart fills red, dips and springs back, and sprays a burst of dots. The pop and
/// burst follow taps, not `favorite`, so a game that loads already favourited stays still.
///
/// `isEnabled` false dims the button but keeps it tappable, so `action` can explain why (sign in,
/// add to library first). Reduce Motion keeps the fill change and drops the pop and burst.
public struct HydraFavoriteButton: View {
    private let favorite: Bool
    private let accessibilityLabel: String
    private let isEnabled: Bool
    private let size: ControlSize
    private let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burst: LikeBurst?
    @State private var pops = 0
    @State private var likes = 0
    @State private var unlikes = 0

    public init(
        favorite: Bool,
        accessibilityLabel: String,
        isEnabled: Bool = true,
        size: ControlSize = .large,
        action: @escaping () -> Void
    ) {
        self.favorite = favorite
        self.accessibilityLabel = accessibilityLabel
        self.isEnabled = isEnabled
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: tap) {
            ZStack {
                Image(systemName: "heart.fill").opacity(favorite ? 1 : 0)
                Image(systemName: "heart")
            }
            .foregroundStyle(favorite ? HydraColors.favorite : HydraColors.muted)
            .animation(HydraMotion.fill, value: favorite)
            .keyframeAnimator(initialValue: 1.0, trigger: pops) { heart, scale in
                heart.scaleEffect(scale)
            } keyframes: { _ in
                // Android's two tweens (30% then 70% of the pop), each on PopEasing, which
                // overshoots: the dip and the release both spring past their targets.
                LinearKeyframe(LikeBurst.popScale, duration: LikeBurst.popDuration * 0.3, timingCurve: HydraMotion.popCurve)
                LinearKeyframe(1, duration: LikeBurst.popDuration * 0.7, timingCurve: HydraMotion.popCurve)
            }
            .accessibilityHidden(true)
        }
        .hydraIconButton(size: size)
        .opacity(isEnabled ? 1 : 0.4)
        // Drawn over the button without clipping, so the dots fly past its edge.
        .overlay {
            if let burst {
                LikeBurstView(burst: burst)
                    .allowsHitTesting(false)
                    .task(id: burst.id) {
                        try? await Task.sleep(for: .seconds(LikeBurst.duration))
                        if self.burst?.id == burst.id { self.burst = nil }
                    }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: likes)
        .sensoryFeedback(.impact(weight: .light), trigger: unlikes)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(favorite ? [.isButton, .isToggle, .isSelected] : [.isButton, .isToggle])
        .accessibilityAction { tap() }
    }

    private func tap() {
        if isEnabled {
            if favorite {
                unlikes += 1
                burst = nil
            } else {
                likes += 1
                if !reduceMotion {
                    var generator = SystemRandomNumberGenerator()
                    burst = LikeBurst(id: (burst?.id ?? 0) + 1, start: .now, particles: LikeBurst.roll(using: &generator))
                    pops += 1
                }
            }
        }
        action()
    }
}

/// One burst: eight dots rolled at tap time, animated from `start`.
struct LikeBurst: Equatable {
    /// One dot: direction scaled by its reach, plus its own timing (ms) and size.
    struct Particle: Equatable, Sendable {
        var x: Double
        var y: Double
        var delay: Double
        var duration: Double
        var endScale: Double
        var size: Double
    }

    /// A dot's look at one instant.
    struct Frame: Equatable {
        var alpha: Double
        var reach: Double
        var scale: Double
    }

    static let count = 8
    static let particleMillis = 600.0
    static let maxDelayMillis = 70.0
    /// Longest delay + slowest dot, in seconds.
    static let duration = (maxDelayMillis + particleMillis * 1.22) / 1000
    /// How far a dot at full reach flies from the heart's centre, in points.
    static let distance: CGFloat = 25
    static let dotSize: CGFloat = 3
    static let popScale = 0.82
    static let popDuration = 0.35

    let id: Int
    let start: Date
    let particles: [Particle]

    /// Eight rays jittered ±16° with random reach, speed, delay and size, so no two bursts match.
    static func roll<G: RandomNumberGenerator>(using generator: inout G) -> [Particle] {
        (0..<count).map { index in
            let angle = (360 / Double(count) * Double(index) + Double.random(in: -16...16, using: &generator)) * .pi / 180
            let reach = 0.68 + Double.random(in: 0..<1, using: &generator) * 0.5
            return Particle(
                x: cos(angle) * reach,
                y: sin(angle) * reach,
                delay: Double.random(in: 0..<1, using: &generator) * maxDelayMillis,
                duration: particleMillis * (0.78 + Double.random(in: 0..<1, using: &generator) * 0.44),
                endScale: 0.35 + Double.random(in: 0..<1, using: &generator) * 0.4,
                size: 0.6 + Double.random(in: 0..<1, using: &generator) * 0.8
            )
        }
    }

    /// Two eased keyframe segments: pop in over the first 20% (to a quarter of the reach), then
    /// fly out and fade. Nil before the dot starts and after it ends.
    static func frame(of particle: Particle, elapsedMillis elapsed: Double) -> Frame? {
        let t = (elapsed - particle.delay) / particle.duration
        guard t > 0, t < 1 else { return nil }
        if t < 0.2 {
            let s = CubicBezierEasing.easeOut(t / 0.2)
            return Frame(alpha: s, reach: 0.25 * s, scale: 0.4 + 0.6 * s)
        }
        let s = CubicBezierEasing.easeOut((t - 0.2) / 0.8)
        return Frame(alpha: 1 - s, reach: 0.25 + 0.75 * s, scale: 1 + (particle.endScale - 1) * s)
    }
}

private struct LikeBurstView: View {
    let burst: LikeBurst

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let elapsed = timeline.date.timeIntervalSince(burst.start) * 1000
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                for particle in burst.particles {
                    guard let frame = LikeBurst.frame(of: particle, elapsedMillis: elapsed) else { continue }
                    let radius = LikeBurst.dotSize / 2 * particle.size * frame.scale
                    let offset = LikeBurst.distance * frame.reach
                    let dot = CGPoint(x: center.x + particle.x * offset, y: center.y + particle.y * offset)
                    var layer = context
                    layer.opacity = frame.alpha
                    layer.fill(
                        Path(ellipseIn: CGRect(x: dot.x - radius, y: dot.y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(HydraColors.favorite)
                    )
                }
            }
        }
        .frame(width: (LikeBurst.distance * 1.2 + LikeBurst.dotSize) * 2, height: (LikeBurst.distance * 1.2 + LikeBurst.dotSize) * 2)
        .accessibilityHidden(true)
    }
}

#Preview("Favorite") {
    @Previewable @State var favorite = false
    VStack(spacing: 24) {
        HydraFavoriteButton(favorite: favorite, accessibilityLabel: "Favorite") { favorite.toggle() }
        HydraFavoriteButton(favorite: true, accessibilityLabel: "Favorite") {}
        HydraFavoriteButton(favorite: false, accessibilityLabel: "Favorite", isEnabled: false) {}
    }
    .hydraPreviewBackground()
}
