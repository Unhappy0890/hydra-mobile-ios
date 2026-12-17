import Foundation
import HydraNetwork

/// Server feature flags (`GET features`), the last known set kept on the device. Reloaded when
/// the account changes and, after a failed load, once the device is back online. Android's `FeatureFlags`.
public final class FeatureFlags: Sendable {
    public static let screenshots = "SCREENSHOTS"
    public static let screenshotComments = "SCREENSHOT_COMMENTS"
    public static let globalLeaderboards = "GLOBAL_LEADERBOARDS"
    public static let gameLeaderboardsExtended = "GAME_LEADERBOARDS_EXTENDED"
    public static let leaderboardReports = "LEADERBOARD_REPORTS"
    public static let recompilations = "RECOMPILATIONS"
    public static let pushNotifications = "PUSH_NOTIFICATIONS"

    private static let keyLastKnown = "hydra_feature_flags.last_known"

    private let api: HydraAPI
    private let store: any KeyValueStore
    private let enabledState: ValueBroadcast<Set<String>>
    private let knownState: ValueBroadcast<Bool>
    private let observation: Task<Void, Never>?

    public init(api: HydraAPI, session: any SessionRepository, network: any NetworkMonitor, store: any KeyValueStore) {
        self.api = api
        self.store = store
        let cached = store.strings(forKey: Self.keyLastKnown).map(Set.init)
        let enabled = ValueBroadcast(cached ?? [])
        let known = ValueBroadcast(true)
        enabledState = enabled
        knownState = known
        observation = Task { [api, store] in
            await session.signedIn.collectLatest { wasSignedIn, signedIn in
                // Flags can differ per account: forget the last set on sign-out.
                if wasSignedIn == true, !signedIn {
                    known.send(false)
                    enabled.send([])
                    store.removeValue(forKey: Self.keyLastKnown)
                }
                if await Self.load(api: api, store: store, enabled: enabled, known: known) { return }
                await network.whenBackOnline {
                    _ = await Self.load(api: api, store: store, enabled: enabled, known: known)
                }
            }
        }
    }

    deinit {
        observation?.cancel()
    }

    /// The flags turned on, then every change.
    public var enabled: AsyncStream<Set<String>> { enabledState.stream() }

    public var currentEnabled: Set<String> { enabledState.value }

    /// False while the flags for the current account aren't known yet (just after signing out).
    public var known: AsyncStream<Bool> { knownState.stream() }

    public var currentKnown: Bool { knownState.value }

    private static func load(
        api: HydraAPI,
        store: any KeyValueStore,
        enabled: ValueBroadcast<Set<String>>,
        known: ValueBroadcast<Bool>
    ) async -> Bool {
        let flags: [String]?
        do {
            flags = try await attempt { try await api.features() }
        } catch {
            return false
        }
        guard let flags else { return false }
        let set = Set(flags)
        enabled.send(set)
        known.send(true)
        store.set(Array(set).sorted(), forKey: keyLastKnown)
        return true
    }
}
