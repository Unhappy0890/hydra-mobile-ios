import SwiftUI

/// Pushes a route onto the current tab's stack: `@Environment(\.navigate) var navigate; navigate(.game(gameId: id))`.
/// Prefer `NavigationLink(value:)` for plain rows; use this from buttons and view models' callbacks.
public struct NavigateAction: Sendable {
    private let action: @MainActor @Sendable (AppRoute) -> Void

    public init(_ action: @escaping @MainActor @Sendable (AppRoute) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(_ route: AppRoute) {
        action(route)
    }
}

/// Switches tab ("See library" on Home opens the Library tab).
public struct SelectTabAction: Sendable {
    private let action: @MainActor @Sendable (AppTab) -> Void

    public init(_ action: @escaping @MainActor @Sendable (AppTab) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(_ tab: AppTab) {
        action(tab)
    }
}

/// Whether someone is signed in, and how to ask them to. Android's `AccountAccess` /
/// `LocalAccountAccess`: account areas and actions call `requestSignIn()` when signed out.
public struct AccountAccess: Sendable {
    public let signedIn: Bool
    private let signIn: @MainActor @Sendable () -> Void

    public init(signedIn: Bool, requestSignIn: @escaping @MainActor @Sendable () -> Void) {
        self.signedIn = signedIn
        self.signIn = requestSignIn
    }

    @MainActor public func requestSignIn() {
        signIn()
    }

    public static let signedOut = AccountAccess(signedIn: false, requestSignIn: {})
}

/// Shows a transient message over the tab bar (Android's snackbar): the glass toast on the
/// "Sheets, dialogs & toasts" artboard. `toast(.init("Added to your library", action: .init("Undo") { … }))`.
public struct ToastAction: Sendable {
    private let action: @MainActor @Sendable (Toast) -> Void

    public init(_ action: @escaping @MainActor @Sendable (Toast) -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction(_ toast: Toast) {
        action(toast)
    }
}

public struct Toast: Identifiable, Sendable {
    public struct Action: Sendable {
        public let title: String
        public let perform: @MainActor @Sendable () -> Void

        public init(_ title: String, perform: @escaping @MainActor @Sendable () -> Void) {
            self.title = title
            self.perform = perform
        }
    }

    public enum Style: Sendable { case info, success, failure }

    public let id = UUID()
    public let message: String
    public let style: Style
    public let action: Action?

    public init(_ message: String, style: Style = .info, action: Action? = nil) {
        self.message = message
        self.style = style
        self.action = action
    }
}

extension EnvironmentValues {
    @Entry public var navigate = NavigateAction { _ in }
    @Entry public var selectTab = SelectTabAction { _ in }
    @Entry public var account = AccountAccess.signedOut
    @Entry public var toast = ToastAction { _ in }
    /// True while the device is offline (drives `OfflineBanner` and offline-aware actions).
    @Entry public var isOffline = false
}
