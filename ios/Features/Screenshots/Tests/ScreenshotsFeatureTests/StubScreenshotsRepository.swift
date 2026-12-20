import Foundation
import HydraData
import HydraModel
import Synchronization

final class ManualClock {
    private let start = ContinuousClock.now
    var elapsed: Duration = .zero
    var now: ContinuousClock.Instant { start + elapsed }
}

/// A `FakeScreenshotsRepository` whose failures can be switched on, and that pages game screenshots.
final class StubScreenshotsRepository: ScreenshotsRepository {
    struct Failures {
        var setLiked = false
        var list = false
        var screenshot: (any Error)?
        var comments = false
        var postComment: ScreenshotCommentResult?
        var deleteMine: ScreenshotBulkDeleteResult?
        var vote = false
        /// `screenshot` reads the screenshot at once, then answers this much later: a slow quiet refresh.
        var screenshotDelay: Duration?
        /// `myGameScreenshots` answers this much later.
        var mineDelay: Duration?
    }

    let base: FakeScreenshotsRepository
    private let failureState = Mutex(Failures())
    private let pages = Mutex<[[Screenshot]]>([])
    private let fetchCounts = Mutex((screenshot: 0, list: 0))

    /// How many times `screenshot` and the game feeds were fetched.
    var fetches: (screenshot: Int, list: Int) { fetchCounts.withLock { $0 } }

    private let likeCount = Mutex(0)
    var likeRequests: Int { likeCount.withLock { $0 } }

    /// The tests count on the three seeded screenshots and no comments, not the fake's richer default feed.
    init(base: FakeScreenshotsRepository = FakeScreenshotsRepository(screenshots: FakeData.screenshots, comments: [:])) { self.base = base }

    var failures: Failures {
        get { failureState.withLock { $0 } }
        set { failureState.withLock { $0 = newValue } }
    }

    /// When set, `gameScreenshots` serves these pages in order, each pointing at the next.
    func page(_ screenshots: [[Screenshot]]) { pages.withLock { $0 = screenshots } }

    struct Failure: Error {}

    var features: AsyncStream<ScreenshotFeatures> { base.features }
    var currentFeatures: ScreenshotFeatures { base.currentFeatures }
    var changes: AsyncStream<ScreenshotChange> { base.changes }
    func publish(screenshot: Screenshot) { base.publish(screenshot: screenshot) }
    func cached(ownerId: String, screenshotId: String) -> Screenshot? { base.cached(ownerId: ownerId, screenshotId: screenshotId) }
    func userScreenshots(userId: String, sort: ScreenshotSort, game: ScreenshotGameFilter?, cursor: String?) async throws -> ScreenshotPage {
        try await base.userScreenshots(userId: userId, sort: sort, game: game, cursor: cursor)
    }
    func userScreenshotGames(userId: String) async throws -> [ScreenshotGameFilter] { try await base.userScreenshotGames(userId: userId) }

    func screenshot(ownerId: String, screenshotId: String) async throws -> Screenshot {
        fetchCounts.withLock { $0.screenshot += 1 }
        if let error = failures.screenshot { throw error }
        let shot = try await base.screenshot(ownerId: ownerId, screenshotId: screenshotId)
        if let delay = failures.screenshotDelay { try await Task.sleep(for: delay) }
        return shot
    }

    func gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?) async throws -> ScreenshotPage {
        fetchCounts.withLock { $0.list += 1 }
        if failures.list { throw Failure() }
        let paged = pages.withLock { $0 }
        guard !paged.isEmpty else { return try await base.gameScreenshots(gameId: gameId, sort: sort, cursor: cursor) }
        let index = cursor.flatMap(Int.init) ?? 0
        return ScreenshotPage(screenshots: paged[index], total: nil, hidden: nil, nextCursor: index + 1 < paged.count ? String(index + 1) : nil)
    }

    func myGameScreenshots(gameId: String, cursor: String?) async throws -> ScreenshotPage? {
        fetchCounts.withLock { $0.list += 1 }
        if failures.list { throw Failure() }
        if let delay = failures.mineDelay { try await Task.sleep(for: delay) }
        return try await base.myGameScreenshots(gameId: gameId, cursor: cursor)
    }

    func setLiked(ownerId: String, screenshotId: String, liked: Bool) async throws -> ScreenshotLike? {
        likeCount.withLock { $0 += 1 }
        if failures.setLiked { return nil }
        return try await base.setLiked(ownerId: ownerId, screenshotId: screenshotId, liked: liked)
    }

    func report(ownerId: String, screenshotId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult {
        try await base.report(ownerId: ownerId, screenshotId: screenshotId, reason: reason, description: description)
    }

    func update(screenshot: Screenshot, edit: ScreenshotEdit) async throws -> ScreenshotEditResult { try await base.update(screenshot: screenshot, edit: edit) }
    func delete(screenshotId: String) async throws -> Bool { try await base.delete(screenshotId: screenshotId) }

    func deleteMyGameScreenshots(gameId: String) async throws -> ScreenshotBulkDeleteResult {
        if let result = failures.deleteMine { return result }
        return try await base.deleteMyGameScreenshots(gameId: gameId)
    }

    func comments(ownerId: String, screenshotId: String, sort: ScreenshotCommentSort, cursor: String?) async throws -> ScreenshotCommentPage {
        if failures.comments { throw Failure() }
        return try await base.comments(ownerId: ownerId, screenshotId: screenshotId, sort: sort, cursor: cursor)
    }

    func postComment(ownerId: String, screenshotId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        if let result = failures.postComment { return result }
        return try await base.postComment(ownerId: ownerId, screenshotId: screenshotId, bodyHtml: bodyHtml)
    }

    func editComment(ownerId: String, screenshotId: String, commentId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        try await base.editComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId, bodyHtml: bodyHtml)
    }

    func deleteComment(ownerId: String, screenshotId: String, commentId: String) async throws -> Bool {
        try await base.deleteComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId)
    }

    func voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote) async throws -> VoteTally? {
        if failures.vote { return nil }
        return try await base.voteComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId, vote: vote)
    }

    func reportComment(ownerId: String, screenshotId: String, commentId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult {
        try await base.reportComment(ownerId: ownerId, screenshotId: screenshotId, commentId: commentId, reason: reason, description: description)
    }
}
