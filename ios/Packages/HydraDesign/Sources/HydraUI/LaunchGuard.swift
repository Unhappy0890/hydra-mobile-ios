import SwiftUI
import Observation

/// Android's `LaunchGuard` / `rememberLaunchGuard()`: lets one outside launch (another app, a
/// system picker) start at a time, so a double tap doesn't open it twice.
///
/// Android needs this for every activity it starts: the picker or share sheet takes a moment to
/// cover the screen and the button keeps taking taps meanwhile. SwiftUI presentations are state
/// (`isPresented = true` twice presents once), so `PhotosPicker`, `ShareLink`, `.sheet` and
/// `.fileImporter` need no guard. Use this for imperative launches only: `openURL` into another
/// app, a UIKit presenter. Like Android, the guard frees itself when the person comes back to the
/// app, or after two seconds if the app never lost focus (the launch didn't happen).
///
/// ```swift
/// @State private var launches = LaunchGuard()
/// Button("Open in Steam") { launches.launch { openURL(url) } }
///     .launchGuard(launches)
/// ```
@MainActor @Observable
public final class LaunchGuard {
    /// The key of the launch in flight, nil when none is.
    public private(set) var pending: AnyHashable?

    public var busy: Bool { pending != nil }

    @ObservationIgnored private var leftApp = false

    /// How long a launch that never took the app out of focus blocks others.
    static let unansweredLaunch: Duration = .seconds(2)

    public init() {}

    /// Runs `start` unless another launch is in flight; `key` says which (Android's `pending`).
    /// If `start` throws, the guard frees itself and rethrows.
    public func launch(key: AnyHashable = AnyHashable(LaunchGuard.defaultKey), _ start: () throws -> Void) rethrows {
        guard pending == nil else { return }
        pending = key
        leftApp = false
        do {
            try start()
        } catch {
            pending = nil
            throw error
        }
    }

    /// Frees the guard: call it from the launch's result handler.
    public func release() {
        pending = nil
        leftApp = false
    }

    /// The app lost focus while a launch was in flight (Android's `ON_PAUSE`).
    func onPause() {
        if pending != nil { leftApp = true }
    }

    /// The app is back (Android's `ON_RESUME`): a launch that took it away is over.
    func onResume() {
        if leftApp { release() }
    }

    /// The launch never took the app away in time: it didn't happen, so free the guard.
    func releaseIfNeverLeft() {
        if !leftApp { release() }
    }

    /// The key of a launch that didn't name one.
    public static let defaultKey = "launch"
}

extension View {
    /// Ties `guard` to this scene's lifecycle, as `rememberLaunchGuard()` ties it to the lifecycle owner.
    public func launchGuard(_ guard: LaunchGuard) -> some View {
        modifier(LaunchGuardLifecycle(launches: `guard`))
    }
}

private struct LaunchGuardLifecycle: ViewModifier {
    let launches: LaunchGuard
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { launches.onResume() } else { launches.onPause() }
            }
            .task(id: launches.pending) {
                guard launches.pending != nil else { return }
                do {
                    try await Task.sleep(for: LaunchGuard.unansweredLaunch)
                } catch {
                    return
                }
                launches.releaseIfNeverLeft()
            }
    }
}
