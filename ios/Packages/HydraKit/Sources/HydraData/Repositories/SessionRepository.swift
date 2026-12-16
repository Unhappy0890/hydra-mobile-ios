import Foundation
import HydraModel

/// The Hydra account session. Sign-in and sign-up both happen on Hydra's hosted page, which
/// finishes by navigating to `hydralauncher://auth?payload=…` (as on desktop). Tokens never leave
/// the data layer; Hydra API calls are signed and refreshed underneath by `HTTPClient`.
/// Android's `SessionRepository`.
public protocol SessionRepository: Sendable {
    /// Whether someone is signed in: the current value, then every change.
    var signedIn: AsyncStream<Bool> { get }

    /// The latest `signedIn` value, for code that needs it synchronously.
    var currentSignedIn: Bool { get }

    /// False until the stored session has been read at launch, then true.
    var restored: AsyncStream<Bool> { get }

    /// Hosted sign-in page to show in the web authentication session.
    func signInURL(language: String) -> URL

    /// The hosted page for `page`, signed with the session's token; nil when signed out.
    func accountUpdateURL(page: AccountPage, language: String) async -> URL?

    /// True for the account pages' final redirect, `hydralauncher://update-account…`.
    func isAccountUpdatedCallback(_ url: String) -> Bool

    /// Hosts the sign-in page may browse to (the auth page, the API, and social sign-in providers).
    func isSignInHost(_ host: String) -> Bool

    /// True for the auth page's final redirect, which carries the tokens.
    func isAuthCallback(_ url: String) -> Bool

    /// Stores the tokens from `callbackURL`; false when its payload can't be read.
    func completeSignIn(callbackURL: String) async -> Bool

    /// Ends the session here and on the server, then shows onboarding again.
    func signOut() async
}
