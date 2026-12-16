import UIKit
import HydraData

/// Whether Hydra is on screen. Android's `AppForeground`, which counts started activities: on
/// iOS the app is foreground from launch or `willEnterForeground` until `didEnterBackground`, so
/// an inactive app (Control Center, the app switcher) still counts, as a started activity does.
final class AppForeground {
    private let state = ValueBroadcast(false)
    private var observers: [any NSObjectProtocol] = []

    /// The current value, then every change.
    var foreground: AsyncStream<Bool> { state.stream() }

    var isForeground: Bool { state.value }

    /// Call once at launch, from `didFinishLaunching`.
    func start() {
        guard observers.isEmpty else { return }
        state.send(UIApplication.shared.applicationState != .background)
        let center = NotificationCenter.default
        let changes: [(Notification.Name, Bool)] = [
            (UIApplication.willEnterForegroundNotification, true),
            (UIApplication.didBecomeActiveNotification, true),
            (UIApplication.didEnterBackgroundNotification, false),
        ]
        observers = changes.map { name, foreground in
            center.addObserver(forName: name, object: nil, queue: .main) { [state] _ in state.send(foreground) }
        }
    }
}
