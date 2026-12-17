import SwiftUI
import HydraDesign
import HydraModel

// The art of every step is laid out on the design's 412-point-wide phone and scaled to the
// screen as one picture, so its type is sized in fixed points like the rest of it. It's
// decorative: VoiceOver skips it.

enum ArtCanvas {
    static let width: CGFloat = 412
    static let height: CGFloat = 620
    /// The design phone's height, for the scale.
    static let designHeight: CGFloat = 915

    /// Android's `min(maxWidth / ArtWidth, maxHeight / 915.dp).coerceIn(0.7f, 1.2f)`.
    static func scale(for size: CGSize) -> CGFloat {
        min(max(min(size.width / width, size.height / designHeight), 0.7), 1.2)
    }
}

private let cardBorder = Color.white.opacity(0.1)
/// Android's `0xF01C1C1C`: `surfaceLow` at 94%.
private let chipFill = HydraColors.surfaceLow.opacity(0xF0 / 255)

extension View {
    /// Places a `width`×`height` box centred on (`x`, `y`) of the art (Android's `centeredAt`).
    fileprivate func centered(at x: CGFloat, _ y: CGFloat, width: CGFloat, height: CGFloat) -> some View {
        frame(width: width, height: height).offset(x: x - width / 2, y: y - height / 2)
    }

    /// Compose's `shadowElevation`, roughly: a soft drop shadow that grows with the elevation.
    fileprivate func elevation(_ points: CGFloat) -> some View {
        shadow(color: .black.opacity(0.45), radius: points * 0.6, x: 0, y: points * 0.4)
    }
}

extension Array where Element == Game {
    /// The cover at `index`, wrapping around a short list; nil when there are no games.
    func cover(_ index: Int) -> String? {
        isEmpty ? nil : self[index % count].thumbnailUrl
    }

    func game(at index: Int) -> Game? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Ambient light

/// Soft white light over the black, fading to solid background behind the text.
/// Each step places its light differently; it drifts slowly.
struct AmbientGlow: View {
    let page: Int
    let time: Double

    private struct Light {
        let x: Double, y: Double
        let stops: [(Double, Double)]
    }

    var body: some View {
        let (half, phase): (Double, Double) = switch page {
        case 0: (22_000, 0)
        case 1: (24_000, 8_000)
        default: (26_000, 14_000)
        }
        let f = pingPong(time, halfPeriod: half, phase: phase)
        let (mid, solid): (Double, Double) = page == 2 ? (0.55, 0.86) : (0.48, 0.82)
        ZStack {
            Canvas { context, size in
                for light in lights {
                    let center = CGPoint(x: size.width * light.x, y: size.height * light.y)
                    // CSS radial-gradient default: the radius reaches the farthest corner.
                    let radius = max(
                        max(hypot(center.x, center.y), hypot(size.width - center.x, center.y)),
                        max(hypot(center.x, size.height - center.y), hypot(size.width - center.x, size.height - center.y))
                    )
                    let gradient = Gradient(stops: light.stops.map { location, opacity in
                        .init(color: HydraColors.muted.opacity(opacity), location: location)
                    })
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(gradient, center: center, startRadius: 0, endRadius: radius)
                    )
                }
            }
            .scaleEffect(lerp(1, 1.08, f))
            .offset(x: lerp(-14, 16, f), y: lerp(6, -18, f))

            LinearGradient(
                stops: [
                    .init(color: HydraColors.background.opacity(0.1), location: 0),
                    .init(color: HydraColors.background.opacity(0.35), location: mid),
                    .init(color: HydraColors.background, location: solid),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var lights: [Light] {
        switch page {
        case 0: [
            Light(x: 0.5, y: 0.36, stops: [(0, 0.11), (0.32, 0.04), (0.62, 0)]),
            Light(x: 0.1, y: 0, stops: [(0, 0.07), (0.45, 0)]),
        ]
        case 1: [
            Light(x: 0.5, y: 0.38, stops: [(0, 0.10), (0.30, 0.035), (0.60, 0)]),
            Light(x: 0.92, y: 0.04, stops: [(0, 0.07), (0.45, 0)]),
        ]
        default: [
            Light(x: 0.5, y: 0.30, stops: [(0, 0.10), (0.34, 0.035), (0.64, 0)]),
        ]
        }
    }
}

// MARK: - Step 1: library orbit

private struct OrbitCard {
    let angle: Double, tilt: Double, period: Double, phase: Double, burstDelay: Double
}

private let innerOrbit = [
    OrbitCard(angle: 90, tilt: 4, period: 5_500, phase: -1_200, burstDelay: 300),
    OrbitCard(angle: 210, tilt: -5, period: 6_200, phase: -3_400, burstDelay: 380),
    OrbitCard(angle: 330, tilt: 6, period: 5_800, phase: -2_100, burstDelay: 340),
]

private let outerOrbit = [
    OrbitCard(angle: -90, tilt: -6, period: 6_500, phase: -600, burstDelay: 420),
    OrbitCard(angle: -18, tilt: 5, period: 7_000, phase: -2_400, burstDelay: 500),
    OrbitCard(angle: 54, tilt: -4, period: 6_000, phase: -4_100, burstDelay: 460),
    OrbitCard(angle: 126, tilt: 7, period: 7_400, phase: -1_500, burstDelay: 540),
    OrbitCard(angle: 198, tilt: -8, period: 6_800, phase: -3_000, burstDelay: 580),
]

private let orbitX: CGFloat = 206
private let orbitY: CGFloat = 330

/// The tile's logo: 50 points wide at the mark's 55:49 ratio.
let tileLogoSize = CGSize(width: 50, height: 44.545)

/// Step 1: the Hydra tile with the library's covers circling it on two counter-rotating
/// rings. `reveal` is the reveal clock (ms); on first entrance everything bursts out of the
/// centre as the splash logo lands on the tile.
struct LibraryArt: View {
    let games: [Game]
    let time: Double
    let reveal: Double
    let showTileLogo: Bool
    /// Where the tile's logo is, in the `onboarding` coordinate space (the flying logo's target).
    let onTileLogoPlaced: (CGRect) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            OrbitRing(diameter: 380, opacity: 0.06, reveal: reveal, start: 300, duration: 900)
            OrbitRing(diameter: 236, opacity: 0.08, reveal: reveal, start: 200, duration: 800)
            TilePulse(color: HydraColors.brandTeal.opacity(0.7), phase: 0, time: time, reveal: reveal)
            TilePulse(color: HydraColors.brandBlue.opacity(0.7), phase: 1_600, time: time, reveal: reveal)

            let pop = eased(reveal, 300, 400, Ease.pop)
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(HydraColors.surfaceLow)
                .strokeBorder(cardBorder, lineWidth: 1)
                .elevation(16)
                .scaleEffect(lerp(0.6, 1, pop))
                .opacity(pop)
                .centered(at: orbitX, orbitY, width: 96, height: 96)

            // A sibling of the tile, not a child, so its bounds don't move with the tile's pop.
            Canvas { context, size in
                if showTileLogo { HydraMark.draw(in: context, bounds: CGRect(origin: .zero, size: size)) }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(OnboardingSpace.name)) } action: { onTileLogoPlaced($0) }
            .centered(at: orbitX, orbitY, width: tileLogoSize.width, height: tileLogoSize.height)

            ForEach(innerOrbit.indices, id: \.self) { index in
                OrbitCover(
                    url: games.cover(12 + index), card: innerOrbit[index], radius: 118,
                    size: CGSize(width: 62, height: 93), corner: 6, opacity: 0.9,
                    spin: -time / 95_000 * 360, burstDuration: 900, time: time, reveal: reveal
                )
            }
            ForEach(outerOrbit.indices, id: \.self) { index in
                OrbitCover(
                    url: games.cover(15 + index), card: outerOrbit[index], radius: 190,
                    size: CGSize(width: 84, height: 126), corner: 8, opacity: 1,
                    spin: time / 140_000 * 360, burstDuration: 1_000, time: time, reveal: reveal
                )
            }
        }
        .frame(width: ArtCanvas.width, height: ArtCanvas.height, alignment: .topLeading)
    }
}

private struct OrbitRing: View {
    let diameter: CGFloat
    let opacity: Double
    let reveal: Double
    let start: Double
    let duration: Double

    var body: some View {
        let e = eased(reveal, start, duration, Ease.expoOut)
        Circle()
            .strokeBorder(Color.white.opacity(opacity), lineWidth: 1)
            .scaleEffect(lerp(0.6, 1, e))
            .opacity(e)
            .centered(at: orbitX, orbitY, width: diameter, height: diameter)
    }
}

private struct TilePulse: View {
    let color: Color
    let phase: Double
    let time: Double
    let reveal: Double

    var body: some View {
        let cycle = Ease.out(fractionalPart((time + phase) / 3_200))
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(color, lineWidth: 1)
            .scaleEffect(lerp(1, 1.6, cycle))
            // Only once the tile has popped in.
            .opacity(lerp(0.5, 0, cycle) * eased(reveal, 1_000, 400, Ease.standard))
            .centered(at: orbitX, orbitY, width: 96, height: 96)
    }
}

private struct OrbitCover: View {
    let url: String?
    let card: OrbitCard
    let radius: CGFloat
    let size: CGSize
    let corner: CGFloat
    let opacity: Double
    /// Degrees the ring has turned.
    let spin: Double
    let burstDuration: Double
    let time: Double
    let reveal: Double

    var body: some View {
        let e = eased(reveal, card.burstDelay, burstDuration, Ease.expoOut)
        let angle = (card.angle + spin) * .pi / 180
        let r = radius * e
        Cover(url: url, corner: corner)
            .elevation(14)
            .rotationEffect(.degrees(card.tilt))
            .scaleEffect(lerp(0.1, 1, e))
            .offset(x: r * cos(angle), y: r * sin(angle) + bob(time, period: card.period, phase: card.phase, amplitude: 12))
            .opacity(e * opacity)
            .centered(at: orbitX, orbitY, width: size.width, height: size.height)
    }
}

// MARK: - Step 2: friends and progress

/// Step 2: three fanned covers with friend and achievement cards floating over them.
struct FriendsArt: View {
    let games: [Game]
    let time: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            FanCover(url: games.cover(2), x: 98, y: 350, size: CGSize(width: 128, height: 192), tilt: -11, opacity: 0.85, period: 7_000, phase: -2_000, time: time)
            FanCover(url: games.cover(3), x: 314, y: 350, size: CGSize(width: 128, height: 192), tilt: 11, opacity: 0.85, period: 6_400, phase: -4_000, time: time)
            // The front cover is the largest on screen: use the sharper 2× art.
            FanCover(url: games.game(at: 1)?.coverUrl, x: 206, y: 330, size: CGSize(width: 152, height: 228), tilt: 0, opacity: 1, period: 6_000, phase: -800, time: time, elevation: 28)

            FriendChip(name: "Mariana", avatarColor: Self.marianaColor, session: "1h 12m", game: games.game(at: 1), size: CGSize(width: 224, height: 60), avatarSize: 36)
                .floating(x: 16, y: 160, period: 5_600, phase: -1_400, time: time)
            AchievementChip(game: games.game(at: 0))
                .floating(x: 184, y: 418, period: 6_600, phase: -3_200, time: time)
            FriendChip(name: "kaique", avatarColor: Self.kaiqueColor, session: "24m", game: games.game(at: 4), size: CGSize(width: 196, height: 56), avatarSize: 32)
                .floating(x: 28, y: 528, period: 7_200, phase: -5_000, time: time)
        }
        .frame(width: ArtCanvas.width, height: ArtCanvas.height, alignment: .topLeading)
    }

    /// The two sample friends' avatar tiles, as in the design.
    private static let marianaColor = Color(hex: 0xC084FC)
    private static let kaiqueColor = Color(hex: 0x2DD4BF)
}

private struct FanCover: View {
    let url: String?
    let x: CGFloat
    let y: CGFloat
    let size: CGSize
    let tilt: Double
    let opacity: Double
    let period: Double
    let phase: Double
    let time: Double
    var elevation: CGFloat = 18

    var body: some View {
        Cover(url: url, corner: 8)
            .elevation(elevation)
            .rotationEffect(.degrees(tilt))
            .offset(y: bob(time, period: period, phase: phase, amplitude: 12))
            .opacity(opacity)
            .centered(at: x, y, width: size.width, height: size.height)
    }
}

extension View {
    /// Android's `Floating`: placed at (`x`, `y`) of the art, bobbing.
    fileprivate func floating(x: CGFloat, y: CGFloat, period: Double, phase: Double, time: Double) -> some View {
        fixedSize().offset(x: x, y: y + bob(time, period: period, phase: phase, amplitude: 12))
    }

    fileprivate func chipSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return background(chipFill, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(cardBorder, lineWidth: 1))
            .elevation(12)
    }
}

private struct FriendChip: View {
    let name: String
    let avatarColor: Color
    let session: String
    let game: Game?
    let size: CGSize
    let avatarSize: CGFloat

    var body: some View {
        HStack(spacing: 10) {
            Avatar(name: name, background: avatarColor, size: avatarSize)
                .overlay(alignment: .bottomTrailing) {
                    PresenceOrb(online: true, ringColor: HydraColors.surfaceLow).offset(x: 4, y: 4)
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(HydraColors.muted)
                    Text(session)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(HydraColors.successText)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(HydraColors.success.opacity(0.18), in: .rect(cornerRadius: 9))
                }
                if let game {
                    HStack(spacing: 6) {
                        RemoteImage(game.thumbnailUrl, alignment: .top)
                            .frame(width: 14, height: 14)
                            .clipShape(.rect(cornerRadius: 2))
                        Text(game.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(HydraColors.body)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(width: size.width, height: size.height)
        .chipSurface()
    }
}

private struct AchievementChip: View {
    let game: Game?

    var body: some View {
        HStack(spacing: 10) {
            HydraIconImage(.trophy)
                .font(.system(size: 17))
                .foregroundStyle(HydraColors.muted)
                .frame(width: 36, height: 36)
                .background(HydraColors.surfaceHighest, in: .rect(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("Achievement unlocked")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(HydraColors.muted)
                    // SF runs a little wider than Noto Sans; the design keeps this on one line.
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if let game {
                    Text(game.title)
                        .font(.system(size: 12))
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
                Capsule()
                    .fill(Color.white.opacity(0.1))
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(HydraColors.muted).frame(width: proxy.size.width * 0.81)
                        }
                    }
                    .padding(.top, 3)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 212, alignment: .leading)
        .chipSurface()
    }
}

// MARK: - Step 3: covers marquee

private let marqueeCover = CGSize(width: 88, height: 132)
private let marqueeGap: CGFloat = 14
private let marqueeRowLength = 7

/// Step 3: three tilted rows of covers drifting in alternate directions, fading out at both ends.
struct CoversMarquee: View {
    let games: [Game]
    let time: Double

    var body: some View {
        let rows = (0..<3).map { row in
            let slice = (0..<marqueeRowLength).map { games.cover(row * marqueeRowLength + $0) }
            return row == 1 ? Array(slice.reversed()) : slice
        }
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: marqueeGap) {
                MarqueeRow(covers: rows[0], period: 70_000, reverse: false, time: time)
                MarqueeRow(covers: rows[1], period: 84_000, reverse: true, time: time)
                MarqueeRow(covers: rows[2], period: 76_000, reverse: false, time: time)
            }
            // Android: `offset(-110, 70).requiredWidth(632)` inside the 412 box, which centres the
            // 632-wide column first (-110) and then shifts it (-110 more), then tilts it about its centre.
            .frame(width: 632, alignment: .leading)
            .rotationEffect(.degrees(-8))
            .offset(x: (ArtCanvas.width - 632) / 2 - 110, y: 70)
        }
        .frame(width: ArtCanvas.width, height: 600, alignment: .topLeading)
        .clipped()
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.2),
                    .init(color: .black, location: 0.68),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: ArtCanvas.width, height: ArtCanvas.height, alignment: .topLeading)
    }
}

private struct MarqueeRow: View {
    let covers: [String?]
    let period: Double
    let reverse: Bool
    let time: Double

    var body: some View {
        // One loop = one copy of the row, so the doubled row wraps seamlessly.
        let loop = (marqueeCover.width + marqueeGap) * CGFloat(covers.count)
        let f = fractionalPart(time / period)
        HStack(spacing: marqueeGap) {
            ForEach(Array((covers + covers).enumerated()), id: \.offset) { _, url in
                Cover(url: url, corner: 8).frame(width: marqueeCover.width, height: marqueeCover.height)
            }
        }
        .fixedSize()
        .offset(x: -loop * (reverse ? 1 - f : f))
    }
}

// MARK: - Cover

/// A cover on the art: `surfaceLow` until it loads, with the cards' faint border.
struct Cover: View {
    let url: String?
    let corner: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        RemoteImage(url)
            .clipShape(shape)
            .overlay(shape.strokeBorder(cardBorder, lineWidth: 1))
    }
}
