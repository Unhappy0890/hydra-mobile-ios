import ImageIO
import SwiftUI
import HydraDesign

/// What the classics bookmark and strip share: the desktop's five bands and how they draw in.
enum ClassicsBands {
    static let colors: [Color] = [0xF8C802, 0xFC5812, 0xFB0026, 0xC80078, 0x7300A4].map { Color(hex: $0) }
    static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.33, y: 1), endControlPoint: UnitPoint(x: 0.68, y: 1))
    /// Each band starts this long after the one before it.
    static let stagger = 0.12
    /// How long one band takes to draw in.
    static let duration = 0.32
    static var revealSeconds: Double { stagger * Double(colors.count - 1) + duration }

    /// The desktop's `inset 0 -1px 1px rgba(255,255,255,0.25)` along each band's inner edge.
    static let highlightWidth: CGFloat = 1.5
    static let highlight = Color.white.opacity(0.25)

    /// How long the tv-effect strip is along a band. The clip is the video's middle 488x30 px at
    /// the desktop's scale (1164 px of video across a 382 px band), so the static is as fine as there.
    static let crtWidth: CGFloat = 160
    /// The desktop blends the clip in with `overlay` at 0.3.
    static let crtOpacity = 0.3
    /// The clip runs at 30 fps, so nothing redraws faster once the bands are in.
    static let crtFrameInterval = 1.0 / 30
    /// With Reduce Motion the clip holds one frame of its static.
    static let crtStillTime: TimeInterval = 2

    /// How much of a band is drawn: `from` until `delay` after `start`, then eased to 1 over `duration`.
    static func progress(from: Double, start: Date?, delay: Double, at date: Date) -> Double {
        guard let start else { return from }
        let fraction = min(max((date.timeIntervalSince(start) - delay) / duration, 0), 1)
        return from + (1 - from) * curve.value(at: fraction)
    }
}

/// The classics bookmark: five rainbow bands across the hero's top-right corner, from the screen's
/// own corner, sliding in one after another, once per game. Like the desktop, each band plays the
/// tv-effect clip (a CRT switching on, then static, looping) blended in with `overlay`, and has a
/// thin highlight along its inner edge. The bands run under the status bar, so its icons get a
/// shade over them.
struct ClassicsBookmark: View {
    let played: Bool
    /// The status bar's height, which the shade covers.
    let statusBar: CGFloat
    /// False once the hero has faded out under the page, which pauses the clip.
    let visible: Bool
    let onPlayed: @MainActor () -> Void

    @State private var start: Date?
    @State private var done = false
    @State private var crt: CrtClip?
    @State private var crtStart = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let band: CGFloat = 10
    private static let inset: CGFloat = 36
    private static let shadow = Color.black.opacity(0x8C / 255.0)
    private static let statusShade = Color.black.opacity(0x6B / 255.0)
    private static let statusShadeBelow: CGFloat = 16

    var body: some View {
        let revealing = !played && !done && start != nil
        let looping = crt != nil && visible && !reduceMotion
        TimelineView(.animation(minimumInterval: revealing ? nil : ClassicsBands.crtFrameInterval, paused: !revealing && !looping)) { timeline in
            Canvas { context, size in
                draw(in: context, size: size, at: timeline.date)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            guard !played else { return }
            if reduceMotion {
                done = true
            } else {
                start = .now
                try? await Task.sleep(for: .seconds(ClassicsBands.revealSeconds))
                done = true
            }
            onPlayed()
        }
        .task {
            crt = await CrtClip.shared()
            crtStart = .now
        }
    }

    private func draw(in context: GraphicsContext, size: CGSize, at date: Date) {
        let t = Self.band
        let root2 = 2.squareRoot()
        let bands = ClassicsBands.colors.indices.map { index in
            let reach = Self.inset + t * root2 * CGFloat(index)
            let length = (reach + 2 * t) * root2
            let shown = CGFloat(progress(of: index, at: date))
            // Odd bands grow from their top-left end, even ones from the right edge.
            let fromStart = index % 2 == 1
            return BandSlice(
                start: CGPoint(x: size.width - reach - t, y: -t),
                length: length,
                from: fromStart ? 0 : length * (1 - shown),
                to: fromStart ? length * shown : length,
                // The middle of the band's visible stretch, between the top and right edges.
                middle: (reach / 2 + t) * root2
            )
        }
        for (index, band) in bands.enumerated() {
            let local = band.local(context)
            local.fill(Path(CGRect(x: 0, y: -t / 2, width: band.length, height: t)), with: .color(Self.shadow))
            guard band.drawn else { continue }
            local.fill(Path(band.rect(t)), with: .color(ClassicsBands.colors[index]))
            let highlight = ClassicsBands.highlightWidth
            local.fill(
                Path(CGRect(x: band.from, y: t / 2 - highlight, width: band.to - band.from, height: highlight)),
                with: .linearGradient(
                    Gradient(colors: [.clear, ClassicsBands.highlight]),
                    startPoint: CGPoint(x: 0, y: t / 2 - highlight),
                    endPoint: CGPoint(x: 0, y: t / 2)
                )
            )
        }
        if let crt {
            let image = context.resolve(Image(decorative: crt.frame(at: clipTime(date)), scale: 1))
            for band in bands where band.drawn {
                var local = band.local(context)
                local.clip(to: Path(band.rect(t)))
                local.blendMode = .overlay
                local.opacity = ClassicsBands.crtOpacity
                local.draw(image, in: CGRect(x: band.middle - ClassicsBands.crtWidth / 2, y: -t / 2, width: ClassicsBands.crtWidth, height: t))
            }
        }
        // A vertical fade on screen, over the drawn bands only.
        var drawn = Path()
        for band in bands where band.drawn {
            drawn.addPath(Path(band.rect(t)), transform: band.transform)
        }
        guard !drawn.isEmpty else { return }
        var shade = context
        shade.clip(to: drawn)
        let bottom = statusBar + Self.statusShadeBelow
        shade.fill(
            Path(CGRect(x: 0, y: 0, width: size.width, height: bottom)),
            with: .linearGradient(Gradient(colors: [Self.statusShade, .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: bottom))
        )
    }

    /// How much of band `index` is drawn: 0 before its turn, eased to 1 over `duration`.
    private func progress(of index: Int, at date: Date) -> Double {
        if played || done { return 1 }
        guard start != nil else { return 0 }
        return ClassicsBands.progress(from: 0, start: start, delay: ClassicsBands.stagger * Double(index), at: date)
    }

    private func clipTime(_ date: Date) -> TimeInterval {
        reduceMotion ? ClassicsBands.crtStillTime : date.timeIntervalSince(crtStart)
    }
}

/// The bookmark's five bands again, 1 pt each along the bottom of the top bar, so a scrolled
/// classic still reads as one. `fill` is how far the hero has gone under the bar
/// (`HeroBarState.fill`): once it's all the way (and the bookmark has faded with the hero) the
/// bands draw in from alternating ends and play the same tv-effect clip. Scrolling back, they
/// fade with `fill`, and once it's back to 0 they reset, so the next time they draw in again.
struct ClassicsStrip: View {
    let fill: CGFloat

    @State private var run = StripRun()
    @State private var revealing = false
    @State private var crt: CrtClip?
    @State private var crtStart = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let band: CGFloat = 1

    var body: some View {
        let shown = min(max(fill, 0), 1)
        TimelineView(.animation(
            minimumInterval: revealing ? nil : ClassicsBands.crtFrameInterval,
            paused: shown <= 0 || (!revealing && (crt == nil || reduceMotion))
        )) { timeline in
            Canvas { context, size in
                draw(in: context, size: size, at: timeline.date)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.band * CGFloat(ClassicsBands.colors.count))
        .opacity(shown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: fill >= 1, initial: true) { _, solid in
            if solid { play() } else { hold() }
        }
        .onChange(of: fill <= 0) { _, clear in
            if clear { run = StripRun() }
        }
        .task(id: run.start) {
            guard run.start != nil else {
                revealing = false
                return
            }
            revealing = true
            try? await Task.sleep(for: .seconds(ClassicsBands.revealSeconds))
            if !Task.isCancelled { revealing = false }
        }
        .task {
            crt = await CrtClip.shared()
            crtStart = .now
        }
    }

    private func play() {
        guard run.start == nil, run.from.contains(where: { $0 < 1 }) else { return }
        if reduceMotion {
            run.from = run.from.map { _ in 1 }
        } else {
            run.start = .now
        }
    }

    /// The hero came back out from under the bar: the bands stop where they are.
    private func hold() {
        guard run.start != nil else { return }
        let now = Date.now
        run.from = run.from.indices.map { run.progress($0, at: now) }
        run.start = nil
    }

    private func draw(in context: GraphicsContext, size: CGSize, at date: Date) {
        let t = Self.band
        var drawn = Path()
        for (index, color) in ClassicsBands.colors.enumerated() {
            let width = size.width * CGFloat(run.progress(index, at: date))
            guard width > 0 else { continue }
            // Even bands grow from the right edge, odd ones from the left, as in the bookmark.
            let rect = CGRect(x: index % 2 == 1 ? 0 : size.width - width, y: CGFloat(index) * t, width: width, height: t)
            context.fill(Path(rect), with: .color(color))
            drawn.addRect(rect)
        }
        guard let crt, !drawn.isEmpty else { return }
        // The clip tiled at the bookmark's scale: each band shows its own fifth of its rows.
        var layer = context
        layer.clip(to: drawn)
        layer.blendMode = .overlay
        layer.opacity = ClassicsBands.crtOpacity
        let time = reduceMotion ? ClassicsBands.crtStillTime : date.timeIntervalSince(crtStart)
        let image = layer.resolve(Image(decorative: crt.frame(at: time), scale: 1))
        let height = t * CGFloat(ClassicsBands.colors.count)
        var x: CGFloat = 0
        while x < size.width {
            layer.draw(image, in: CGRect(x: x, y: 0, width: ClassicsBands.crtWidth, height: height))
            x += ClassicsBands.crtWidth
        }
    }
}

/// Where the strip's bands stand: at `from` each, moving on since `start` (nil while they hold).
private struct StripRun {
    var from = Array(repeating: 0.0, count: ClassicsBands.colors.count)
    var start: Date?

    func progress(_ index: Int, at date: Date) -> Double {
        // A band cut short by a scroll back carries on from where it was, without its delay.
        let delay = from[index] > 0 ? 0 : ClassicsBands.stagger * Double(index)
        return ClassicsBands.progress(from: from[index], start: start, delay: delay, at: date)
    }
}

/// One band, in its own coordinates: x runs along it from `start` (down and right), y across it
/// with +y on the side away from the corner. `from` to `to` is the part drawn so far.
private struct BandSlice {
    let start: CGPoint
    let length: CGFloat
    let from: CGFloat
    let to: CGFloat
    let middle: CGFloat

    var drawn: Bool { to > from }

    /// From the band's coordinates to the canvas's.
    var transform: CGAffineTransform {
        CGAffineTransform(translationX: start.x, y: start.y).rotated(by: .pi / 4)
    }

    func rect(_ thickness: CGFloat) -> CGRect {
        CGRect(x: from, y: -thickness / 2, width: to - from, height: thickness)
    }

    func local(_ context: GraphicsContext) -> GraphicsContext {
        var local = context
        local.translateBy(x: start.x, y: start.y)
        local.rotate(by: .degrees(45))
        return local
    }
}

/// The tv-effect clip, decoded once for the whole app: its frames and when each one ends.
/// Immutable once made, so it crosses actors as is.
struct CrtClip: @unchecked Sendable {
    let frames: [CGImage]
    /// When each frame ends, in seconds from the start of the clip.
    let ends: [TimeInterval]

    /// The frame showing `time` into the clip, which loops.
    func frame(at time: TimeInterval) -> CGImage {
        let duration = ends[ends.count - 1]
        let position = max(time, 0).truncatingRemainder(dividingBy: duration)
        var low = 0
        var high = ends.count - 1
        while low < high {
            let mid = (low + high) / 2
            if ends[mid] <= position { low = mid + 1 } else { high = mid }
        }
        return frames[low]
    }

    @MainActor private static var loading: Task<CrtClip?, Never>?

    /// The clip, decoded off the main thread the first time it's asked for; nil if it can't be.
    @MainActor static func shared() async -> CrtClip? {
        if let loading { return await loading.value }
        let url = Bundle.module.url(forResource: "classics_tv_effect", withExtension: "webp")
        let task = Task.detached(priority: .utility) { url.flatMap(Self.decode) }
        loading = task
        return await task.value
    }

    private static func decode(_ url: URL) -> CrtClip? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately as String: true] as CFDictionary
        var frames: [CGImage] = []
        var ends: [TimeInterval] = []
        var time: TimeInterval = 0
        for index in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, options) else { continue }
            time += delay(source, index)
            frames.append(frame)
            ends.append(time)
        }
        return frames.isEmpty ? nil : CrtClip(frames: frames, ends: ends)
    }

    /// How long frame `index` shows. The frames keep their own delays: identical ones were merged.
    private static func delay(_ source: CGImageSource, _ index: Int) -> TimeInterval {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any]
        let webp = properties?[kCGImagePropertyWebPDictionary as String] as? [String: Any]
        let delay = webp?[kCGImagePropertyWebPUnclampedDelayTime as String] as? Double
            ?? webp?[kCGImagePropertyWebPDelayTime as String] as? Double
            ?? 0
        return delay > 0 ? delay : 1.0 / 30
    }
}
