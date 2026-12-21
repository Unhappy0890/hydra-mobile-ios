import SwiftUI
import HydraDesign

private let hopMilliseconds = 700.0
private let squintShare = 500.0 / hopMilliseconds
private let blinkMilliseconds = 4_800.0
private let barScale = 0.3
private let companionSize = CGSize(width: 120, height: 110)

private let hopLift = Track(Ease.stage, (0, 0), (0.3, -14), (0.55, 0), (0.75, -3), (1, 0))
private let hopWidth = Track(Ease.stage, (0, 1), (0.3, 1.04), (0.55, 1.06), (0.75, 1))
private let hopHeight = Track(Ease.stage, (0, 1), (0.3, 0.96), (0.55, 0.92), (0.75, 1))
private let squintTrack = Track(Ease.out, (0, 1), (0.25, 0.25), (0.55, 0.25), (1, 1))
private let blinkTrack = Track(Ease.inOut, (0, 1), (0.93, 1), (0.955, 0.08), (1, 1))
private let doubleBlink = Track(Ease.inOut, (0, 1), (0.48, 1), (0.53, 0.08), (0.58, 1), (0.66, 1), (0.71, 0.08), (0.76, 1))
private let glanceX = Track(Ease.inOut, (0, 0), (0.18, 0), (0.28, -1.8), (0.46, -1.8), (0.56, 1.8), (0.74, 1.8), (0.84, 0))
private let glanceY = Track(Ease.inOut, (0, 0), (0.18, 0), (0.28, 0.4), (0.74, 0.4), (0.84, 0))

struct Companion: View {
    let step: Int
    let clock: StageClock
    let splashY: Double
    let barY: Double
    @State private var hopStart: Double?

    private var gaze: Double {
        switch step {
        case 0: 0
        case 1: 1.3
        case 2: 1.6
        default: 1.5
        }
    }

    var body: some View {
        let docked = step == 0 ? 0.0 : 1.0
        let time = clock.time
        let entrance = eased(time, 100, 900, Ease.stage)
        let hop = hopStart.map { progress(time, $0, hopMilliseconds) } ?? 1
        CompanionMark(
            gaze: gaze,
            blink: time < Splash.end
                ? doubleBlink.at(progress(time, 1_500, 1_600))
                : blinkTrack.at(((time - Splash.end) / blinkMilliseconds).truncatingRemainder(dividingBy: 1)),
            glance: CGPoint(x: glanceX.at(progress(time, 900, 2_200)), y: glanceY.at(progress(time, 900, 2_200))),
            squint: squintTrack.at(min(hop / squintShare, 1))
        )
        .animation(.stage(600), value: gaze)
        .background {
            RadialGradient(colors: [.white.opacity(0.1), .clear], center: .center, startRadius: 0, endRadius: companionSize.width * 0.75)
                .frame(width: companionSize.width * 1.5, height: companionSize.width * 1.5)
                .opacity(docked)
        }
        .scaleEffect(x: lerp(0.86, 1, entrance) * hopWidth.at(hop), y: lerp(0.86, 1, entrance) * hopHeight.at(hop))
        .offset(y: lerp(14, 0, entrance) + hopLift.at(hop))
        .opacity(entrance)
        .scaleEffect(lerp(1, barScale, docked))
        .offset(y: lerp(splashY, barY, docked) - companionSize.height / 2)
        .animation(.stage(1_000), value: docked)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: step) {
            hopStart = clock.time
        }
    }
}

private struct CompanionMark: View, Animatable {
    var gaze: Double
    let blink: Double
    let glance: CGPoint
    let squint: Double

    nonisolated var animatableData: Double {
        get { gaze }
        set { gaze = newValue }
    }

    var body: some View {
        Canvas { context, size in
            HydraMark.draw(
                in: context,
                size: size,
                color: HydraColors.muted,
                eyeColor: HydraColors.surfaceLowest,
                look: CGPoint(x: glance.x, y: glance.y + gaze),
                squint: squint,
                blink: blink
            )
        }
        .frame(width: companionSize.width, height: companionSize.height)
    }
}

struct SplashWord: View {
    let step: Int
    let clock: StageClock
    let top: Double
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 30

    var body: some View {
        let rise = eased(clock.time, 1_900, 1_000, Ease.stage)
        let hydra = Text("Hydra", bundle: #bundle).foregroundStyle(HydraColors.muted)
        let companion = Text("Companion", bundle: #bundle).fontWeight(.light).foregroundStyle(HydraColors.placeholder)
        Text("\(hydra) \(companion)")
            .font(.system(size: size, weight: .bold))
            .tracking(-0.02 * size)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .blur(radius: lerp(17, 0, rise) / 2)
            .opacity(rise)
            .offset(y: top + lerp(14, 0, rise))
            .opacity(step == 0 ? 1 : 0)
            .animation(.standard(500), value: step)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
            .accessibilityHidden(step != 0)
    }
}
