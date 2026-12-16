import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// The hero artwork under the transparent bar: it stays put and fades as the page scrolls over it,
/// melts into the background at the bottom, and carries the logo (which fades as it slides under
/// the bar).
struct GameHero<Bookmark: View>: View {
    let game: Game
    let bar: HeroBarState
    let onLogoError: @MainActor () -> Void
    @ViewBuilder let bookmark: Bookmark

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ZStack {
                RemoteImage(game.heroUrl, alignment: .gamePageArtwork, placeholderColor: HydraColors.surfaceLow)
                // Keeps the status bar and the bar's buttons readable on bright artwork.
                LinearGradient(stops: [.init(color: Color(hex: 0x151515, opacity: 0.55), location: 0), .init(color: .clear, location: 0.3)], startPoint: .top, endPoint: .bottom)
                bookmark
            }
            .heroScrollFade(scrolled: bar.scrolled, fadeDistance: GameLayout.heroCollapse)
            LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: HydraColors.background, location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            if let logoUrl = game.logoUrl {
                RemoteImage(logoUrl, accessibilityLabel: game.title, contentMode: .fit, alignment: .bottomLeading) {
                    Color.clear
                } failure: {
                    Color.clear.onAppear(perform: onLogoError)
                }
                .frame(width: 200, height: GameLayout.heroLogoHeight, alignment: .bottomLeading)
                .padding(.leading, 16)
                .padding(.bottom, 8)
                .opacity(1 - bar.slidUnder(top: GameLayout.heroLogoTop, length: GameLayout.heroLogoHeight))
                .accessibilityAddTraits(.isHeader)
            }
        }
        .frame(height: GameLayout.heroHeight)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// Classics have box art, not wide artwork: a blurred cover fills the hero, with the cover, the
/// title and the console badge on top.
struct ClassicsHero<Bookmark: View>: View {
    let game: Game
    let bar: HeroBarState
    @ViewBuilder let bookmark: Bookmark

    var body: some View {
        ZStack {
            ZStack {
                RemoteImage(game.coverUrl.isEmpty ? nil : game.coverUrl, placeholderColor: HydraColors.surfaceLow)
                    .scaleEffect(1.1)
                    .blur(radius: 24)
                Color.black.opacity(0.48)
                bookmark
            }
            .heroScrollFade(scrolled: bar.scrolled, fadeDistance: GameLayout.heroCollapse)
            LinearGradient(stops: [.init(color: .clear, location: 0.6), .init(color: HydraColors.background, location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            HStack(spacing: 20) {
                let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
                RemoteImage(game.coverUrl.isEmpty ? nil : game.coverUrl, contentMode: .fit, placeholderColor: HydraColors.surfaceLow)
                    .frame(width: 110, height: 132)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                VStack(alignment: .leading, spacing: 12) {
                    Text(game.title)
                        .font(.title2.bold())
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    if let platform = classicsBadgeLabel(platform: game.platform) ?? game.platform,
                       !platform.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(platform)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(Color.black.opacity(0.24), in: .hydraRounded(HydraRadius.extraSmall))
                            .overlay(RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 16)
            .padding(.trailing, 64)
            .padding(.top, bar.barBottom)
            .padding(.bottom, 12)
            .opacity(1 - bar.slidUnder(top: GameLayout.heroLogoTop, length: GameLayout.heroLogoHeight))
        }
        .frame(height: GameLayout.heroHeight)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// The classics ribbon in the hero's top corner: five diagonal bands drawn in one after another,
/// once per game.
struct ClassicsBookmark: View {
    static let colors: [Color] = [0xF8C802, 0xFC5812, 0xFB0026, 0xC80078, 0x7300A4].map { Color(hex: $0) }
    private static let band: CGFloat = 10
    private static let inset: CGFloat = 36
    private static let shadow = Color.black.opacity(0x8C / 255.0)
    private static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.33, y: 1), endControlPoint: UnitPoint(x: 0.68, y: 1))

    let played: Bool
    let onPlayed: @MainActor () -> Void
    @State private var start: Date?
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let stagger = 0.12
    private static let duration = 0.32

    var body: some View {
        TimelineView(.animation(paused: played || done || start == nil)) { timeline in
            Canvas { context, size in
                let step = Self.band * 2.squareRoot()
                for (index, color) in Self.colors.enumerated() {
                    let reach = Self.inset + step * CGFloat(index)
                    let start = CGPoint(x: size.width - reach - Self.band, y: -Self.band)
                    let end = CGPoint(x: size.width + Self.band, y: reach + Self.band)
                    context.stroke(line(start, end), with: .color(Self.shadow), lineWidth: Self.band)
                    let progress = progress(of: index, at: timeline.date)
                    guard progress > 0 else { continue }
                    let fromStart = index % 2 == 1
                    let from = fromStart ? start : end
                    let to = fromStart ? end : start
                    let tip = CGPoint(x: from.x + (to.x - from.x) * progress, y: from.y + (to.y - from.y) * progress)
                    context.stroke(line(from, tip), with: .color(color), lineWidth: Self.band)
                }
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
                try? await Task.sleep(for: .seconds(Self.stagger * Double(Self.colors.count - 1) + Self.duration))
                done = true
            }
            onPlayed()
        }
    }

    /// How much of band `index` is drawn: 0 before its turn, eased to 1 over `duration`.
    private func progress(of index: Int, at date: Date) -> CGFloat {
        if played || done { return 1 }
        guard let start else { return 0 }
        let elapsed = date.timeIntervalSince(start) - Self.stagger * Double(index)
        let fraction = min(max(elapsed / Self.duration, 0), 1)
        return CGFloat(Self.curve.value(at: fraction))
    }

    private func line(_ from: CGPoint, _ to: CGPoint) -> Path {
        Path { path in
            path.move(to: from)
            path.addLine(to: to)
        }
    }
}

/// Reports the window's top safe area (the status bar, not the navigation bar), which the hero's
/// content can't read: the page scrolls under both.
struct WindowTopInsetReader: UIViewRepresentable {
    let onChange: @MainActor (CGFloat) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onChange = onChange
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
    }

    final class ProbeView: UIView {
        var onChange: (@MainActor (CGFloat) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        private func report() {
            guard let window else { return }
            onChange?(window.safeAreaInsets.top)
        }
    }
}

private extension Alignment {
    /// The game page's `BiasAlignment(0, -0.4)`: crops tall artwork a little above its centre,
    /// where heroes keep their subject.
    static let gamePageArtwork = Alignment(horizontal: .center, vertical: .gamePageArtwork)
}

private extension VerticalAlignment {
    enum GamePageArtwork: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height * 0.3 }
    }

    static let gamePageArtwork = VerticalAlignment(GamePageArtwork.self)
}
