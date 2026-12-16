import AuthenticationServices
import Synchronization
import UIKit

/// Shows a web page in a private browser sheet until it navigates to `callbackScheme:`.
@MainActor
public protocol WebAuthenticator {
    /// The URL the page finished with. Throws `CancellationError` when the person closes the sheet.
    func authenticate(url: URL, callbackScheme: String) async throws -> URL
}

/// `ASWebAuthenticationSession`, ephemeral, presented from the key window.
@MainActor
final class SystemWebAuthenticator: WebAuthenticator {
    enum Failure: Error {
        case noWindow, couldNotStart
    }

    private var current: (session: ASWebAuthenticationSession, anchor: Anchor)?

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        guard let window = Self.keyWindow() else { throw Failure.noWindow }
        let anchor = Anchor(window)
        defer { current = nil }
        let resumer = Resumer()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                resumer.set(continuation)
                if Task.isCancelled {
                    resumer.resume(.failure(CancellationError()))
                    return
                }
                // Nonisolated: the sheet may call back off the main thread.
                let completion: @Sendable (URL?, (any Error)?) -> Void = { url, error in
                    if let url {
                        resumer.resume(.success(url))
                    } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                        resumer.resume(.failure(CancellationError()))
                    } else {
                        resumer.resume(.failure(error ?? Failure.couldNotStart))
                    }
                }
                let session = ASWebAuthenticationSession(url: url, callback: .customScheme(callbackScheme), completionHandler: completion)
                // No cookies or storage shared with Safari or kept for next time.
                session.prefersEphemeralWebBrowserSession = true
                session.presentationContextProvider = anchor
                current = (session, anchor)
                if !session.start() { resumer.resume(.failure(Failure.couldNotStart)) }
            }
        } onCancel: {
            resumer.resume(.failure(CancellationError()))
            Task { @MainActor [weak self] in self?.current?.session.cancel() }
        }
    }

    /// The window the sheet presents from; the session holds its provider weakly, so it's kept here.
    private final class Anchor: NSObject, ASWebAuthenticationPresentationContextProviding {
        let window: UIWindow

        init(_ window: UIWindow) {
            self.window = window
        }

        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            window
        }
    }

    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.keyWindow ?? scene?.windows.first
    }
}

/// Resumes a continuation once, whichever of the sheet, a failed start or cancellation gets there first.
private final class Resumer: Sendable {
    private let continuation = Mutex<CheckedContinuation<URL, any Error>?>(nil)

    func set(_ continuation: CheckedContinuation<URL, any Error>) {
        self.continuation.withLock { $0 = continuation }
    }

    func resume(_ result: Result<URL, any Error>) {
        continuation.withLock { continuation in
            continuation?.resume(with: result)
            continuation = nil
        }
    }
}
