import Foundation
import HydraData
import HydraModel
import Observation

struct NotificationsUiState {
    var notifications: [HydraNotification] = []
    var total = 0
    /// Where the next page starts; nil once everything is loaded.
    var nextSkip: Int? = 0
    var loading = true
    var failed = false
    /// Friend requests answered from here, by notification id: true accepted, false refused.
    var answeredRequests: [String: Bool] = [:]
    var pendingRequests: Set<String> = []
    var friendIds: Set<String> = []
    var unreadOnly = false
    var unreadCount = 0

    var hasUnread: Bool { notifications.contains { !$0.isRead } }

    func requestStatus(for notification: HydraNotification) -> FriendRequestStatus? {
        guard case let .friendRequestReceived(user) = notification.kind else { return nil }
        if let accepted = answeredRequests[notification.id] { return accepted ? .accepted : .refused }
        if pendingRequests.contains(user.id) { return .pending }
        if friendIds.contains(user.id) { return .accepted }
        return .answered
    }
}

enum FriendRequestStatus { case pending, accepted, refused, answered }

enum NotificationsEvent {
    case actionFailed, refreshFailed, allRead, cleared, requestAccepted, requestRefused
}

/// Android's `NotificationsViewModel`.
@MainActor @Observable
final class NotificationsViewModel {
    private(set) var uiState = NotificationsUiState()
    private(set) var refreshing = false
    /// The screen shows these as toasts (Android's snackbar `events`).
    @ObservationIgnored var onEvent: (NotificationsEvent) -> Void = { _ in }

    @ObservationIgnored private let notificationsRepository: any NotificationsRepository
    @ObservationIgnored private let friendsRepository: any FriendsRepository
    @ObservationIgnored private var pageJob: Task<Void, Never>?
    @ObservationIgnored private var started = false

    init(notifications: any NotificationsRepository, friends: any FriendsRepository) {
        notificationsRepository = notifications
        friendsRepository = friends
    }

    /// Loads the first page and follows the repositories until the screen goes away.
    func start() async {
        if started {
            // Back on screen: pick up what changed while a pushed screen covered it.
            refreshTop()
        } else {
            started = true
            reload()
        }
        async let requests: Void = observeRequests()
        async let friends: Void = observeFriends()
        async let unread: Void = observeUnreadCount()
        async let changes: Void = observeChanges()
        _ = await (requests, friends, unread, changes)
        // Covered or gone: drop the page in flight. Coming back refreshes (`refreshTop`), and an
        // interrupted "load more" is asked for again by the footer.
        if let pageJob {
            pageJob.cancel()
            self.pageJob = nil
            uiState.loading = false
        }
    }

    private func observeRequests() async {
        for await requests in friendsRepository.requests() {
            uiState.pendingRequests = Set(requests.filter { $0.direction == .received }.map(\.user.id))
        }
    }

    private func observeFriends() async {
        for await friends in friendsRepository.friends() { uiState.friendIds = Set(friends.map(\.user.id)) }
    }

    private func observeUnreadCount() async {
        for await count in notificationsRepository.unreadCount { uiState.unreadCount = count }
    }

    private func observeChanges() async {
        for await _ in notificationsRepository.changes() { refreshTop() }
    }

    func setUnreadOnly(_ only: Bool) {
        if uiState.unreadOnly == only { return }
        uiState.unreadOnly = only
        uiState.notifications = []
        uiState.nextSkip = 0
        reload()
    }

    func reload() {
        pageJob?.cancel()
        uiState.loading = true
        uiState.failed = false
        Task { try? await friendsRepository.refreshRequests() }
        pageJob = Task {
            let page = await loadPage(skip: 0, unreadOnly: uiState.unreadOnly)
            if Task.isCancelled { return }
            if page == nil, !uiState.notifications.isEmpty {
                uiState.loading = false
                onEvent(.refreshFailed)
                return
            }
            if let page {
                uiState.notifications = page.notifications
                uiState.total = page.total
                uiState.nextSkip = page.nextSkip
                uiState.loading = false
            } else {
                uiState.loading = false
                uiState.failed = true
            }
            try? await notificationsRepository.refreshCount()
        }
    }

    /// Pull to refresh; returns when the reload is done so the spinner can stop.
    func pullToRefresh() async {
        if refreshing || uiState.loading { return }
        refreshing = true
        reload()
        await pageJob?.value
        refreshing = false
    }

    /// New notifications arrived or changed: a short list reloads, a long one only merges the first page.
    private func refreshTop() {
        if uiState.notifications.count <= NotificationsRepositoryConstants.notificationPageSize {
            reload()
            return
        }
        Task { try? await friendsRepository.refreshRequests() }
        let unreadOnly = uiState.unreadOnly
        Task {
            guard let page = await loadPage(skip: 0, unreadOnly: unreadOnly), !Task.isCancelled else { return }
            guard uiState.unreadOnly == unreadOnly else { return }
            let known = Set(uiState.notifications.map(\.id))
            let fresh = page.notifications.filter { !known.contains($0.id) }
            let updated = Dictionary(page.notifications.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            uiState.notifications = fresh + uiState.notifications.map { updated[$0.id] ?? $0 }
            uiState.total = page.total
            uiState.nextSkip = uiState.nextSkip.map { $0 + fresh.count }
            try? await notificationsRepository.refreshCount()
        }
    }

    func loadMore() {
        guard let skip = uiState.nextSkip, !uiState.loading, !uiState.notifications.isEmpty else { return }
        uiState.loading = true
        uiState.failed = false
        pageJob = Task {
            let page = await loadPage(skip: skip, unreadOnly: uiState.unreadOnly)
            if Task.isCancelled { return }
            if let page {
                var seen = Set<String>()
                uiState.notifications = (uiState.notifications + page.notifications).filter { seen.insert($0.id).inserted }
                uiState.total = page.total
                uiState.nextSkip = page.nextSkip
                uiState.loading = false
            } else {
                uiState.loading = false
                uiState.failed = true
            }
        }
    }

    /// Marks it read, as soon as it's tapped; undone if the server says no.
    func open(_ notification: HydraNotification) {
        if notification.isRead { return }
        let unreadOnly = uiState.unreadOnly
        var read = notification
        read.isRead = true
        replace(read)
        if unreadOnly { shiftSkip(-1) }
        Task {
            if await !succeeds({ try await notificationsRepository.markRead(id: notification.id) }) {
                replace(notification)
                if unreadOnly, uiState.unreadOnly { shiftSkip(1) }
            } else if unreadOnly {
                if uiState.unreadOnly {
                    uiState.notifications.removeAll { $0.id == notification.id }
                    uiState.total = max(uiState.total - 1, 0)
                }
                let emptied = uiState.unreadOnly && uiState.notifications.isEmpty && uiState.nextSkip != nil
                if emptied { reload() }
            }
        }
    }

    private func shiftSkip(_ by: Int) {
        uiState.nextSkip = uiState.nextSkip.map { max($0 + by, 0) }
    }

    func markAllRead() {
        let unread = Set(uiState.notifications.filter { !$0.isRead }.map(\.id))
        for index in uiState.notifications.indices { uiState.notifications[index].isRead = true }
        Task {
            if await succeeds({ try await notificationsRepository.markAllRead() }) {
                if uiState.unreadOnly {
                    uiState.notifications.removeAll { unread.contains($0.id) }
                    uiState.nextSkip = nil
                }
                onEvent(.allRead)
            } else {
                for index in uiState.notifications.indices where unread.contains(uiState.notifications[index].id) {
                    uiState.notifications[index].isRead = false
                }
                onEvent(.actionFailed)
            }
        }
    }

    func delete(_ notification: HydraNotification) {
        guard let index = uiState.notifications.firstIndex(where: { $0.id == notification.id }) else { return }
        uiState.notifications.removeAll { $0.id == notification.id }
        uiState.total = max(uiState.total - 1, 0)
        uiState.nextSkip = uiState.nextSkip.map { max($0 - 1, 0) }
        Task {
            if await !succeeds({ try await notificationsRepository.delete(id: notification.id, wasUnread: !notification.isRead) }) {
                if !uiState.notifications.contains(where: { $0.id == notification.id }) {
                    uiState.notifications.insert(notification, at: min(index, uiState.notifications.count))
                    uiState.total += 1
                    uiState.nextSkip = uiState.nextSkip.map { $0 + 1 }
                }
                onEvent(.actionFailed)
            }
        }
    }

    func clearAll() {
        pageJob?.cancel()
        uiState.notifications = []
        uiState.total = 0
        uiState.nextSkip = nil
        uiState.loading = false
        Task {
            if await succeeds({ try await notificationsRepository.clearAll() }) {
                onEvent(.cleared)
            } else {
                reload()
                onEvent(.actionFailed)
            }
        }
    }

    func answerRequest(_ notification: HydraNotification, accept: Bool) {
        guard case let .friendRequestReceived(user) = notification.kind else { return }
        if uiState.answeredRequests[notification.id] != nil { return }
        uiState.answeredRequests[notification.id] = accept
        Task {
            let answered = await succeeds {
                accept
                    ? try await friendsRepository.acceptRequest(requestId: user.id)
                    : try await friendsRepository.refuseRequest(requestId: user.id)
            }
            if answered {
                open(notification)
                onEvent(accept ? .requestAccepted : .requestRefused)
            } else {
                uiState.answeredRequests[notification.id] = nil
                onEvent(.actionFailed)
            }
        }
    }

    private func replace(_ notification: HydraNotification) {
        uiState.notifications = uiState.notifications.map { $0.id == notification.id ? notification : $0 }
    }

    /// A page, or nil when it couldn't be loaded. Callers check `Task.isCancelled` after, so a
    /// cancelled load is never taken for a failed one.
    private func loadPage(skip: Int, unreadOnly: Bool) async -> NotificationPage? {
        try? await notificationsRepository.page(skip: skip, unreadOnly: unreadOnly)
    }

    private func succeeds(_ action: () async throws -> Bool) async -> Bool {
        (try? await action()) ?? false
    }
}
