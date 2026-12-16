import Foundation
import HydraModel

/// Screenshots, their likes and comments. Port of Android's `ScreenshotsRepository` in
/// core/data/.../repository/Repositories.kt.
public protocol ScreenshotsRepository: Sendable {
    /// Kotlin's `features: StateFlow`; replays the current value.
    var features: AsyncStream<ScreenshotFeatures> { get }
    var currentFeatures: ScreenshotFeatures { get }

    /// Edits, deletes and clears as they happen (Kotlin's `changes: SharedFlow`); no replay.
    var changes: AsyncStream<ScreenshotChange> { get }

    func publish(screenshot: Screenshot)

    func cached(ownerId: String, screenshotId: String) -> Screenshot?

    func userScreenshots(userId: String, sort: ScreenshotSort, game: ScreenshotGameFilter?, cursor: String?) async throws -> ScreenshotPage

    func userScreenshotGames(userId: String) async throws -> [ScreenshotGameFilter]

    func screenshot(ownerId: String, screenshotId: String) async throws -> Screenshot

    func gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?) async throws -> ScreenshotPage

    func myGameScreenshots(gameId: String, cursor: String?) async throws -> ScreenshotPage?

    func setLiked(ownerId: String, screenshotId: String, liked: Bool) async throws -> ScreenshotLike?

    func report(ownerId: String, screenshotId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult

    func update(screenshot: Screenshot, edit: ScreenshotEdit) async throws -> ScreenshotEditResult

    func delete(screenshotId: String) async throws -> Bool

    func deleteMyGameScreenshots(gameId: String) async throws -> ScreenshotBulkDeleteResult

    func comments(ownerId: String, screenshotId: String, sort: ScreenshotCommentSort, cursor: String?) async throws -> ScreenshotCommentPage

    func postComment(ownerId: String, screenshotId: String, bodyHtml: String) async throws -> ScreenshotCommentResult

    func editComment(ownerId: String, screenshotId: String, commentId: String, bodyHtml: String) async throws -> ScreenshotCommentResult

    func deleteComment(ownerId: String, screenshotId: String, commentId: String) async throws -> Bool

    func voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote) async throws -> VoteTally?

    func reportComment(ownerId: String, screenshotId: String, commentId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult
}
