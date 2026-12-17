import Foundation
import HydraModel
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

@Suite struct NetworkScreenshotsRepositoryTests {
    private let fixture = MediaFixture(features: [FeatureFlags.screenshots, FeatureFlags.screenshotComments])

    private func repository() -> NetworkScreenshotsRepository {
        NetworkScreenshotsRepository(api: fixture.server.api, account: fixture.account, featureFlags: fixture.flags)
    }

    private static func shot(_ id: String, owner: String = "U1", sensitive: Bool = false, extra: String = "") -> String {
        #"{"id":"\#(id)","owner":{"id":"\#(owner)","displayName":"O"},"imageUrl":"https://i/\#(id).png","shop":"steam","objectId":"10","isSensitive":\#(sensitive)\#(extra)}"#
    }

    @Test func featuresFollowTheFlags() async throws {
        let repository = repository()
        try await waitUntil { repository.currentFeatures == ScreenshotFeatures(enabled: true, comments: true) }

        let only = MediaFixture(features: [FeatureFlags.screenshotComments])
        let other = NetworkScreenshotsRepository(api: only.server.api, account: only.account, featureFlags: only.flags)
        try await waitUntil { only.flags.currentEnabled == [FeatureFlags.screenshotComments] }
        #expect(other.currentFeatures == ScreenshotFeatures(enabled: false, comments: false))
    }

    @Test func userScreenshotsMapAndHideWithheldOnes() async throws {
        try await fixture.settled()
        fixture.server.on("/users/U1/screenshots", json: #"""
        {"items":[\#(Self.shot("a", extra: #","thumbnailUrl":"https://t/a.png","description":" ","visibility":"FRIENDS","moderationStatus":"PENDING""#)),
                  \#(Self.shot("b", sensitive: true)), \#(Self.shot("m", owner: "Me000001", sensitive: true))],
         "total":3,"hiddenReason":"PRIVATE","nextCursor":"c2"}
        """#)
        let page = try await repository().userScreenshots(
            userId: "U1", sort: .top, game: ScreenshotGameFilter(shop: "steam", objectId: "10", title: nil, iconUrl: nil, count: 0), cursor: "c1"
        )
        #expect(page.screenshots.map(\.id) == ["a", "m"])
        #expect(page.screenshots[0].thumbnailUrl == "https://t/a.png")
        #expect(page.screenshots[0].description == nil)
        #expect(page.screenshots[0].visibility == .friendsOnly)
        #expect(page.screenshots[0].moderation == .pending)
        #expect(page.screenshots[1].isMine)
        #expect(page.hidden == .private)
        let request = try #require(fixture.server.requests(path: "/users/U1/screenshots").first)
        #expect(request.query("sort") == "top" && request.query("cursor") == "c1")
        #expect(request.query("shop") == "steam" && request.query("objectId") == "10")
    }

    @Test func aPageWithWithheldOnesPullsMoreUntilFullOrFiveRequests() async throws {
        try await fixture.settled()
        let calls = Mutex(0)
        fixture.server.on("/games/steam/10/screenshots") { _ in
            let n = calls.withLock { $0 += 1; return $0 }
            return .json(#"{"items":[\#(Self.shot("s\(n)", sensitive: true))],"nextCursor":"c\#(n + 1)"}"#)
        }
        let page = try await repository().gameScreenshots(gameId: "steam:10", sort: .recent, cursor: nil)
        #expect(page.screenshots.isEmpty)
        #expect(calls.withLock { $0 } == 5)
        #expect(page.nextCursor == "c6")
    }

    @Test func pagingMergesDistinctScreenshots() async throws {
        let first = #"{"items":[\#(Self.shot("a")),\#(Self.shot("x", sensitive: true))],"nextCursor":"n"}"#
        let second = #"{"items":[\#(Self.shot("a")),\#(Self.shot("b"))],"total":9}"#
        let page = try await visibleScreenshotPage(cursor: nil, viewerId: nil) { cursor in
            try HydraJSON.decoder().decode(ScreenshotPageDTO.self, from: Data((cursor == nil ? first : second).utf8))
        }
        #expect(page.screenshots.map(\.id) == ["a", "b"])
        #expect(page.total == 9)
        #expect(page.nextCursor == nil)
    }

    @Test func forbiddenAndMissingAreNotFound() async throws {
        fixture.server.on("/users/U1/screenshots", status: 403, json: "{}")
        fixture.server.on("/users/U2/screenshots/games", status: 404, json: "{}")
        fixture.server.on("/users/U3/screenshots/s", status: 500, json: "{}")
        let repository = repository()
        await #expect(throws: NotFoundError.self) { try await repository.userScreenshots(userId: "U1", sort: .recent, game: nil, cursor: nil) }
        await #expect(throws: NotFoundError.self) { try await repository.userScreenshotGames(userId: "U2") }
        await #expect(throws: APIError.self) { try await repository.screenshot(ownerId: "U3", screenshotId: "s") }
    }

    @Test func aSensitiveScreenshotIsWithheldAndAViewedOneIsCached() async throws {
        try await fixture.settled()
        fixture.server.on("/users/U1/screenshots/bad", json: Self.shot("bad", sensitive: true))
        fixture.server.on("/users/U1/screenshots/ok", json: Self.shot("ok"))
        let repository = repository()
        await #expect(throws: ContentWithheldError.self) { try await repository.screenshot(ownerId: "U1", screenshotId: "bad") }
        #expect(repository.cached(ownerId: "U1", screenshotId: "ok") == nil)
        let loaded = try await repository.screenshot(ownerId: "U1", screenshotId: "ok")
        #expect(repository.cached(ownerId: "U1", screenshotId: "ok") == loaded)
    }

    @Test func theCacheIsPerViewerAndEvictsTheOldest() async throws {
        let signedOut = MediaFixture(signedIn: false)
        let repository = NetworkScreenshotsRepository(api: signedOut.server.api, account: signedOut.account, featureFlags: signedOut.flags)
        let sample = try HydraJSON.decoder().decode(ScreenshotDTO.self, from: Data(Self.shot("0").utf8)).toModel(myId: nil)
        for index in 0...300 {
            var copy = sample
            copy.id = "id\(index)"
            repository.publish(screenshot: copy)
        }
        #expect(repository.cached(ownerId: "U1", screenshotId: "id0") == nil)
        #expect(repository.cached(ownerId: "U1", screenshotId: "id1") != nil)
        #expect(repository.cached(ownerId: "U1", screenshotId: "id300") != nil)
    }

    @Test func publishTellsListeners() async throws {
        let repository = repository()
        let changes = Collected(repository.changes)
        try await Task.sleep(for: .milliseconds(50))
        let shot = try HydraJSON.decoder().decode(ScreenshotDTO.self, from: Data(Self.shot("p").utf8)).toModel(myId: nil)
        repository.publish(screenshot: shot)
        try await waitUntil { changes.values == [.updated(screenshot: shot)] }
    }

    @Test func myGameScreenshotsNeedASignIn() async throws {
        let out = MediaFixture(signedIn: false)
        let repository = NetworkScreenshotsRepository(api: out.server.api, account: out.account, featureFlags: out.flags)
        #expect(try await repository.myGameScreenshots(gameId: "steam:10", cursor: nil) == nil)

        try await fixture.settled()
        fixture.server.on("/users/Me000001/screenshots", json: #"{"items":[]}"#)
        _ = try await self.repository().myGameScreenshots(gameId: "steam:10", cursor: nil)
        let request = try #require(fixture.server.requests(path: "/users/Me000001/screenshots").first)
        #expect(request.query("sort") == "recent" && request.query("shop") == "steam" && request.query("objectId") == "10")
    }

    @Test func likesReturnTheNewCountOrNil() async throws {
        fixture.server.on("/users/U1/screenshots/a/like", method: "PUT", json: #"{"likeCount":4,"likedByMe":true}"#)
        let repository = repository()
        #expect(try await repository.setLiked(ownerId: "U1", screenshotId: "a", liked: true) == ScreenshotLike(likes: 4, likedByMe: true))
        #expect(try await repository.setLiked(ownerId: "U1", screenshotId: "a", liked: false) == nil)
    }

    @Test func reportsMapStatuses() async throws {
        fixture.server.on("/users/U1/screenshots/ok/report", method: "POST", json: "{}")
        fixture.server.on("/users/U1/screenshots/dup/report", method: "POST", status: 409, json: "{}")
        fixture.server.on("/users/U1/screenshots/slow/report", method: "POST", status: 429, json: "{}")
        let repository = repository()
        #expect(try await repository.report(ownerId: "U1", screenshotId: "ok", reason: .notGameScreenshot, description: " ") == .sent)
        let body = fixture.server.requests(path: "/users/U1/screenshots/ok/report").first?.json
        #expect(body?["reason"] as? String == "not_game_screenshot")
        #expect(body?["description"] == nil)
        #expect(try await repository.report(ownerId: "U1", screenshotId: "dup", reason: .spam, description: "") == .alreadyReported)
        #expect(try await repository.report(ownerId: "U1", screenshotId: "slow", reason: .spam, description: "") == .rateLimited)
        #expect(try await repository.report(ownerId: "U1", screenshotId: "none", reason: .spam, description: "") == .failed)
    }

    @Test func editingSendsTrimmedFieldsAndReadsModeration() async throws {
        try await fixture.settled()
        fixture.server.on("/profile/screenshots/a", method: "PATCH", json: Self.shot("a", owner: "Me000001", extra: #","textModeration":{"description":"hidden","title":"ok"}"#))
        let repository = repository()
        let original = try HydraJSON.decoder().decode(ScreenshotDTO.self, from: Data(Self.shot("a").utf8)).toModel(myId: nil)
        let result = try await repository.update(screenshot: original, edit: ScreenshotEdit(description: " hi ", visibility: .friendsOnly, customGameTitle: "   "))
        guard case let .saved(saved, descriptionHidden, titleHidden) = result else { Issue.record("not saved"); return }
        #expect(saved.isMine && descriptionHidden && !titleHidden)
        let body = try #require(fixture.server.requests(method: "PATCH", path: "/profile/screenshots/a").first?.json)
        #expect(body["description"] as? String == "hi")
        #expect(body["visibility"] as? String == "FRIENDS")
        #expect(body["customGameTitle"] is NSNull)
        #expect(body["isSpoiler"] == nil)
    }

    @Test func editingFailureModes() async throws {
        fixture.server.on("/profile/screenshots/slow", method: "PATCH", status: 429, json: "{}")
        let repository = repository()
        let shot = try HydraJSON.decoder().decode(ScreenshotDTO.self, from: Data(Self.shot("slow").utf8)).toModel(myId: nil)
        #expect(try await repository.update(screenshot: shot, edit: ScreenshotEdit()) == .rateLimited)
        var other = shot
        other.id = "gone"
        #expect(try await repository.update(screenshot: other, edit: ScreenshotEdit()) == .failed)
    }

    @Test func deletingDropsTheCacheAndAnnounces() async throws {
        fixture.server.on("/profile/screenshots/a", method: "DELETE", json: "{}")
        let repository = repository()
        let shot = try HydraJSON.decoder().decode(ScreenshotDTO.self, from: Data(Self.shot("a").utf8)).toModel(myId: nil)
        repository.publish(screenshot: shot)
        let changes = Collected(repository.changes)
        try await Task.sleep(for: .milliseconds(50))
        #expect(try await repository.delete(screenshotId: "a"))
        #expect(repository.cached(ownerId: "U1", screenshotId: "a") == nil)
        try await waitUntil { changes.values == [.deleted(screenshotId: "a")] }
        #expect(try await repository.delete(screenshotId: "missing") == false)
    }

    @Test func clearingAGameReportsTheCountOrWhyNot() async throws {
        try await fixture.settled()
        let repository = repository()
        fixture.server.on("/profile/screenshots", method: "DELETE") { request in
            switch request.query("objectId") {
            case "10": .json(#"{"deleted":4}"#)
            case "11": .json(#"{"message":"screenshots/game-deletion-rate-limited"}"#, status: 400)
            case "12": .json("{}", status: 429)
            default: .json("{}", status: 500)
            }
        }
        let shot = try HydraJSON.decoder().decode(ScreenshotDTO.self, from: Data(Self.shot("a").utf8)).toModel(myId: nil)
        repository.publish(screenshot: shot)
        let changes = Collected(repository.changes)
        try await Task.sleep(for: .milliseconds(50))
        #expect(try await repository.deleteMyGameScreenshots(gameId: "steam:10") == .deleted(count: 4))
        #expect(repository.cached(ownerId: "U1", screenshotId: "a") == nil)
        try await waitUntil { changes.values == [.gameCleared(ownerId: "Me000001", gameId: "steam:10", count: 4)] }
        #expect(try await repository.deleteMyGameScreenshots(gameId: "steam:11") == .rateLimited)
        #expect(try await repository.deleteMyGameScreenshots(gameId: "steam:12") == .rateLimited)
        #expect(try await repository.deleteMyGameScreenshots(gameId: "steam:13") == .failed)
    }

    @Test func commentsMapAndPage() async throws {
        fixture.server.on("/users/U1/screenshots/a/comments", json: #"""
        {"items":[{"id":"c1","bodyHtml":"<p>hi</p>","createdAt":5,"author":{"id":"A","displayName":"Ann","backgroundImageUrl":"https://b"},
                   "upvotes":2,"myVote":"UPVOTE","canDelete":true}],"total":7,"nextCursor":"n"}
        """#)
        let page = try await repository().comments(ownerId: "U1", screenshotId: "a", sort: .top, cursor: "k")
        #expect(page.total == 7 && page.nextCursor == "n")
        let comment = page.comments[0]
        #expect(comment.author.isCloudSubscriber && comment.authorBannerUrl == "https://b")
        #expect(comment.votes == VoteTally(upvotes: 2, downvotes: 0, myVote: .up))
        #expect(comment.canDelete && !comment.isOwn)
        let request = try #require(fixture.server.requests(path: "/users/U1/screenshots/a/comments").first)
        #expect(request.query("sort") == "top" && request.query("cursor") == "k")
    }

    @Test func postingCommentsMapsResults() async throws {
        fixture.server.on("/users/U1/screenshots/a/comments", method: "POST", json: #"{"id":"c","author":{"id":"A"},"moderation":"hidden"}"#)
        fixture.server.on("/users/U1/screenshots/b/comments", method: "POST", status: 403, json: "{}")
        fixture.server.on("/users/U1/screenshots/c/comments", method: "POST", status: 429, json: "{}")
        fixture.server.on("/users/U1/screenshots/a/comments/c", method: "PATCH", json: #"{"id":"c","author":{"id":"A"},"isHidden":false}"#)
        let repository = repository()
        guard case let .posted(comment, hidden) = try await repository.postComment(ownerId: "U1", screenshotId: "a", bodyHtml: "<p>x</p>") else {
            Issue.record("not posted"); return
        }
        #expect(comment.id == "c" && hidden)
        #expect(fixture.server.requests(method: "POST", path: "/users/U1/screenshots/a/comments").first?.json["bodyHtml"] as? String == "<p>x</p>")
        #expect(try await repository.postComment(ownerId: "U1", screenshotId: "b", bodyHtml: "x") == .notAllowed)
        #expect(try await repository.postComment(ownerId: "U1", screenshotId: "c", bodyHtml: "x") == .rateLimited)
        #expect(try await repository.postComment(ownerId: "U1", screenshotId: "d", bodyHtml: "x") == .failed)
        guard case let .posted(_, editedHidden) = try await repository.editComment(ownerId: "U1", screenshotId: "a", commentId: "c", bodyHtml: "y") else {
            Issue.record("not edited"); return
        }
        #expect(!editedHidden)
    }

    @Test func commentDeletesVotesAndReports() async throws {
        fixture.server.on("/users/U1/screenshots/a/comments/c", method: "DELETE", json: "{}")
        fixture.server.on("/users/U1/screenshots/a/comments/c/downvote", method: "PUT", json: #"{"upvotes":1,"downvotes":2,"myVote":"DOWNVOTE"}"#)
        fixture.server.on("/users/U1/screenshots/a/comments/c/report", method: "POST", status: 409, json: "{}")
        let repository = repository()
        #expect(try await repository.deleteComment(ownerId: "U1", screenshotId: "a", commentId: "c"))
        #expect(try await repository.deleteComment(ownerId: "U1", screenshotId: "a", commentId: "zz") == false)
        #expect(try await repository.voteComment(ownerId: "U1", screenshotId: "a", commentId: "c", vote: .down) == VoteTally(upvotes: 1, downvotes: 2, myVote: .down))
        #expect(try await repository.voteComment(ownerId: "U1", screenshotId: "a", commentId: "c", vote: .up) == nil)
        #expect(try await repository.reportComment(ownerId: "U1", screenshotId: "a", commentId: "c", reason: .hate, description: "") == .alreadyReported)
    }
}
