import SwiftUI
import HydraDesign
import HydraModel

private let splashLogoSize = CGSize(width: 132, height: 117.6) // 132 × 49/55

/// One cover pulled into the logo: its direction, start delay and tilt.
private struct Warp {
    let angle: Double, delay: Double, tilt: Double
}

private let warps = [
    Warp(angle: 0, delay: 0, tilt: -6), Warp(angle: 30, delay: 180, tilt: 4), Warp(angle: 60, delay: 60, tilt: -3),
    Warp(angle: 90, delay: 300, tilt: 7), Warp(angle: 120, delay: 120, tilt: -5), Warp(angle: 150, delay: 360, tilt: 3),
    Warp(angle: 180, delay: 20, tilt: 6), Warp(angle: 210, delay: 240, tilt: -4), Warp(angle: 240, delay: 100, tilt: 5),
    Warp(angle: 270, delay: 330, tilt: -7), Warp(angle: 300, delay: 150, tilt: 2), Warp(angle: 330, delay: 270, tilt: -2),
]

/// First-entrance splash and its hand-off to step 1, drawn over the onboarding pager.
/// Splash: covers warp into the centre while the Hydra mark traces itself, then two
/// shockwaves. Reveal: the black fades out and the mark flies into step 1's tile,
/// whose bounds come from `tileBounds` (the overlay's own coordinates).
struct IntroOverlay: View {
    let clock: Double
    let games: [Game]
    let tileBounds: CGRect?

    var body: some View {
        let splashing = clock < Intro.splash
        ZStack {
            HydraColors.surfaceLowest
                .opacity(1 - eased(clock - Intro.splash, 200, 600, Ease.standard))
            Bloom(clock: clock)
            if splashing {
                ForEach(warps.indices, id: \.self) { index in
                    if !games.isEmpty {
                        WarpCover(url: games[index % games.count].thumbnailUrl, warp: warps[index], clock: clock)
                    }
                }
                Shockwave(clock: clock, start: 1_350, duration: 1_000, color: HydraMark.glowColor, width: 2)
                Shockwave(clock: clock, start: 1_550, duration: 1_200, color: HydraColors.brandTeal, width: 1)
                TracedLogo(clock: clock)
            } else {
                FlyingLogo(clock: clock, tileBounds: tileBounds)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Bloom: View {
    let clock: Double

    var body: some View {
        let p = progress(clock, 1_100, 1_200)
        let grow = p < 0.45 ? Ease.out(p / 0.45) : 1
        let settle = Ease.out(progress(p, 0.45, 0.55))
        let splashOpacity = p < 0.45 ? grow : lerp(1, 0.35, settle)
        let revealFade = 1 - eased(clock - Intro.splash, 0, 600, Ease.standard)
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: HydraMark.glowColor.opacity(0x47 / 255), location: 0),
                        .init(color: HydraColors.brandBlue.opacity(0x1F / 255), location: 0.38),
                        .init(color: HydraColors.brandBlue.opacity(0), location: 0.7),
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: 210
                )
            )
            .frame(width: 420, height: 420)
            .scaleEffect(lerp(0.4, 1, Ease.out(p)))
            .opacity(splashOpacity * revealFade)
    }
}

private struct WarpCover: View {
    let url: String
    let warp: Warp
    let clock: Double

    var body: some View {
        let p = progress(clock, warp.delay, 1_050)
        let e = Ease.warp(p)
        let radius = lerp(330, 0, e)
        let angle = warp.angle * .pi / 180
        let opacity: Double = if p <= 0 || p >= 1 {
            0
        } else if p < 0.18 {
            0.95 * Ease.warp(p / 0.18)
        } else {
            lerp(0.95, 0, Ease.warp((p - 0.18) / 0.82))
        }
        // No placeholder: a cover that hasn't loaded yet simply isn't part of the warp.
        RemoteImage(url, fadeIn: false) {
            Color.clear
        } failure: {
            EmptyView()
        }
        .frame(width: 96, height: 144)
        .clipShape(.hydraRounded(HydraRadius.medium))
        .rotationEffect(.degrees(warp.tilt))
        .scaleEffect(lerp(1.25, 0.06, e))
        .offset(x: radius * cos(angle), y: radius * sin(angle))
        .opacity(opacity)
    }
}

private struct Shockwave: View {
    let clock: Double
    let start: Double
    let duration: Double
    let color: Color
    let width: CGFloat

    var body: some View {
        let p = progress(clock, start, duration)
        if p > 0, p < 1 {
            let e = Ease.pop(p)
            let opacity = p < 0.1 ? 0.9 * Ease.pop(p / 0.1) : lerp(0.9, 0, Ease.pop((p - 0.1) / 0.9))
            // A 160-point ring whose stroke grows with it, as Android scales both radius and width.
            Circle()
                .stroke(color, lineWidth: width)
                .frame(width: 160 - width, height: 160 - width)
                .scaleEffect(lerp(0.5, 3.4, e))
                .opacity(opacity)
        }
    }
}

private struct TracedLogo: View {
    let clock: Double

    var body: some View {
        ZStack {
            // The design's drop-shadow glow.
            Canvas { context, size in
                HydraMark.drawTraceFill(in: context, bounds: CGRect(origin: .zero, size: size), time: clock, color: HydraMark.glowColor)
            }
            .blur(radius: glowBlur)
            .opacity(0.45)
            Canvas { context, size in
                HydraMark.drawTrace(in: context, bounds: CGRect(origin: .zero, size: size), time: clock)
            }
        }
        .frame(width: splashLogoSize.width, height: splashLogoSize.height)
    }
}

/// Android blurs with a 10 dp radius; Core Image's Gaussian takes a standard deviation, about
/// 0.58 × radius + 0.5 for the same look.
private let glowBlur: CGFloat = 6.3

/// The mark leaves the splash and lands exactly on the tile's logo, then hides so only one is ever visible.
private struct FlyingLogo: View {
    let clock: Double
    let tileBounds: CGRect?

    var body: some View {
        let r = clock - Intro.splash
        GeometryReader { proxy in
            if r < Intro.landing, let target = tileBounds {
                let size = proxy.size
                let start = CGRect(
                    x: (size.width - splashLogoSize.width) / 2,
                    y: (size.height - splashLogoSize.height) / 2,
                    width: splashLogoSize.width,
                    height: splashLogoSize.height
                )
                let e = Ease.flight(progress(r, 0, Intro.landing))
                let bounds = CGRect(
                    x: lerp(start.minX, target.minX, e),
                    y: lerp(start.minY, target.minY, e),
                    width: lerp(start.width, target.width, e),
                    height: lerp(start.height, target.height, e)
                )
                let glow = 1 - eased(r, 0, Intro.landing, Ease.in)
                ZStack {
                    Canvas { context, _ in
                        HydraMark.draw(in: context, bounds: bounds, color: HydraMark.glowColor, opacity: 0.45 * glow)
                    }
                    .blur(radius: glowBlur)
                    Canvas { context, _ in
                        HydraMark.draw(in: context, bounds: bounds)
                    }
                }
            }
        }
    }
}
