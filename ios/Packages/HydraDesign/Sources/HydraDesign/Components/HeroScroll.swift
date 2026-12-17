import SwiftUI

/// Where a page's scroll stands against the glass top bar floating over its hero (Android's
/// `HeroBarState`). Its fractions follow the scroll rather than flipping at a threshold, so a
/// title rises with the finger.
///
/// Track it on the scroll view, then read it in the hero and the toolbar:
///
/// ```swift
/// @State private var bar = HeroBarState()
/// ScrollView { hero.heroScrollFade(scrolled: bar.scrolled, fadeDistance: 220); … }
///     .trackHeroBar($bar)
///     .toolbar { ToolbarItem(placement: .principal) { Text(title).opacity(bar.title(top: headingTop)) } }
/// ```
///
/// iOS bars never fill on scroll (they stay glass, over a soft scroll edge), so Android's `fill`
/// only matters for things that should still react to the hero leaving, not for the bar itself.
public struct HeroBarState: Equatable, Sendable {
    /// Scroll over which a bar fills in before the hero's bottom edge reaches it.
    public static let barFillDistance: CGFloat = 48
    /// Scroll over which a title fades in as the page's own heading slides under the bar.
    public static let titleFadeDistance: CGFloat = 24

    /// How far the content has scrolled up from rest, in points.
    public var scrolled: CGFloat
    /// The bar's bottom edge in content coordinates at rest: 0 when the content starts below the
    /// bar (the default), the bar's height when the hero runs under it.
    public var barBottom: CGFloat

    public init(scrolled: CGFloat = 0, barBottom: CGFloat = 0) {
        self.scrolled = scrolled
        self.barBottom = barBottom
    }

    /// How far something `top` down the content has slid under the bar: 0 until its top edge
    /// meets the bar, 1 once it has gone `length` further.
    public func slidUnder(top: CGFloat, length: CGFloat) -> CGFloat {
        guard length > 0 else { return scrolled >= top - barBottom ? 1 : 0 }
        return min(max((scrolled - (top - barBottom)) / length, 0), 1)
    }

    /// 0…1 as the bottom of a hero `heroHeight` tall nears the bar.
    public func fill(heroHeight: CGFloat) -> CGFloat {
        slidUnder(top: heroHeight - Self.barFillDistance, length: Self.barFillDistance)
    }

    /// The bar title's opacity: it fades in as the page's own heading, `top` down the content, slides under.
    public func title(top: CGFloat) -> CGFloat {
        slidUnder(top: top, length: Self.titleFadeDistance)
    }
}

extension View {
    /// Keeps `state` in step with this scroll view. `barBottom`: see `HeroBarState.barBottom`.
    public func trackHeroBar(_ state: Binding<HeroBarState>, barBottom: CGFloat = 0) -> some View {
        onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, scrolled in
            state.wrappedValue = HeroBarState(scrolled: scrolled, barBottom: barBottom)
        }
    }

    /// Spotify-style hero artwork: it stays in place while the page scrolls over it and slowly
    /// fades into `color`, fully covered once the page has scrolled `fadeDistance` (usually where
    /// the hero slides under the bar). It's clipped to its own bounds, so what's left of it
    /// shrinks from the bottom.
    ///
    /// `scrolled` is how far the hero has scrolled up (`HeroBarState.scrolled`). `parallax` is how
    /// much of that scroll the artwork cancels: 1 pins it, 0.5 moves it at half the page's speed.
    /// Reduce Motion drops the parallax and keeps the fade.
    public func heroScrollFade(scrolled: CGFloat, fadeDistance: CGFloat, color: Color = HydraColors.background, parallax: CGFloat = 1) -> some View {
        modifier(HeroScrollFade(scrolled: scrolled, fadeDistance: fadeDistance, color: color, parallax: parallax))
    }
}

/// The math behind `heroScrollFade`, kept pure for tests.
public enum HeroScrollMath {
    /// How far to push the artwork down, and how much `color` covers it.
    public static func effect(scrolled: CGFloat, height: CGFloat, fadeDistance: CGFloat, parallax: CGFloat) -> (shift: CGFloat, fade: CGFloat) {
        let offset = min(max(scrolled, 0), max(height, 0))
        let fade = fadeDistance > 0 ? min(max(offset / fadeDistance, 0), 1) : (offset > 0 ? 1 : 0)
        return (offset * parallax, fade)
    }
}

private struct HeroScrollFade: ViewModifier {
    let scrolled: CGFloat
    let fadeDistance: CGFloat
    let color: Color
    let parallax: CGFloat

    @State private var height: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let effect = HeroScrollMath.effect(scrolled: scrolled, height: height, fadeDistance: fadeDistance, parallax: reduceMotion ? 0 : parallax)
        content
            .overlay { if effect.fade > 0 { color.opacity(effect.fade) } }
            .offset(y: effect.shift)
            .clipped()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
    }
}

#Preview("Hero scroll") {
    @Previewable @State var bar = HeroBarState()
    NavigationStack {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PreviewArt(top: Color(hex: 0x3F6F63), bottom: Color(hex: 0x0D2A33))
                    .frame(height: 320)
                    .heroScrollFade(scrolled: bar.scrolled, fadeDistance: 240, parallax: 0.5)
                Text("Hollow Knight: Silksong")
                    .font(HydraFont.headline)
                    .padding(.horizontal, 16)
                ForEach(0..<20) { index in
                    Text("Row \(index)").padding(.horizontal, 16).foregroundStyle(HydraColors.body)
                }
            }
        }
        .trackHeroBar($bar)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(HydraColors.background)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Hollow Knight: Silksong").font(HydraFont.titleMedium).opacity(bar.title(top: 336))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
    .preferredColorScheme(.dark)
}
