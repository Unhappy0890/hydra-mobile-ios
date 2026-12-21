import SwiftUI
import UIKit
import HydraDesign
import HydraModel
import HydraUI

/// Height of the featured hero, status bar and top bar included: it runs under them.
let heroHeight: CGFloat = 480

/// Where the page's scroll stands against the hero. A reference the hero reads, so scrolling
/// redraws the hero and nothing else on Home.
@MainActor @Observable
final class HeroScrollModel {
    var bar = HeroBarState()
}

/// Full-bleed featured game, like the launcher's hero: artwork with a slow camera move, the logo
/// and up to three lines of description. Tapping anywhere on it opens the game. The page's scroll
/// drives the parallax and fades the text as it slides under the top bar.
struct FeaturedHero: View {
    let game: Game
    let scroll: HeroScrollModel
    /// The status bar and top bar over the hero.
    let barHeight: CGFloat
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false
    @State private var clock = HeroClock()
    @State private var tilt = DeviceTilt()

    /// Still under Reduce Motion, and paused off screen and in the background.
    private var active: Bool { !reduceMotion && onScreen && scenePhase == .active }

    var body: some View {
        let scrolled = scroll.bar.scrolled
        Button(action: onOpen) {
            TimelineView(.animation(paused: !active)) { context in
                let progress = HeroCamera.progress(elapsed: clock.elapsed(at: context.date))
                ZStack(alignment: .bottomLeading) {
                    HeroArtwork(url: game.heroUrl ?? game.coverUrl, progress: progress, tilt: tilt.offset)
                        .heroStretch(pull: scroll.bar.pull)
                        // The artwork is gone by the time the hero is under the bar.
                        .heroScrollFade(scrolled: scrolled, fadeDistance: heroHeight - barHeight, parallax: HeroCamera.scrollParallax)
                    LinearGradient(stops: Self.topShade, startPoint: .top, endPoint: .bottom)
                        .heroStretch(pull: scroll.bar.pull)
                    LinearGradient(stops: Self.bottomShade, startPoint: .top, endPoint: .bottom)
                    caption(progress: progress)
                        .opacity(1 - scroll.bar.pulled)
                        .opacity(1 - min(max((scrolled - Self.captionFadeStart) / Self.captionFadeLength, 0), 1))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: heroHeight)
            .heroClipped()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "View game", bundle: #bundle))
        .onAppear { onScreen = true }
        .onDisappear {
            onScreen = false
            // Also when the hero is going away for good, which may not get to the `onChange` below.
            tilt.stop()
        }
        .onChange(of: active, initial: true) { _, active in
            clock.setRunning(active)
            if active { tilt.start() } else { tilt.stop() }
        }
    }

    private func caption(progress: Double) -> some View {
        let offset = HeroCamera.logoOffset(progress: progress, tilt: tilt.offset)
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if let logo = game.logoUrl {
                    RemoteImage(logo, accessibilityLabel: game.title, contentMode: .fit, alignment: .bottomLeading, placeholderColor: .clear)
                        .frame(width: 264, height: 92)
                } else {
                    Text(game.title)
                        .font(HydraFont.headline)
                        .tracking(HydraFont.Tracking.headline)
                        .foregroundStyle(HydraColors.muted)
                }
            }
            .offset(x: offset.width, y: offset.height)
            .accessibilityAddTraits(.isHeader)

            let caption = featuredCaption(game)
            if !caption.isEmpty {
                Text(caption)
                    .font(HydraFont.bodyLarge.weight(.regular))
                    .lineSpacing(4)
                    .foregroundStyle(HydraColors.body)
                    .lineLimit(3)
                    .padding(.top, 18)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    /// Dark at the top for the bar. Apart from `bottomShade` so a pull down keeps it at the top.
    private static let topShade: [Gradient.Stop] = [
        .init(color: HydraColors.background.opacity(0.72), location: 0),
        .init(color: .clear, location: 0.24),
    ]
    /// Clear over the artwork, then into the page.
    private static let bottomShade: [Gradient.Stop] = [
        .init(color: .clear, location: 0.4),
        .init(color: HydraColors.background.opacity(0.7), location: 0.58),
        .init(color: HydraColors.background.opacity(0.94), location: 0.8),
        .init(color: HydraColors.background, location: 1),
    ]

    private static let captionFadeStart: CGFloat = 160
    private static let captionFadeLength: CGFloat = 260
}

/// The artwork at its own width (far wider than the screen), moved by the camera and the phone's tilt.
private struct HeroArtwork: View {
    let url: String?
    let progress: Double
    let tilt: CGPoint

    @State private var image: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let aspect = image.map { $0.size.height > 0 ? $0.size.width / $0.size.height : HeroCamera.fallbackAspect } ?? HeroCamera.fallbackAspect
            let imageWidth = height * aspect
            let camera = HeroCamera.artwork(progress: progress, tilt: tilt, viewportWidth: proxy.size.width, imageWidth: imageWidth)
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .transition(.opacity)
                }
            }
            .frame(width: imageWidth, height: height)
            .scaleEffect(camera.scale)
            .rotation3DEffect(.degrees(camera.rotationY), axis: (x: 0, y: 1, z: 0))
            .offset(x: camera.translationX, y: camera.translationY)
            .frame(width: proxy.size.width, height: height)
        }
        .background(HydraColors.surfaceLow)
        .accessibilityHidden(true)
        .task(id: url) { await load() }
    }

    private func load() async {
        // Not every game has the 2× artwork; fall back to the one the API sent.
        var requests: [RemoteImageRequest] = []
        for candidate in [highResHero(url), url] {
            if let request = RemoteImageRequest(candidate), !requests.contains(request) { requests.append(request) }
        }
        let loader = RemoteImageLoader.shared
        if let cached = requests.lazy.compactMap({ loader.cachedImage(for: $0) }).first {
            image = cached
            return
        }
        image = nil
        let loaded = await loader.firstImage(from: requests)
        guard !Task.isCancelled else { return }
        withAnimation(HydraMotion.animation(HydraMotion.fade, reduceMotion: reduceMotion)) { image = loaded }
    }
}

/// The hero's camera move: one leg zooms in on the middle of the artwork while swinging slightly;
/// the next leg eases back. It runs on its own, like a screensaver.
enum HeroCamera {
    static let legSeconds: TimeInterval = 120
    static let easing = CubicBezierEasing(0.42, 0, 0.58, 1)

    /// Artwork point held at the centre of the screen, 0 = left edge, 1 = right edge: its middle.
    static let focus: CGFloat = 0.5
    static let scaleStart = 1.08
    static let scaleEnd = 1.16
    static let swingDegrees = 2.5
    static let rise: CGFloat = 12

    /// The artwork scrolls at under half the page's speed, so it sinks behind the content.
    static let scrollParallax: CGFloat = 0.45

    // Tilting the phone shifts the artwork against the tilt and the logo slightly with it.
    static let artworkTiltX: CGFloat = 14
    static let artworkTiltY: CGFloat = 10
    static let logoTiltX: CGFloat = 5
    static let logoTiltY: CGFloat = 4
    static let logoDrift: CGFloat = 4

    /// Steam's library hero is 1920×620; used until the real artwork reports its size.
    static let fallbackAspect: CGFloat = 1920 / 620

    /// 0…1 along the camera path, eased there and back.
    static func progress(elapsed: TimeInterval) -> Double {
        let position = max(elapsed, 0).truncatingRemainder(dividingBy: 2 * legSeconds) / legSeconds
        return easing(position <= 1 ? position : 2 - position)
    }

    struct Artwork: Equatable {
        var scale: CGFloat
        var rotationY: Double
        var translationX: CGFloat
        var translationY: CGFloat
    }

    /// Where the artwork sits for `progress` and `tilt`, centred in a viewport `viewportWidth` wide.
    static func artwork(progress: Double, tilt: CGPoint, viewportWidth: CGFloat, imageWidth: CGFloat) -> Artwork {
        guard imageWidth > 0 else { return Artwork(scale: 1, rotationY: 0, translationX: 0, translationY: 0) }
        let p = CGFloat(progress)
        // Narrow artwork is scaled up until it still covers the screen with room to tilt.
        let scale = max(lerp(scaleStart, scaleEnd, p), (viewportWidth + artworkTiltX * 2) / imageWidth)
        let halfVisible = min((viewportWidth / 2 + artworkTiltX) / (imageWidth * scale), 0.5)
        let focus = min(max(Self.focus, halfVisible), 1 - halfVisible)
        return Artwork(
            scale: scale,
            rotationY: Double(lerp(-swingDegrees, swingDegrees, p)),
            translationX: -(focus - 0.5) * imageWidth * scale - tilt.x * artworkTiltX,
            translationY: -lerp(0, rise, p) - tilt.y * artworkTiltY
        )
    }

    /// The logo drifts with the camera and leans slightly with the tilt.
    static func logoOffset(progress: Double, tilt: CGPoint) -> CGSize {
        CGSize(
            width: lerp(-logoDrift, logoDrift, CGFloat(progress)) + tilt.x * logoTiltX,
            height: tilt.y * logoTiltY
        )
    }

    private static func lerp(_ start: CGFloat, _ end: CGFloat, _ fraction: CGFloat) -> CGFloat {
        start + (end - start) * fraction
    }
}

/// The camera's clock: it only runs while the hero moves, so it picks up where it paused.
struct HeroClock: Equatable {
    private var accumulated: TimeInterval = 0
    private var runningSince: Date?

    mutating func setRunning(_ running: Bool, at now: Date = .now) {
        if running {
            if runningSince == nil { runningSince = now }
        } else if let since = runningSince {
            accumulated += now.timeIntervalSince(since)
            runningSince = nil
        }
    }

    func elapsed(at date: Date) -> TimeInterval {
        accumulated + (runningSince.map { max(date.timeIntervalSince($0), 0) } ?? 0)
    }
}

/// `/catalogue/featured` sends a description; without one, developer and first genre.
func featuredCaption(_ game: Game) -> String {
    if let description = game.description, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return description
    }
    return [game.developer, game.genres.first].compactMap { $0 }.joined(separator: " · ")
}

/// Steam keeps a 2× library hero beside the 1× one the API returns; the tall crop needs it to stay sharp.
func highResHero(_ url: String?) -> String? {
    guard let url else { return nil }
    let hero = "library_hero.jpg"
    guard url.hasSuffix("/" + hero) else { return url }
    return String(url.dropLast(hero.count)) + "library_hero_2x.jpg"
}

/// Where the hero goes while `/catalogue/featured` loads.
struct FeaturedHeroPlaceholder: View {
    let scroll: HeroScrollModel

    var body: some View {
        LinearGradient(colors: [HydraColors.surfaceLow, HydraColors.background], startPoint: .top, endPoint: .bottom)
            .frame(maxWidth: .infinity)
            .frame(height: heroHeight)
            .heroStretch(pull: scroll.bar.pull)
            .accessibilityHidden(true)
    }
}
