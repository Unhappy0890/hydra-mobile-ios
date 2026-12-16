#if DEBUG
import Foundation
import HydraData
import HydraModel
import HydraUI

/// `-HydraOpen screenshots.<state>` / `screenshot.<state>` (Debug only): data and taps the default
/// fakes can't give. Both entry screens swap in the same seeded repository, so a grid opened with
/// one of these states and the screenshot it opens agree. States are listed on the entry screens.
enum ScreenshotsDebug {
    static var state: String? { DebugOpen.states.first { $0.hasPrefix("screenshot") } }

    /// The states that need `seeded` rather than the app's repository.
    private static let seededStates: Set<String> = [
        "screenshots.rich", "screenshots.mine", "screenshots.open", "screenshots.spoilers",
        "screenshot.comments", "screenshot.typing", "screenshot.editComment", "screenshot.reportComment", "screenshot.browse",
    ]

    static func repository(replacing repository: any ScreenshotsRepository) -> any ScreenshotsRepository {
        guard let state, seededStates.contains(state) else { return repository }
        return seeded
    }

    /// Mine across three days (Today, Yesterday, a date), community with spoilers and stats,
    /// and comments on `s-1` from its owner, a friend with a banner, an edited one and a hidden one.
    /// `screenshots.spoilers` pages the community feed four at a time, the first page all spoilers.
    static let seeded: any ScreenshotsRepository = {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let day: Int64 = 24 * 60 * 60 * 1000
        func shot(_ id: String, _ owner: UserSummary, _ game: Game, daysAgo: Int64, likes: Int = 0, comments: Int = 0, spoiler: Bool = false) -> Screenshot {
            var shot = FakeData.screenshot(id, owner: owner, game: game, likes: likes, isMine: owner.id == FakeData.me.id)
            shot.capturedAt = now - daysAgo * day - 3_600_000
            shot.createdAt = shot.capturedAt
            shot.comments = comments
            shot.isSpoiler = spoiler
            if spoiler { shot.description = "The ending" }
            return shot
        }
        let witcher = FakeData.witcher
        var screenshots = [
            shot("s-1", FakeData.me, witcher, daysAgo: 0, likes: 4, comments: 4),
            shot("s-4", FakeData.me, witcher, daysAgo: 0, likes: 1),
            shot("s-5", FakeData.me, witcher, daysAgo: 1, likes: 12, comments: 2),
            shot("s-6", FakeData.me, witcher, daysAgo: 6),
            shot("s-3", FakeData.bruno, witcher, daysAgo: 2, likes: 1),
            shot("s-7", FakeData.ana, witcher, daysAgo: 3, likes: 28, comments: 7),
            shot("s-8", FakeData.carla, witcher, daysAgo: 4, likes: 3, spoiler: true),
        ]
        if state == "screenshots.spoilers" {
            screenshots = (0..<4).map { shot("sp-\($0)", FakeData.ana, witcher, daysAgo: Int64($0), spoiler: true) }
                + (4..<10).map { shot("sp-\($0)", FakeData.bruno, witcher, daysAgo: Int64($0), likes: $0) }
        }
        let banner = FakeData.hades.heroUrl
        func comment(_ id: String, _ author: UserSummary, _ text: String, minutesAgo: Int64, up: Int = 0, edited: Bool = false, hidden: Bool = false, banner: String? = nil) -> ScreenshotComment {
            let own = author.id == FakeData.me.id
            return ScreenshotComment(
                id: id, bodyHtml: "<p>\(text)</p>", createdAt: now - minutesAgo * 60_000, editedAt: edited ? now - 60_000 : nil,
                author: author, authorBannerUrl: banner, votes: VoteTally(upvotes: up, downvotes: 0, myVote: nil),
                isHidden: hidden, isOwn: own, canDelete: own
            )
        }
        let comments = [
            "\(FakeData.me.id)/s-1": [
                comment("c-1", FakeData.ana, "The light on the water here is unreal. Which graphics preset is this?", minutesAgo: 12, up: 5, banner: banner),
                comment("c-2", FakeData.me, "Ultra with the next-gen patch, and a bit of luck with the weather.", minutesAgo: 9, up: 2, edited: true),
                comment("c-3", FakeData.bruno, "Velen at dusk is the best part of the game.", minutesAgo: 6),
                comment("c-4", FakeData.me, "Thanks all!", minutesAgo: 2, hidden: true),
            ],
        ]
        let base = FakeScreenshotsRepository(screenshots: screenshots, comments: comments)
        return state == "screenshots.spoilers" ? PagedScreenshotsRepository(base: base, pageSize: 4) : base
    }()
}

/// The fake, paging the community feed `pageSize` at a time and a little slowly, as the API does.
private final class PagedScreenshotsRepository: ScreenshotsRepository {
    let base: FakeScreenshotsRepository
    let pageSize: Int

    init(base: FakeScreenshotsRepository, pageSize: Int) {
        self.base = base
        self.pageSize = pageSize
    }

    var features: AsyncStream<ScreenshotFeatures> { base.features }
    var currentFeatures: ScreenshotFeatures { base.currentFeatures }
    var changes: AsyncStream<ScreenshotChange> { base.changes }
    func publish(screenshot: Screenshot) { base.publish(screenshot: screenshot) }
    func cached(ownerId: String, screenshotId: String) -> Screenshot? { base.cached(ownerId: ownerId, screenshotId: screenshotId) }

    func gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?) async throws -> ScreenshotPage {
        try await Task.sleep(for: .milliseconds(700))
        let all = try await base.gameScreenshots(gameId: gameId, sort: sort, cursor: nil).screenshots
        let start = cursor.flatMap(Int.init) ?? 0
        let end = min(start + pageSize, all.count)
        return ScreenshotPage(screenshots: Array(all[start..<end]), total: all.count, hidden: nil, nextCursor: end < all.count ? String(end) : nil)
    }

    func userScreenshots(userId: String, sort: ScreenshotSort, game: ScreenshotGameFilter?, cursor: String?) async throws -> ScreenshotPage {
        try await base.userScreenshots(userId: userId, sort: sort, game: game, cursor: cursor)
    }
    func userScreenshotGames(userId: String) async throws -> [ScreenshotGameFilter] { try await base.userScreenshotGames(userId: userId) }
    func screenshot(ownerId: String, screenshotId: String) async throws -> Screenshot { try await base.screenshot(ownerId: ownerId, screenshotId: screenshotId) }
    func myGameScreenshots(gameId: String, cursor: String?) async throws -> ScreenshotPage? { try await base.myGameScreenshots(gameId: gameId, cursor: cursor) }
    func setLiked(ownerId: String, screenshotId: String, liked: Bool) async throws -> ScreenshotLike? {
        try await base.setLiked(ownerId: ownerId, screenshotId: screenshotId, liked: liked)
    }
    func report(ownerId: String, screenshotId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult {
        try await base.report(ownerId: ownerId, screenshotId: screenshotId, reason: reason, description: description)
    }
    func update(screenshot: Screenshot, edit: ScreenshotEdit) async throws -> ScreenshotEditResult { try await base.update(screenshot: screenshot, edit: edit) }
    func delete(screenshotId: String) async throws -> Bool { try await base.delete(screenshotId: screenshotId) }
    func deleteMyGameScreenshots(gameId: String) async throws -> ScreenshotBulkDeleteResult { try await base.deleteMyGameScreenshots(gameId: gameId) }
    func comments(ownerId: String, screenshotId: String, sort: ScreenshotCommentSort, cursor: String?) async throws -> ScreenshotCommentPage {
        try await base.comments(ownerId: ownerId, screenshotId: screenshotId, sort: sort, cursor: cursor)
    }
    func postComment(ownerId: String, screenshotId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        try await base.postComment(ownerId: ownerId, screenshotId: screenshotId, bodyHtml: bodyHtml)
    }
    func editComment(ownerId: String, screenshotId: String, commentId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        try await base.editComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId, bodyHtml: bodyHtml)
    }
    func deleteComment(ownerId: String, screenshotId: String, commentId: String) async throws -> Bool {
        try await base.deleteComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId)
    }
    func voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote) async throws -> VoteTally? {
        try await base.voteComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId, vote: vote)
    }
    func reportComment(ownerId: String, screenshotId: String, commentId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult {
        try await base.reportComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId, reason: reason, description: description)
    }
}
#endif
