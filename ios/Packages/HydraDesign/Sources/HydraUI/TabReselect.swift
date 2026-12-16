import SwiftUI
import HydraDesign

/// Android's `LocalTabReselects` flow as a value: `count` goes up each time the person taps the
/// tab they're already on while its root screen shows. On iOS that tap first pops a pushed stack to
/// its root (TabShell does that); only a tap on the root itself scrolls, as in Apple's own apps.
public struct TabReselect: Hashable, Sendable {
    public var count: Int

    public init(count: Int = 0) {
        self.count = count
    }

    /// The next reselect, for the app shell to provide.
    public func next() -> TabReselect { TabReselect(count: count + 1) }
}

extension View {
    /// Runs `action` each time this screen's tab is tapped again (Android's `LocalTabReselects.collect`).
    public func onTabReselect(perform action: @escaping @MainActor () -> Void) -> some View {
        modifier(TabReselectObserver(action: action))
    }

    /// Android's `ScrollToTopOnTabReselect`: scrolls the scroll views in this view back to the top
    /// when the person taps this screen's tab again. Apply it to the root `ScrollView`.
    ///
    /// It owns a `ScrollPosition` for them. A screen that binds its own position (for a hero, say)
    /// passes it to `scrollToTopOnTabReselect(_:)` instead. A `List` ignores `ScrollPosition`, so
    /// this does nothing on one: use `scrollToTopOnTabReselect(firstRow:)` there.
    public func scrollToTopOnTabReselect() -> some View {
        modifier(OwnedScrollToTop())
    }

    /// `scrollToTopOnTabReselect()` for a scroll view whose `.scrollPosition` you already bind.
    public func scrollToTopOnTabReselect(_ position: Binding<ScrollPosition>) -> some View {
        modifier(BoundScrollToTop(position: position))
    }

    /// `scrollToTopOnTabReselect()` for a `List`, which ignores `ScrollPosition`: scrolls the row
    /// whose `.id` is `firstRow` to the top. Mark the list's first row with that id, and pass the id
    /// of whichever row comes first when that changes (a signed-in header, say). Nothing happens
    /// while no row has it, as Android's does nothing on an empty list.
    ///
    /// ```swift
    /// List {
    ///     AccountRow().id("account")
    ///     …
    /// }
    /// .scrollToTopOnTabReselect(firstRow: "account")
    /// ```
    public func scrollToTopOnTabReselect(firstRow: some Hashable) -> some View {
        modifier(RowScrollToTop(firstRow: AnyHashable(firstRow)))
    }
}

private struct TabReselectObserver: ViewModifier {
    let action: @MainActor () -> Void
    @Environment(\.tabReselect) private var reselect

    func body(content: Content) -> some View {
        content.onChange(of: reselect) { action() }
    }
}

private struct OwnedScrollToTop: ViewModifier {
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .modifier(BoundScrollToTop(position: $position))
    }
}

private struct BoundScrollToTop: ViewModifier {
    @Binding var position: ScrollPosition
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // Android jumps near the top before animating so a long list doesn't crawl; SwiftUI's
        // animated scroll to an edge is already quick, like the status-bar tap.
        content.onTabReselect {
            withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                position.scrollTo(edge: .top)
            }
        }
    }
}

private struct RowScrollToTop: ViewModifier {
    let firstRow: AnyHashable
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content.onTabReselect {
                withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(firstRow, anchor: .top)
                }
            }
        }
    }
}
