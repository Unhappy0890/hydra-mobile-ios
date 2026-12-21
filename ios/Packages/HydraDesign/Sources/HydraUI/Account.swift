import SwiftUI
import HydraDesign

// Android's Account.kt. `AccountAccess` / `LocalAccountAccess` already live in Navigation.swift
// (`@Environment(\.account)`); this adds the two sign-in helpers built on it.

/// Stands in for an account-only screen while signed out: icon, title, message and a Sign in button.
public struct SignInPrompt: View {
    private let icon: HydraIcon
    private let title: String
    private let message: String
    @Environment(\.account) private var account

    public init(icon: HydraIcon, title: String, message: String) {
        self.icon = icon
        self.title = title
        self.message = message
    }

    public var body: some View {
        EmptyState(icon: icon, title: title, message: message) {
            Button {
                account.requestSignIn()
            } label: {
                Label(String(localized: "Sign in", bundle: #bundle), hydraIcon: .logIn)
            }
            .hydraButton(.primary)
        }
    }
}

/// Android's `rememberSignInSnackbar()`: shows `message` for an account-only action a guest tried,
/// with a Sign in action. `@Environment(\.signInSnackbar) private var promptSignIn`, then
/// `promptSignIn("Sign in to like screenshots")`.
public struct SignInSnackbarAction: Sendable {
    private let toast: ToastAction
    private let account: AccountAccess

    public init(toast: ToastAction, account: AccountAccess) {
        self.toast = toast
        self.account = account
    }

    @MainActor public func callAsFunction(_ message: String) {
        let account = account
        toast(Toast(message, action: Toast.Action(String(localized: "Sign in", bundle: #bundle)) { account.requestSignIn() }))
    }
}

extension EnvironmentValues {
    /// The sign-in toast for this place in the app, built from `toast` and `account`.
    public var signInSnackbar: SignInSnackbarAction {
        SignInSnackbarAction(toast: toast, account: account)
    }
}

#Preview("Sign-in prompt") {
    SignInPrompt(icon: .library, title: "Sign in to see your library", message: "Your games, collections and playtime live in your Hydra account.")
        .hydraUIPreview()
}
