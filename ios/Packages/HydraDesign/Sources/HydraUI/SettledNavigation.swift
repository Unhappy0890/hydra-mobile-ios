import Foundation

/// Android's SettledNavigation.kt (`navigateOnce`, `popOnce`, `popToOnce`).
///
/// What it protects against: Compose's NavHost keeps taking clicks while a screen slides in, so a
/// double tap on a row pushed the same screen twice and a double tap on back popped two screens.
/// Android only navigates once the current entry is `RESUMED` (settled).
///
/// On iOS:
/// - Pops are moot. The back button and edge swipe belong to the navigation bar, which ignores
///   input mid-transition, and `@Environment(\.dismiss)` only ever dismisses the screen that calls
///   it, so a second call is a no-op.
/// - Pushes still need the guard: two taps landing before the transition starts (or a button
///   calling `navigate` twice) append two routes. `NavigationSettleGate` is the shared rule; the
///   app shell runs every push, `NavigationLink(value:)` and `navigate(_:)` alike, through it, so
///   features don't have to.
public struct NavigationSettleGate: Sendable {
    /// About one push transition. Android waits for the entry to resume, which is the same moment.
    public static let settleTime: Duration = .milliseconds(450)

    private var lastPush: ContinuousClock.Instant?
    private let settleTime: Duration

    public init(settleTime: Duration = NavigationSettleGate.settleTime) {
        self.settleTime = settleTime
    }

    /// Android's `isSettled` for a push: true, and the push is recorded, when no other push
    /// happened within `settleTime`; false means drop this one.
    public mutating func shouldPush(at now: ContinuousClock.Instant = .now) -> Bool {
        if let lastPush, now - lastPush < settleTime { return false }
        lastPush = now
        return true
    }

    /// Whether a change of a stack's path from `old` to `new` is a push the gate should check:
    /// it grew, keeping everything below. Pops, resets and replacements always go through.
    public static func isPush<Route: Equatable>(from old: [Route], to new: [Route]) -> Bool {
        new.count > old.count && Array(new.prefix(old.count)) == old
    }
}
