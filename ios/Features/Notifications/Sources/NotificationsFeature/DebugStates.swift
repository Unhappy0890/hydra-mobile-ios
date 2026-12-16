#if DEBUG
import Foundation
import HydraData
import HydraModel
import Synchronization

/// `-HydraOpen notifications.<state>` (Debug only): inbox states the simulator can't reach on the
/// fakes, so they can be screenshotted.
/// - `notifications.loading`: the first page never arrives (spinner)
/// - `notifications.failed`: every page fails ("Couldn't load notifications", Retry)
/// - `notifications.empty`: an empty inbox ("You're all caught up")
/// - `notifications.loadMoreFailed`: a first page of 2 (so the footer is on screen) whose next
///   page fails (the footer's "Couldn't load more notifications")
/// - `notifications.refreshFailed`: the list loads, then a pull to refresh fails (the toast)
/// - `notifications.unread` / `notifications.clear`: the Unread tab / the Clear all alert
///   (opened by `NotificationsContent`)
enum DebugNotificationsState: String {
    case loading, failed, empty, loadMoreFailed, refreshFailed

    static var requested: DebugNotificationsState? {
        guard let open = UserDefaults.standard.string(forKey: "HydraOpen"), open.hasPrefix("notifications.") else { return nil }
        return DebugNotificationsState(rawValue: String(open.dropFirst("notifications.".count)))
    }

    static func wrap(_ repository: any NotificationsRepository) -> any NotificationsRepository {
        guard let requested else { return repository }
        switch requested {
        case .empty: return FakeNotificationsRepository(notifications: [])
        case .loadMoreFailed: return DebugNotificationsRepository(base: repository, state: requested)
        case .loading, .failed, .refreshFailed: return DebugNotificationsRepository(base: repository, state: requested)
        }
    }

}

private struct DebugFailure: Error {}

private final class DebugNotificationsRepository: NotificationsRepository {
    let base: any NotificationsRepository
    let state: DebugNotificationsState
    /// `refreshFailed`: the first page loads, every later one fails.
    private let pages = Mutex(0)

    init(base: any NotificationsRepository, state: DebugNotificationsState) {
        self.base = base
        self.state = state
    }

    var unreadCount: AsyncStream<Int> { base.unreadCount }
    var currentUnreadCount: Int { base.currentUnreadCount }
    func changes() -> AsyncStream<Void> { base.changes() }
    func refreshCount() async throws { try await base.refreshCount() }

    func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage {
        switch state {
        case .loading:
            try await Task.sleep(for: .seconds(3_600))
            throw CancellationError()
        case .failed:
            throw DebugFailure()
        case .loadMoreFailed:
            if skip > 0 { throw DebugFailure() }
            return try await base.page(skip: 0, take: 2, unreadOnly: unreadOnly)
        case .refreshFailed:
            let served = pages.withLock { served in
                defer { served += 1 }
                return served
            }
            if served > 0 { throw DebugFailure() }
        default:
            break
        }
        return try await base.page(skip: skip, take: take, unreadOnly: unreadOnly)
    }

    func markRead(id: String) async throws -> Bool { try await base.markRead(id: id) }
    func markAllRead() async throws -> Bool { try await base.markAllRead() }
    func delete(id: String, wasUnread: Bool) async throws -> Bool { try await base.delete(id: id, wasUnread: wasUnread) }
    func clearAll() async throws -> Bool { try await base.clearAll() }

    func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification {
        try await base.fromPush(id: id, type: type, variablesJson: variablesJson, pictureUrl: pictureUrl, url: url)
    }
}
#endif
