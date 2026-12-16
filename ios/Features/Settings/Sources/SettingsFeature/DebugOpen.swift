#if DEBUG
import Foundation

/// `-HydraOpen <feature>.<state>` (Debug only): opens a state that's normally behind a tap, once
/// per launch, so it can be screenshotted. The states this feature supports are listed at the top
/// of `SettingsScreen.swift`.
@MainActor
enum DebugOpen {
    private static var opened: Set<String> = []

    /// True the first time it's asked for the state the launch arguments name.
    static func take(_ state: String) -> Bool {
        guard UserDefaults.standard.string(forKey: "HydraOpen") == state, !opened.contains(state) else { return false }
        opened.insert(state)
        return true
    }
}
#endif

#if DEBUG
import HydraData
import HydraModel

/// `-HydraOpen settings.<state>` for the load states the fakes never reach: the settings never
/// arrive (`settings.loading`), or the blocked list hangs, fails or is empty
/// (`settings.blockedLoading`, `settings.blockedFailed`, `settings.blockedEmpty`).
struct DebugSettingsRepository: SettingsRepository {
    enum Mode: String {
        case loading = "settings.loading"
        case blockedLoading = "settings.blockedLoading"
        case blockedFailed = "settings.blockedFailed"
        case blockedEmpty = "settings.blockedEmpty"
    }

    let inner: any SettingsRepository
    let mode: Mode

    static func wrap(_ inner: any SettingsRepository) -> any SettingsRepository {
        guard let state = UserDefaults.standard.string(forKey: "HydraOpen"), let mode = Mode(rawValue: state) else { return inner }
        return DebugSettingsRepository(inner: inner, mode: mode)
    }

    func settings() -> AsyncStream<UserSettings> {
        guard mode == .loading else { return inner.settings() }
        return AsyncStream {
            try? await Task.sleep(for: .seconds(86_400))
            return nil
        }
    }

    func blockedUsers() async throws -> [BlockedUser] {
        switch mode {
        case .blockedLoading:
            try await Task.sleep(for: .seconds(86_400))
            return []
        case .blockedFailed: throw URLError(.notConnectedToInternet)
        case .blockedEmpty: return []
        case .loading: return try await inner.blockedUsers()
        }
    }

    func refreshAccount() async throws { try await inner.refreshAccount() }
    func setProfileVisibility(visibility: ProfileVisibility) async throws -> Bool { try await inner.setProfileVisibility(visibility: visibility) }
    func setSouvenirsVisibility(visibility: ProfileVisibility) async throws -> Bool { try await inner.setSouvenirsVisibility(visibility: visibility) }
    func setScreenshotsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        try await inner.setScreenshotsVisibility(visibility: visibility)
    }
    func setScreenshotCommentsPolicy(policy: CommentsPolicy) async throws -> Bool { try await inner.setScreenshotCommentsPolicy(policy: policy) }
    func setAllowCloudGifts(allow: Bool) async throws -> Bool { try await inner.setAllowCloudGifts(allow: allow) }
    func unblock(userId: String) async throws -> Bool { try await inner.unblock(userId: userId) }
}
#endif
