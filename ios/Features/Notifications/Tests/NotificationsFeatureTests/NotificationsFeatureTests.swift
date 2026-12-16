import Foundation
import HydraData
import HydraModel
import HydraUI
import Testing
@testable import NotificationsFeature

private let dan = UserSummary(id: "u-dan", displayName: "Dan", avatarUrl: "https://x/a.png", isCloudSubscriber: false)

private func notification(_ id: String, _ kind: NotificationKind = .badgeReceived(badgeTitle: "B"), read: Bool = false) -> HydraNotification {
    HydraNotification(id: id, kind: kind, pictureUrl: nil, isRead: read, createdAt: 1_000)
}

/// Fake inbox whose writes can be made to fail.
private final class FlakyNotifications: NotificationsRepository {
    let base: FakeNotificationsRepository
    nonisolated(unsafe) var failWrites = false
    nonisolated(unsafe) var failPages = false
    /// Pages wait this long first, so a test can leave mid-load.
    nonisolated(unsafe) var pageDelay: Duration = .zero
    init(_ items: [HydraNotification]) { base = FakeNotificationsRepository(notifications: items) }

    struct Failure: Error {}
    var unreadCount: AsyncStream<Int> { base.unreadCount }
    var currentUnreadCount: Int { base.currentUnreadCount }
    func changes() -> AsyncStream<Void> { base.changes() }
    func refreshCount() async throws { try await base.refreshCount() }
    func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage {
        if failPages { throw Failure() }
        if pageDelay > .zero { try await Task.sleep(for: pageDelay) }
        return try await base.page(skip: skip, take: take, unreadOnly: unreadOnly)
    }
    func markRead(id: String) async throws -> Bool { failWrites ? false : try await base.markRead(id: id) }
    func markAllRead() async throws -> Bool { failWrites ? false : try await base.markAllRead() }
    func delete(id: String, wasUnread: Bool) async throws -> Bool { failWrites ? false : try await base.delete(id: id, wasUnread: wasUnread) }
    func clearAll() async throws -> Bool { failWrites ? false : try await base.clearAll() }
    func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification {
        try await base.fromPush(id: id, type: type, variablesJson: variablesJson, pictureUrl: pictureUrl, url: url)
    }
}

@MainActor
private func wait(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
}

@MainActor
private func makeModel(_ repo: FlakyNotifications, friends: FakeFriendsRepository = FakeFriendsRepository()) -> NotificationsViewModel {
    NotificationsViewModel(notifications: repo, friends: friends)
}

@Suite struct NotificationTextTests {
    @Test func plurals() {
        #expect(notificationText(for: .reviewUpvoted(gameId: "g", gameTitle: "Hades", reviewId: "r", count: 1)) == "Your review of Hades got an upvote")
        #expect(notificationText(for: .reviewUpvoted(gameId: "g", gameTitle: "Hades", reviewId: "r", count: 4)) == "Your review of Hades got 4 upvotes")
        #expect(notificationText(for: .screenshotLiked(gameTitle: nil, count: 1)) == "Someone liked your screenshot")
        #expect(notificationText(for: .screenshotLiked(gameTitle: nil, count: 0)) == "0 people liked your screenshot")
        #expect(notificationText(for: .cloudGiftReceived(buyerName: "Ana", months: 1)) == "Ana gifted you 1 month of Hydra Cloud")
        #expect(notificationText(for: .cloudGiftReceived(buyerName: "Ana", months: 3)) == "Ana gifted you 3 months of Hydra Cloud")
    }

    @Test func souvenirNamesTheAchievementWhenThereIsOne() {
        #expect(notificationText(for: .souvenirLiked(gameTitle: "Hades", achievementName: "Escape", count: 2)) == "2 people liked your souvenir of Escape")
        #expect(notificationText(for: .souvenirLiked(gameTitle: "Hades", achievementName: nil, count: 1)) == "Someone liked your souvenir of Hades")
    }

    @Test func plainStrings() {
        #expect(notificationText(for: .friendRequestReceived(user: dan)) == "Dan sent you a friend request")
        #expect(notificationText(for: .friendRequestAccepted(user: dan)) == "Dan accepted your friend request")
        #expect(notificationText(for: .badgeReceived(badgeTitle: "Early Adopter")) == "You earned a new badge: Early Adopter")
        #expect(notificationText(for: .reviewReplied(gameId: "g", gameTitle: "Hades", reviewId: "r", authorName: "Ana")) == "Ana replied to your review of Hades")
        #expect(notificationText(for: .retroAchievementsSyncFailed(gameId: nil, gameTitle: "Sonic")) == "Couldn't sync RetroAchievements for Sonic")
        #expect(notificationText(for: .other(type: "x")) == "You have a new notification")
    }
}

@Suite struct NotificationRouteTests {
    @Test func profilesAndReviews() {
        #expect(notificationRoute(for: .friendRequestReceived(user: dan)) == .profile(
            userId: "u-dan", displayName: "Dan", avatarURL: URL(string: "https://x/a.png"), isCloudSubscriber: false
        ))
        #expect(notificationRoute(for: .reviewReplied(gameId: "g", gameTitle: "T", reviewId: "r", authorName: "A")) == .reviewThread(gameId: "g", reviewId: "r"))
        #expect(notificationRoute(for: .badgeReceived(badgeTitle: "B")) == .profile(userId: ProfileRepositoryConstants.selfId))
    }

    @Test func souvenirNeedsBothIdsOtherwiseMyProfile() {
        #expect(notificationRoute(for: .souvenirLiked(gameTitle: "G", achievementName: nil, count: 1, ownerId: "o", souvenirId: "s"))
            == .profile(userId: "o", souvenirId: "s"))
        #expect(notificationRoute(for: .souvenirLiked(gameTitle: "G", achievementName: nil, count: 1, ownerId: "o"))
            == .profile(userId: ProfileRepositoryConstants.selfId))
    }

    @Test func targetsThatMayBeMissing() {
        #expect(notificationRoute(for: .retroAchievementsSyncFailed(gameId: "g", gameTitle: "T")) == .game(gameId: "g"))
        #expect(notificationRoute(for: .retroAchievementsSyncFailed(gameId: nil, gameTitle: "T")) == nil)
        #expect(notificationRoute(for: .screenshotLiked(gameTitle: nil, count: 1, target: ScreenshotTarget(ownerId: "o", screenshotId: "s")))
            == .screenshot(ownerId: "o", screenshotId: "s"))
        #expect(notificationRoute(for: .screenshotCommented(gameTitle: nil, commenterName: "A")) == nil)
        #expect(notificationRoute(for: .cloudGiftReceived(buyerName: "A", months: 1, giftId: "gift")) == .cloudGift(giftId: "gift"))
        #expect(notificationRoute(for: .cloudGiftReceived(buyerName: "A", months: 1)) == nil)
        #expect(notificationRoute(for: .retroAchievementsCredentialsInvalid) == nil)
        #expect(notificationRoute(for: .other(type: "x")) == nil)
    }

    /// NotificationTargets.kt:46-66, kind by kind; push taps use the same table.
    @Test func everyKindRoutesAsAndroid() {
        let shot = ScreenshotTarget(ownerId: "o", screenshotId: "s")
        let profile = AppRoute.profile(userId: "u-dan", displayName: "Dan", avatarURL: URL(string: "https://x/a.png"), isCloudSubscriber: false)
        #expect(notificationRoute(for: .friendRequestAccepted(user: dan)) == profile)
        #expect(notificationRoute(for: .reviewUpvoted(gameId: "g", gameTitle: "T", reviewId: "r", count: 2)) == .reviewThread(gameId: "g", reviewId: "r"))
        #expect(notificationRoute(for: .replyUpvoted(gameId: "g", gameTitle: "T", reviewId: "r", count: 1)) == .reviewThread(gameId: "g", reviewId: "r"))
        #expect(notificationRoute(for: .souvenirLiked(gameTitle: "G", achievementName: "A", count: 1, souvenirId: "s"))
            == .profile(userId: ProfileRepositoryConstants.selfId))
        #expect(notificationRoute(for: .screenshotCommented(gameTitle: nil, commenterName: "A", target: shot)) == .screenshot(ownerId: "o", screenshotId: "s", browse: []))
        #expect(notificationRoute(for: .screenshotCommentUpvoted(gameTitle: "T", count: 3, target: shot)) == .screenshot(ownerId: "o", screenshotId: "s"))
        #expect(notificationRoute(for: .screenshotCommentUpvoted(gameTitle: "T", count: 3)) == nil)
        #expect(notificationRoute(for: .screenshotLiked(gameTitle: nil, count: 1)) == nil)
        #expect(notificationRoute(for: .retroAchievementsCredentialsRestored) == nil)
        #expect(ProfileRepositoryConstants.selfId == "me")
    }
}

@Suite @MainActor struct NotificationsViewModelTests {
    @Test func requestStatus() {
        let request = notification("n", .friendRequestReceived(user: dan))
        var state = NotificationsUiState()
        #expect(state.requestStatus(for: request) == .answered)
        state.friendIds = ["u-dan"]
        #expect(state.requestStatus(for: request) == .accepted)
        state.pendingRequests = ["u-dan"]
        #expect(state.requestStatus(for: request) == .pending)
        state.answeredRequests["n"] = false
        #expect(state.requestStatus(for: request) == .refused)
        #expect(state.requestStatus(for: notification("b")) == nil)
    }

    @Test func loadsFirstPageAndPages() async {
        let repo = FlakyNotifications((0..<45).map { notification("n\($0)") })
        let model = makeModel(repo)
        let task = Task { await model.start() }
        await wait { !model.uiState.loading }
        #expect(model.uiState.notifications.count == 20)
        #expect(model.uiState.total == 45)
        model.loadMore()
        await wait { model.uiState.notifications.count == 40 }
        model.loadMore()
        await wait { model.uiState.nextSkip == nil }
        #expect(model.uiState.notifications.count == 45)
        task.cancel()
    }

    @Test func failedFirstLoadShowsFailure() async {
        let repo = FlakyNotifications([notification("a")])
        repo.failPages = true
        let model = makeModel(repo)
        let task = Task { await model.start() }
        await wait { !model.uiState.loading }
        #expect(model.uiState.failed)
        #expect(model.uiState.notifications.isEmpty)
        task.cancel()
    }

    @Test func unreadFilterReloads() async {
        let repo = FlakyNotifications([notification("a"), notification("b", read: true)])
        let model = makeModel(repo)
        let task = Task { await model.start() }
        await wait { !model.uiState.loading }
        model.setUnreadOnly(true)
        await wait { !model.uiState.loading && model.uiState.unreadOnly }
        #expect(model.uiState.notifications.map(\.id) == ["a"])
        task.cancel()
    }

    @Test func openMarksReadAndRollsBackOnFailure() async {
        let repo = FlakyNotifications([notification("a")])
        let model = makeModel(repo)
        let task = Task { await model.start() }
        await wait { !model.uiState.loading }
        repo.failWrites = true
        model.open(model.uiState.notifications[0])
        #expect(model.uiState.notifications[0].isRead)
        await wait { !model.uiState.notifications[0].isRead }
        #expect(!model.uiState.notifications[0].isRead)
        repo.failWrites = false
        model.open(model.uiState.notifications[0])
        await wait { repo.currentUnreadCount == 0 }
        #expect(model.uiState.notifications[0].isRead)
        task.cancel()
    }

    @Test func markAllReadReportsAndRollsBack() async {
        let repo = FlakyNotifications([notification("a"), notification("b")])
        let model = makeModel(repo)
        var events: [NotificationsEvent] = []
        model.onEvent = { events.append($0) }
        let task = Task { await model.start() }
        await wait { !model.uiState.loading }
        repo.failWrites = true
        model.markAllRead()
        await wait { !events.isEmpty }
        #expect(events == [.actionFailed])
        #expect(model.uiState.hasUnread)
        repo.failWrites = false
        model.markAllRead()
        await wait { events.count == 2 }
        #expect(events.last == .allRead)
        #expect(!model.uiState.hasUnread)
        task.cancel()
    }

    @Test func deleteRestoresAtTheSameSpotOnFailure() async {
        let repo = FlakyNotifications([notification("a"), notification("b"), notification("c")])
        let model = makeModel(repo)
        var events: [NotificationsEvent] = []
        model.onEvent = { events.append($0) }
        let task = Task { await model.start() }
        await wait { !model.uiState.loading }
        repo.failWrites = true
        model.delete(model.uiState.notifications[1])
        #expect(model.uiState.notifications.map(\.id) == ["a", "c"])
        await wait { !events.isEmpty }
        #expect(model.uiState.notifications.map(\.id) == ["a", "b", "c"])
        #expect(model.uiState.total == 3)
        task.cancel()
    }

    @Test func clearAll() async {
        let repo = FlakyNotifications([notification("a"), notification("b")])
        let model = makeModel(repo)
        var events: [NotificationsEvent] = []
        model.onEvent = { events.append($0) }
        let task = Task { await model.start() }
        await wait { !model.uiState.loading }
        model.clearAll()
        #expect(model.uiState.notifications.isEmpty)
        #expect(model.uiState.nextSkip == nil)
        await wait { !events.isEmpty }
        #expect(events == [.cleared])
        task.cancel()
    }

    @Test func answeringARequestMarksItReadAndSaysSo() async {
        let request = FriendRequest(id: "u-dan", user: dan, direction: .received, createdAt: 0)
        let friends = FakeFriendsRepository(friends: [], requests: [request])
        let repo = FlakyNotifications([notification("n", .friendRequestReceived(user: dan))])
        let model = makeModel(repo, friends: friends)
        var events: [NotificationsEvent] = []
        model.onEvent = { events.append($0) }
        let task = Task { await model.start() }
        await wait { !model.uiState.loading && model.uiState.pendingRequests == ["u-dan"] }
        #expect(model.uiState.requestStatus(for: model.uiState.notifications[0]) == .pending)
        model.answerRequest(model.uiState.notifications[0], accept: true)
        #expect(model.uiState.requestStatus(for: model.uiState.notifications[0]) == .accepted)
        await wait { !events.isEmpty }
        #expect(events == [.requestAccepted])
        task.cancel()
    }

    /// Covered mid-load: the page in flight is dropped, nothing stays stuck on a spinner, and
    /// coming back loads the inbox.
    @Test func leavingMidLoadDropsThePageAndReturningReloads() async {
        let repo = FlakyNotifications([notification("a"), notification("b", read: true)])
        repo.pageDelay = .seconds(60)
        let model = makeModel(repo)
        let shown = Task { await model.start() }
        await wait { model.uiState.loading }
        shown.cancel()
        await shown.value
        #expect(!model.uiState.loading)
        #expect(model.uiState.notifications.isEmpty)
        repo.pageDelay = .zero
        let back = Task { await model.start() }
        await wait { model.uiState.notifications.count == 2 }
        #expect(model.uiState.notifications.map(\.id) == ["a", "b"])
        #expect(!model.uiState.loading)
        back.cancel()
    }

    /// Back from a pushed profile: the inbox catches up on what it missed (it doesn't follow
    /// `changes` while covered) without blanking: the list stays up the whole time, no spinner.
    @Test func returningRefreshesQuietly() async {
        let repo = FlakyNotifications([notification("a"), notification("b", read: true)])
        let model = makeModel(repo)
        let shown = Task { await model.start() }
        await wait { !model.uiState.loading && model.uiState.notifications.count == 2 }
        model.setUnreadOnly(false)
        shown.cancel()
        await shown.value
        repo.pageDelay = .milliseconds(100)
        let back = Task { await model.start() }
        await Task.yield()
        #expect(model.uiState.notifications.map(\.id) == ["a", "b"])
        #expect(!model.uiState.failed)
        await wait { !model.uiState.loading }
        #expect(model.uiState.notifications.map(\.id) == ["a", "b"])
        back.cancel()
    }

    /// Android follows `changes` for the ViewModel's lifetime; iOS stops while a pushed screen
    /// covers the inbox, so it catches up on return. A notification read elsewhere meanwhile
    /// (a push tap, another device) shows as read once the inbox is back.
    @Test func changesMadeWhileCoveredShowOnReturn() async throws {
        let repo = FlakyNotifications([notification("a"), notification("b", read: true)])
        let model = makeModel(repo)
        let shown = Task { await model.start() }
        await wait { !model.uiState.loading && model.uiState.notifications.count == 2 }
        #expect(model.uiState.notifications[0].isRead == false)
        shown.cancel()
        await shown.value
        _ = try await repo.base.markRead(id: "a")
        #expect(model.uiState.notifications[0].isRead == false)
        let back = Task { await model.start() }
        await wait { model.uiState.notifications.first?.isRead == true }
        #expect(model.uiState.notifications.map(\.isRead) == [true, true])
        back.cancel()
    }
}
