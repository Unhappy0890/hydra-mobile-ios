import SwiftUI
import HydraData
import HydraModel

/// How a hosted sign-in ended.
public enum SignInOutcome: Sendable, Equatable {
    case signedIn
    /// The person closed the page.
    case cancelled
    /// The page couldn't open, or handed back nothing the session could read:
    /// "Couldn't finish signing in. Try again."
    case failed
}

/// How a hosted account page (email, password, delete) ended.
public enum AccountPageOutcome: Sendable, Equatable {
    /// The page finished with `hydralauncher://update-account`: refresh the account.
    case updated
    /// The person closed it.
    case closed
    /// No page to open (signed out, or it couldn't start):
    /// "Couldn't open this page. Sign in again and retry."
    case unavailable
}

/// Shows Hydra's hosted sign-in page (which also handles sign-up) and the hosted account pages,
/// like Android's `SignInSheet` and `AccountUpdateSheet`, in an `ASWebAuthenticationSession`.
///
/// Android loads these pages in its own web view and watches every navigation. Here the system
/// browser sheet does that work, which changes what the session's helpers are for:
/// - The `hydralauncher://` callback is caught by the sheet itself (`callbackURLScheme`), and no
///   app can claim it, as on Android, which registers no intent filter either. The sheet ends on
///   *any* `hydralauncher:` URL, so the result still goes through `isAuthCallback` /
///   `isAccountUpdatedCallback`; anything else counts as a failed sign-in or a closed page.
/// - `isSignInHost` is moot: the sheet is a full browser, so links to other hosts load in it
///   instead of opening outside, and the app can't intercept them.
/// - Android only accepts the callback from the auth page itself, not a page it linked to; the
///   sheet doesn't say which page navigated, so that check can't be made here.
/// - The session is ephemeral (no cookies shared with Safari or kept between sign-ins), which is
///   Android's "start from a clean slate" plus clearing the web view when the sheet closes.
@MainActor @Observable
public final class SignInPresenter {
    /// The auth page redirected back and the tokens are being stored: "Returning to Hydra…".
    public private(set) var returning = false
    /// A page is showing; further requests are ignored until it closes.
    public private(set) var isPresenting = false

    @ObservationIgnored private let session: any SessionRepository
    @ObservationIgnored private let authenticator: any WebAuthenticator
    @ObservationIgnored private let language: @MainActor () -> String

    static let callbackScheme = "hydralauncher"

    /// `language` is the `lng` the hosted pages get; the device's by default.
    public init(
        session: any SessionRepository,
        authenticator: (any WebAuthenticator)? = nil,
        language: @escaping @MainActor () -> String = { DeviceLocale.languageCode }
    ) {
        self.session = session
        self.authenticator = authenticator ?? SystemWebAuthenticator()
        self.language = language
    }

    /// Shows the hosted sign-in page and stores the tokens it hands back.
    public func signIn() async -> SignInOutcome {
        guard !isPresenting else { return .cancelled }
        isPresenting = true
        defer { isPresenting = false }
        let callback: URL
        do {
            callback = try await authenticator.authenticate(
                url: session.signInURL(language: language()),
                callbackScheme: Self.callbackScheme
            )
        } catch is CancellationError {
            return .cancelled
        } catch {
            return .failed
        }
        let url = callback.absoluteString
        guard session.isAuthCallback(url) else { return .failed }
        returning = true
        defer { returning = false }
        return await session.completeSignIn(callbackURL: url) ? .signedIn : .failed
    }

    /// Shows a hosted account page, signed with the session's token.
    public func openAccountPage(_ page: AccountPage) async -> AccountPageOutcome {
        guard !isPresenting else { return .closed }
        isPresenting = true
        defer { isPresenting = false }
        guard let url = await session.accountUpdateURL(page: page, language: language()) else { return .unavailable }
        do {
            let callback = try await authenticator.authenticate(url: url, callbackScheme: Self.callbackScheme)
            return session.isAccountUpdatedCallback(callback.absoluteString) ? .updated : .closed
        } catch is CancellationError {
            return .closed
        } catch {
            return .unavailable
        }
    }
}

extension EnvironmentValues {
    /// The app's sign-in presenter, injected at the root. Nil in previews.
    @Entry public var signInPresenter: SignInPresenter?
}
