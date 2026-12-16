import Foundation
import HydraModel
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

@Suite struct NetworkNotificationsRepositoryTests {
    private let fixture = MediaFixture()
    private let signals = SignalHub<Void>(buffer: 1)
    private let countBox = CountBox(value: 3)

    private func repository(signedIn: Bool = true) -> NetworkNotificationsRepository {
        let session = signedIn ? fixture.session : TestSession(signedIn: false)
        return NetworkNotificationsRepository(api: fixture.server.api, session: session, notificationSignals: { signals.stream() })
    }

    private func routes() {
        let box = countBox
        fixture.server.on("/profile/notifications/count") { _ in .json(#"{"count":\#(box.get())}"#) }
        fixture.server.on("/profile/notifications/n1/read", method: "PATCH", json: "{}")
        fixture.server.on("/profile/notifications/all/read", method: "PATCH", json: "{}")
        fixture.server.on("/profile/notifications/n1", method: "DELETE", json: "{}")
        fixture.server.on("/profile/notifications/all", method: "DELETE", json: "{}")
    }

    private final class CountBox: Sendable {
        private let state: Mutex<Int>
        init(value: Int) { state = Mutex(value) }
        func get() -> Int { state.withLock { $0 } }
        func set(_ value: Int) { state.withLock { $0 = value } }
    }

    @Test func signingInLoadsTheUnreadCountAndSigningOutClearsIt() async throws {
        routes()
        let repository = repository()
        try await waitUntil { repository.currentUnreadCount == 3 }

        fixture.session.state.send(false)
        try await waitUntil { repository.currentUnreadCount == 0 }
    }

    @Test func signedOutNothingIsRequested() async throws {
        routes()
        let repository = repository(signedIn: false)
        try await repository.refreshCount()
        #expect(repository.currentUnreadCount == 0)
        #expect(fixture.server.requests(path: "/profile/notifications/count").isEmpty)
    }

    @Test func pageMapsTheInboxAndPaginates() async throws {
        routes()
        fixture.server.on("/profile/notifications") { _ in
            .json(#"""
            {"notifications":[
              {"id":"n1","type":"FRIEND_REQUEST_RECEIVED","variables":{"senderId":"U1","senderDisplayName":"Kael"},"pictureUrl":"https://p/k.png","isRead":false,"createdAt":"2024-05-01T10:00:00Z"},
              {"id":"n2","type":"SOMETHING_NEW","createdAt":"nope"}],
             "pagination":{"total":5,"take":2,"skip":2,"hasMore":true}}
            """#)
        }
        let page = try await repository().page(skip: 2, take: 2, unreadOnly: true)

        let request = try #require(fixture.server.requests(path: "/profile/notifications").first)
        #expect(request.query("take") == "2")
        #expect(request.query("skip") == "2")
        #expect(request.query("filter") == "unread")
        #expect(page.total == 5)
        #expect(page.nextSkip == 4)
        #expect(page.notifications[0].kind == .friendRequestReceived(user: UserSummary(id: "U1", displayName: "Kael", avatarUrl: "https://p/k.png", isCloudSubscriber: false)))
        #expect(!page.notifications[0].isRead)
        #expect(page.notifications[0].createdAt == 1_714_557_600_000)
        #expect(page.notifications[1].kind == .other(type: "SOMETHING_NEW"))
        #expect(page.notifications[1].createdAt == 0)
    }

    @Test func theLastPageHasNoNextSkip() async throws {
        routes()
        fixture.server.on("/profile/notifications", json: #"{"notifications":[],"pagination":{"total":0,"hasMore":true}}"#)
        let page = try await repository().page(skip: 0)
        #expect(page.nextSkip == nil)
        #expect(fixture.server.requests(path: "/profile/notifications").first?.query("take") == "20")
        #expect(fixture.server.requests(path: "/profile/notifications").first?.query("filter") == nil)
    }

    @Test func badgeTitlesComeFromTheBadgesEndpointOncePerLocale() async throws {
        routes()
        fixture.server.on("/badges", json: #"[{"name":"gold","title":"Gold Star"},{"name":"plain","title":" "}]"#)
        fixture.server.on("/profile/notifications", json: #"""
        {"notifications":[{"id":"a","type":"BADGE_RECEIVED","variables":{"badgeName":"gold"}},
                          {"id":"b","type":"BADGE_RECEIVED","variables":{"badgeName":"plain"}},
                          {"id":"c","type":"BADGE_RECEIVED","variables":{"badgeName":"missing"}},
                          {"id":"d","type":"BADGE_RECEIVED"}],
         "pagination":{"total":4,"hasMore":false}}
        """#)
        let repository = repository()
        let first = try await repository.page(skip: 0)
        _ = try await repository.page(skip: 0)

        #expect(first.notifications.map(\.kind) == [
            .badgeReceived(badgeTitle: "Gold Star"), .badgeReceived(badgeTitle: "plain"),
            .badgeReceived(badgeTitle: "missing"), .other(type: "BADGE_RECEIVED"),
        ])
        #expect(fixture.server.requests(path: "/badges").count == 1)
    }

    @Test func aFailedBadgeLoadStillShowsThePage() async throws {
        routes()
        fixture.server.on("/profile/notifications", json: #"{"notifications":[{"id":"a","type":"BADGE_RECEIVED","variables":{"badgeName":"gold"}}]}"#)
        let page = try await repository().page(skip: 0)
        #expect(page.notifications[0].kind == .badgeReceived(badgeTitle: "gold"))
    }

    @Test func markingOneReadCountsDownThenRefreshes() async throws {
        routes()
        let repository = repository()
        try await waitUntil { repository.currentUnreadCount == 3 }
        countBox.set(1)

        #expect(try await repository.markRead(id: "n1"))
        #expect(repository.currentUnreadCount == 1)
        #expect(fixture.server.requests(method: "PATCH", path: "/profile/notifications/n1/read").first?.json["id"] as? String == "n1")
    }

    @Test func aFailedMarkReadLeavesTheCount() async throws {
        routes()
        let repository = repository()
        try await waitUntil { repository.currentUnreadCount == 3 }
        #expect(try await repository.markRead(id: "gone") == false)
        #expect(repository.currentUnreadCount == 3)
    }

    @Test func markAllReadAndClearAllZeroTheCount() async throws {
        routes()
        let repository = repository()
        try await waitUntil { repository.currentUnreadCount == 3 }
        #expect(try await repository.markAllRead())
        #expect(repository.currentUnreadCount == 0)

        countBox.set(2)
        try await repository.refreshCount()
        #expect(repository.currentUnreadCount == 2)
        #expect(try await repository.clearAll())
        #expect(repository.currentUnreadCount == 0)
    }

    @Test func deletingAnUnreadOneCountsDownButReadOnesDont() async throws {
        routes()
        let repository = repository()
        try await waitUntil { repository.currentUnreadCount == 3 }
        #expect(try await repository.delete(id: "n1", wasUnread: false))
        #expect(repository.currentUnreadCount == 3)
        #expect(try await repository.delete(id: "n1", wasUnread: true))
        #expect(repository.currentUnreadCount == 2)
        #expect(try await repository.delete(id: "missing", wasUnread: true) == false)
        #expect(repository.currentUnreadCount == 2)
    }

    @Test func aRealtimeSignalRefreshesTheCountAndTellsListeners() async throws {
        routes()
        let repository = repository()
        try await waitUntil { repository.currentUnreadCount == 3 }
        let changes = Collected(repository.changes())
        try await Task.sleep(for: .milliseconds(50))

        countBox.set(4)
        signals.emit()
        try await waitUntil { repository.currentUnreadCount == 4 && changes.values.count == 1 }
    }

    @Test func fromPushUsesTheSentVariablesAndTolerateBrokenJson() async throws {
        routes()
        let repository = repository()
        let notification = try await repository.fromPush(
            id: "p1", type: "REVIEW_UPVOTE",
            variablesJson: #"{"shop":"steam","objectId":"10","reviewId":"R1","gameTitle":"Doom","upvoteCount":7}"#,
            pictureUrl: nil, url: nil
        )
        #expect(notification.kind == .reviewUpvoted(gameId: "steam:10", gameTitle: "Doom", reviewId: "R1", count: 7))
        #expect(!notification.isRead)
        #expect(notification.id == "p1")

        let broken = try await repository.fromPush(id: "p2", type: "REVIEW_UPVOTE", variablesJson: "{nope", pictureUrl: nil, url: nil)
        #expect(broken.kind == .other(type: "REVIEW_UPVOTE"))
        #expect(fixture.server.requests(path: "/badges").isEmpty)
    }

    @Test func fromPushLooksUpBadgeTitles() async throws {
        routes()
        fixture.server.on("/badges", json: #"[{"name":"gold","title":"Gold Star"}]"#)
        let notification = try await repository().fromPush(
            id: "p3", type: "BADGE_RECEIVED", variablesJson: #"{"badgeName":"gold"}"#, pictureUrl: nil, url: nil
        )
        #expect(notification.kind == .badgeReceived(badgeTitle: "Gold Star"))
    }

    // MARK: Mapping

    private func map(_ type: String, _ variables: JSONObject = [:], url: String? = nil, picture: String? = nil) -> NotificationKind {
        NotificationDTO(id: "x", type: type, variables: variables, pictureUrl: picture, url: url).toModel(badgeTitles: [:]).kind
    }

    @Test func friendAndReviewKindsNeedTheirIds() {
        #expect(map("FRIEND_REQUEST_ACCEPTED", ["accepterId": .string("U2")]) ==
            .friendRequestAccepted(user: UserSummary(id: "U2", displayName: "", avatarUrl: nil, isCloudSubscriber: false)))
        #expect(map("FRIEND_REQUEST_ACCEPTED") == .other(type: "FRIEND_REQUEST_ACCEPTED"))
        let review: JSONObject = ["shop": .string("steam"), "objectId": .int(10), "reviewId": .string("R"), "answerAuthorDisplayName": .string("Kael")]
        #expect(map("REVIEW_ANSWER", review) == .reviewReplied(gameId: "steam:10", gameTitle: "", reviewId: "R", authorName: "Kael"))
        #expect(map("REVIEW_ANSWER_UPVOTE", review.merging(["upvoteCount": .string("3")]) { $1 }) ==
            .replyUpvoted(gameId: "steam:10", gameTitle: "", reviewId: "R", count: 3))
        #expect(map("REVIEW_UPVOTE", ["shop": .string("steam")]) == .other(type: "REVIEW_UPVOTE"))
    }

    @Test func numbersAreReadLeniently() {
        let base: JSONObject = ["shop": .string("steam"), "objectId": .string("1"), "reviewId": .string("R")]
        func count(_ value: JSONValue) -> NotificationKind {
            map("REVIEW_UPVOTE", base.merging(["upvoteCount": value]) { $1 })
        }
        #expect(count(.int(4)) == .reviewUpvoted(gameId: "steam:1", gameTitle: "", reviewId: "R", count: 4))
        #expect(count(.string("5")) == .reviewUpvoted(gameId: "steam:1", gameTitle: "", reviewId: "R", count: 5))
        #expect(count(.double(2.5)) == .reviewUpvoted(gameId: "steam:1", gameTitle: "", reviewId: "R", count: 0))
        #expect(count(.null) == .reviewUpvoted(gameId: "steam:1", gameTitle: "", reviewId: "R", count: 0))
    }

    @Test func souvenirAndScreenshotKindsReadTheLink() {
        let link = "https://hydra.example/x?userId=U9&screenshot=S3"
        #expect(map("SOUVENIR_LIKE", ["gameTitle": .string("Doom"), "achievementName": .string("A"), "likeCount": .int(2), "souvenirId": .string("V")], url: link) ==
            .souvenirLiked(gameTitle: "Doom", achievementName: "A", count: 2, ownerId: "U9", souvenirId: "V"))
        #expect(map("SOUVENIR_LIKE", ["primaryAchievementName": .string("P"), "achievementName": .string("A")]) ==
            .souvenirLiked(gameTitle: "", achievementName: "P", count: 0, ownerId: nil, souvenirId: nil))
        #expect(map("SCREENSHOT_LIKE", ["likeCount": .int(1)], url: link) ==
            .screenshotLiked(gameTitle: nil, count: 1, target: ScreenshotTarget(ownerId: "U9", screenshotId: "S3")))
        #expect(map("SCREENSHOT_COMMENT", ["commenterDisplayName": .string("Kael"), "screenshotId": .string("FALLBACK")], url: "hydra://s?userId=U9") ==
            .screenshotCommented(gameTitle: nil, commenterName: "Kael", target: ScreenshotTarget(ownerId: "U9", screenshotId: "FALLBACK")))
        #expect(map("SCREENSHOT_COMMENT_UPVOTE", ["upvoteCount": .int(6)]) == .screenshotCommentUpvoted(gameTitle: nil, count: 6, target: nil))
    }

    @Test func giftAndRetroAchievementsKinds() {
        #expect(map("CLOUD_GIFT_RECEIVED", ["buyerDisplayName": .string("Kael"), "durationMonths": .int(3), "giftId": .string("G")]) ==
            .cloudGiftReceived(buyerName: "Kael", months: 3, giftId: "G"))
        #expect(map("RETROACHIEVEMENTS_SYNC_FAILED", ["shop": .string("launchbox"), "objectId": .string("5"), "gameTitle": .string("Zelda")]) ==
            .retroAchievementsSyncFailed(gameId: "launchbox:5", gameTitle: "Zelda"))
        #expect(map("RETROACHIEVEMENTS_CREDENTIALS_INVALID") == .retroAchievementsCredentialsInvalid)
        #expect(map("RETROACHIEVEMENTS_CREDENTIALS_RESTORED") == .retroAchievementsCredentialsRestored)
    }

    @Test func queryParametersFollowAndroidsUri() {
        #expect(hierarchicalQueryParameter("https://h/p?a=1&userId=U%201&c=d#frag", "userId") == "U 1")
        #expect(hierarchicalQueryParameter("https://h/p?userId=a+b", "userId") == "a b")
        #expect(hierarchicalQueryParameter("hydra://screenshot?userId=U", "userId") == "U")
        #expect(hierarchicalQueryParameter("/relative?userId=U", "userId") == "U")
        #expect(hierarchicalQueryParameter("https://h/p?userId=U#userId=other", "userId") == "U")
        #expect(hierarchicalQueryParameter("https://h/p?x=1", "userId") == nil)
        #expect(hierarchicalQueryParameter("https://h/p", "userId") == nil)
        // An opaque URI such as mailto: has no query to read.
        #expect(hierarchicalQueryParameter("mailto:a@b?userId=U", "userId") == nil)
    }
}
