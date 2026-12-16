import UIKit
import os
import HydraData

/// Keeps this device registered for pushes while the account gets them. Android's `PushRegistrar`.
///
/// Push available (signed in, `PUSH_NOTIFICATIONS` on): ask APNs for the device token
/// (`registerForRemoteNotifications`, Android's `messaging.register()`), hand it to the API, and
/// hand over every later token too. Not available (signed out, or the flag off): clear what's
/// shown and unregister from APNs, so the device gets nothing until someone signs in again.
/// Every step retries with a backoff until it works, as on Android.
final class PushRegistrar {
    private static let initialRetry: Duration = .seconds(5)
    private static let maxRetry: Duration = .seconds(5 * 60)
    private static let retryBackoffMultiplier = 2
    /// APNs answers in seconds; past this the attempt counts as failed and is retried.
    private static let tokenTimeout: Duration = .seconds(60)

    private static let logger = Logger(subsystem: "gg.hydralauncher.mobile", category: "Push")

    private let push: any PushRepository
    private let preferences: PushPreferences
    private let notifier: PushNotifier
    private let application: @MainActor () -> UIApplication

    private var observation: Task<Void, Never>?
    /// The registration waiting for the token `registerForRemoteNotifications` asked for.
    private var tokenWaiter: CheckedContinuation<String?, Never>?
    private var tokenTimeoutTask: Task<Void, Never>?
    /// Later tokens, while push is available. Android's `installationIds` (no replay: a token that
    /// arrives with nobody collecting is dropped).
    private var tokenSink: AsyncStream<String>.Continuation?

    init(
        push: any PushRepository,
        preferences: PushPreferences,
        notifier: PushNotifier,
        application: @escaping @MainActor () -> UIApplication = { UIApplication.shared }
    ) {
        self.push = push
        self.preferences = preferences
        self.notifier = notifier
        self.application = application
    }

    func start() {
        guard observation == nil else { return }
        observation = Task { await followAvailability() }
    }

    /// `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`. Android's `onRegistered`.
    func didRegister(deviceToken: Data) {
        let token = Self.hex(deviceToken)
        if tokenWaiter != nil {
            resolveToken(token)
        } else {
            tokenSink?.yield(token)
        }
    }

    /// `application(_:didFailToRegisterForRemoteNotificationsWithError:)`.
    func didFailToRegister(error: any Error) {
        Self.logger.error("APNs registration failed: \(error.localizedDescription, privacy: .public)")
        resolveToken(nil)
    }

    /// The device token as the API takes it: its bytes in lowercase hex.
    static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Availability

    /// `availability.filterNotNull().distinctUntilChanged().collectLatest { … }`.
    private func followAvailability() async {
        var running: Task<Void, Never>?
        var last: Bool?
        for await availability in push.availability {
            guard let available = availability, available != last else { continue }
            last = available
            running?.cancel()
            await running?.value
            running = Task {
                if available { await self.registerAndFollowTokens() } else { await self.unregister() }
            }
        }
        running?.cancel()
    }

    private func registerAndFollowTokens() async {
        await retrying { try await self.register() }
        let (tokens, sink) = AsyncStream<String>.makeStream(bufferingPolicy: .bufferingNewest(1))
        tokenSink = sink
        defer {
            sink.finish()
            tokenSink = nil
        }
        var running: Task<Void, Never>?
        for await token in tokens {
            running?.cancel()
            await running?.value
            running = Task { await self.retrying { try await self.push.register(installationId: token) } }
        }
        running?.cancel()
    }

    private func register() async throws -> Bool {
        guard let token = await requestToken() else { return false }
        preferences.registered = true
        return try await push.register(installationId: token)
    }

    private func unregister() async {
        notifier.clearAll()
        if preferences.registered {
            application().unregisterForRemoteNotifications()
            preferences.registered = false
        }
    }

    // MARK: Token

    private func requestToken() async -> String? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                resolveToken(nil)
                tokenWaiter = continuation
                tokenTimeoutTask = Task {
                    try? await Task.sleep(for: Self.tokenTimeout)
                    if !Task.isCancelled { self.resolveToken(nil) }
                }
                application().registerForRemoteNotifications()
            }
        } onCancel: {
            Task { @MainActor in self.resolveToken(nil) }
        }
    }

    private func resolveToken(_ token: String?) {
        tokenTimeoutTask?.cancel()
        tokenTimeoutTask = nil
        let waiter = tokenWaiter
        tokenWaiter = nil
        waiter?.resume(returning: token)
    }

    /// Android's `retrying`: until `attempt` returns true, waiting 5 s, then twice as long each
    /// time, up to 5 min. Returns early only when cancelled.
    private func retrying(_ attempt: () async throws -> Bool) async {
        var backoff = Self.initialRetry
        while !Task.isCancelled {
            let done: Bool
            do {
                done = try await attempt()
            } catch is CancellationError {
                return
            } catch {
                done = false
            }
            if done { return }
            do {
                try await Task.sleep(for: backoff)
            } catch {
                return
            }
            backoff = min(backoff * Self.retryBackoffMultiplier, Self.maxRetry)
        }
    }
}
