import Foundation
import HydraModel

/// In-memory `ScreenshotsRepository`. Likes, edits, deletes and comments update the store, and edits
/// and deletes are announced on `changes` so open screens follow along.
public final class FakeScreenshotsRepository: ScreenshotsRepository {
    private let featureState: ValueBroadcast<ScreenshotFeatures>
    private let store: ValueBroadcast<[Screenshot]>
    private let commentStore: ValueBroadcast<[String: [ScreenshotComment]]>
    private let events = EventBroadcast<ScreenshotChange>()
    private let pageSize: Int?
    private let latency: Duration

    /// `pageSize` pages a game's community feed that many at a time, with `latency` before each page,
    /// as the API does; the default is everything at once, at once. A screenshot's comment count is
    /// the number of comments stored for it when there are any.
    private let faults: FakeFaults

    public init(
        features: ScreenshotFeatures = ScreenshotFeatures(enabled: true, comments: true),
        screenshots: [Screenshot] = FakeData.screenshotFeed,
        comments: [String: [ScreenshotComment]] = FakeData.screenshotComments,
        pageSize: Int? = nil,
        latency: Duration = .zero,
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        self.pageSize = pageSize
        self.latency = latency
        featureState = ValueBroadcast(features)
        store = ValueBroadcast(screenshots)
        commentStore = ValueBroadcast(comments)
    }

    public var features: AsyncStream<ScreenshotFeatures> { featureState.stream() }
    public var currentFeatures: ScreenshotFeatures { featureState.value }
    public var changes: AsyncStream<ScreenshotChange> { events.stream() }

    public func publish(screenshot: Screenshot) {
        store.update { list in
            if let index = list.firstIndex(where: { $0.id == screenshot.id }) { list[index] = screenshot } else { list.insert(screenshot, at: 0) }
        }
    }

    public func cached(ownerId: String, screenshotId: String) -> Screenshot? {
        store.value.first { $0.owner.id == ownerId && $0.id == screenshotId }.map(counted)
    }

    public func userScreenshots(userId: String, sort: ScreenshotSort, game: ScreenshotGameFilter?, cursor: String?) async throws -> ScreenshotPage {
        try await faults.check(.screenshots)
        let shots = ordered(store.value.filter { shot in
            shot.owner.id == userId && (game.map { $0.shop == shot.game.shop && $0.objectId == shot.game.objectId } ?? true)
        }.map(counted), sort)
        return ScreenshotPage(screenshots: shots, total: shots.count, hidden: nil, nextCursor: nil)
    }

    public func userScreenshotGames(userId: String) async throws -> [ScreenshotGameFilter] {
        try await faults.check(.screenshots)
        var filters: [ScreenshotGameFilter] = []
        for shot in store.value where shot.owner.id == userId {
            if let index = filters.firstIndex(where: { $0.shop == shot.game.shop && $0.objectId == shot.game.objectId }) {
                filters[index].count += 1
            } else {
                filters.append(ScreenshotGameFilter(shop: shot.game.shop, objectId: shot.game.objectId, title: shot.game.title, iconUrl: shot.game.iconUrl, count: 1))
            }
        }
        return filters
    }

    public func screenshot(ownerId: String, screenshotId: String) async throws -> Screenshot {
        try await faults.check(.screenshots)
        guard let shot = cached(ownerId: ownerId, screenshotId: screenshotId) else { throw NotFoundError("Screenshot \(screenshotId) not found") }
        return shot
    }

    public func gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?) async throws -> ScreenshotPage {
        try await faults.check(.screenshots)
        if latency > .zero { try await Task.sleep(for: latency) }
        let shots = ordered(store.value.filter { $0.game.gameId == gameId }.map(counted), sort)
        guard let pageSize else { return ScreenshotPage(screenshots: shots, total: shots.count, hidden: nil, nextCursor: nil) }
        let start = min(cursor.flatMap(Int.init) ?? 0, shots.count)
        let end = min(start + pageSize, shots.count)
        return ScreenshotPage(screenshots: Array(shots[start..<end]), total: shots.count, hidden: nil, nextCursor: end < shots.count ? String(end) : nil)
    }

    public func myGameScreenshots(gameId: String, cursor: String?) async throws -> ScreenshotPage? {
        try await faults.check(.screenshots)
        let shots = store.value.filter { $0.isMine && $0.game.gameId == gameId }.map(counted)
        return ScreenshotPage(screenshots: shots, total: shots.count, hidden: nil, nextCursor: nil)
    }

    public func setLiked(ownerId: String, screenshotId: String, liked: Bool) async throws -> ScreenshotLike? {
        try await faults.check(.screenshots)
        guard let index = store.value.firstIndex(where: { $0.owner.id == ownerId && $0.id == screenshotId }) else { return nil }
        store.update { list in
            guard list[index].likedByMe != liked else { return }
            list[index].likedByMe = liked
            list[index].likes += liked ? 1 : -1
        }
        let shot = store.value[index]
        return ScreenshotLike(likes: shot.likes, likedByMe: shot.likedByMe)
    }

    public func report(ownerId: String, screenshotId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult { try await faults.check(.screenshots); return .sent }

    public func update(screenshot: Screenshot, edit: ScreenshotEdit) async throws -> ScreenshotEditResult {
        try await faults.check(.screenshots)
        guard let index = store.value.firstIndex(where: { $0.id == screenshot.id }) else { return .failed }
        store.update { list in
            if let description = edit.description { list[index].description = description }
            if let visibility = edit.visibility { list[index].visibility = visibility }
            if let isSpoiler = edit.isSpoiler { list[index].isSpoiler = isSpoiler }
            if let enabled = edit.commentsEnabled { list[index].commentsEnabled = enabled }
            if let title = edit.customGameTitle { list[index].game.title = title }
        }
        let updated = store.value[index]
        events.send(.updated(screenshot: updated))
        return .saved(screenshot: updated, descriptionHidden: false)
    }

    public func delete(screenshotId: String) async throws -> Bool {
        try await faults.check(.screenshots)
        guard store.value.contains(where: { $0.id == screenshotId }) else { return false }
        store.update { $0.removeAll { $0.id == screenshotId } }
        events.send(.deleted(screenshotId: screenshotId))
        return true
    }

    public func deleteMyGameScreenshots(gameId: String) async throws -> ScreenshotBulkDeleteResult {
        try await faults.check(.screenshots)
        let mine = store.value.filter { $0.isMine && $0.game.gameId == gameId }
        guard let owner = mine.first?.owner.id else { return .deleted(count: 0) }
        store.update { $0.removeAll { $0.isMine && $0.game.gameId == gameId } }
        events.send(.gameCleared(ownerId: owner, gameId: gameId, count: mine.count))
        return .deleted(count: mine.count)
    }

    public func comments(ownerId: String, screenshotId: String, sort: ScreenshotCommentSort, cursor: String?) async throws -> ScreenshotCommentPage {
        try await faults.check(.screenshots)
        var list = commentStore.value[key(ownerId, screenshotId)] ?? []
        switch sort {
        case .newest: list.sort { $0.createdAt > $1.createdAt }
        case .top: list.sort { $0.votes.upvotes - $0.votes.downvotes > $1.votes.upvotes - $1.votes.downvotes }
        }
        return ScreenshotCommentPage(comments: list, total: list.count, nextCursor: nil)
    }

    public func postComment(ownerId: String, screenshotId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        try await faults.check(.screenshots)
        guard let shot = cached(ownerId: ownerId, screenshotId: screenshotId), shot.canComment, shot.commentsEnabled else { return .notAllowed }
        let comment = ScreenshotComment(
            id: "sc-\(UUID().uuidString.prefix(8))", bodyHtml: bodyHtml, createdAt: FakeData.now, editedAt: nil,
            author: FakeData.me, authorBannerUrl: nil, votes: VoteTally(upvotes: 0, downvotes: 0, myVote: nil),
            isHidden: false, isOwn: true, canDelete: true
        )
        commentStore.update { $0[key(ownerId, screenshotId), default: []].append(comment) }
        adjustCommentCount(ownerId, screenshotId, by: 1)
        return .posted(comment: comment, hidden: false)
    }

    public func editComment(ownerId: String, screenshotId: String, commentId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        try await faults.check(.screenshots)
        let id = key(ownerId, screenshotId)
        guard let index = commentStore.value[id]?.firstIndex(where: { $0.id == commentId && $0.isOwn }) else { return .notAllowed }
        commentStore.update { all in
            all[id]?[index].bodyHtml = bodyHtml
            all[id]?[index].editedAt = FakeData.now
        }
        return .posted(comment: commentStore.value[id]![index], hidden: false)
    }

    public func deleteComment(ownerId: String, screenshotId: String, commentId: String) async throws -> Bool {
        try await faults.check(.screenshots)
        let id = key(ownerId, screenshotId)
        guard commentStore.value[id]?.contains(where: { $0.id == commentId && $0.canDelete }) == true else { return false }
        commentStore.update { $0[id]?.removeAll { $0.id == commentId } }
        adjustCommentCount(ownerId, screenshotId, by: -1)
        return true
    }

    public func voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote) async throws -> VoteTally? {
        try await faults.check(.screenshots)
        let id = key(ownerId, screenshotId)
        guard let index = commentStore.value[id]?.firstIndex(where: { $0.id == commentId }) else { return nil }
        commentStore.update { all in
            var tally = all[id]![index].votes
            if tally.myVote == vote {
                tally.myVote = nil
                if vote == .up { tally.upvotes -= 1 } else { tally.downvotes -= 1 }
            } else {
                if tally.myVote == .up { tally.upvotes -= 1 }
                if tally.myVote == .down { tally.downvotes -= 1 }
                tally.myVote = vote
                if vote == .up { tally.upvotes += 1 } else { tally.downvotes += 1 }
            }
            all[id]![index].votes = tally
        }
        return commentStore.value[id]![index].votes
    }

    public func reportComment(
        ownerId: String, screenshotId: String, commentId: String, reason: ScreenshotReportReason, description: String
    ) async throws -> ScreenshotReportResult { try await faults.check(.screenshots); return .sent }

    private func key(_ ownerId: String, _ screenshotId: String) -> String { "\(ownerId)/\(screenshotId)" }

    /// The screenshot with at least as many comments as are stored for it: a seeded thread shows in the
    /// count of a screenshot seeded with none, and counts the seeded numbers (`s-5`: 2) keep standing.
    private func counted(_ shot: Screenshot) -> Screenshot {
        guard let stored = commentStore.value[key(shot.owner.id, shot.id)] else { return shot }
        var shot = shot
        shot.comments = max(shot.comments, stored.count)
        return shot
    }

    private func ordered(_ shots: [Screenshot], _ sort: ScreenshotSort) -> [Screenshot] {
        switch sort {
        case .recent: shots.sorted { $0.createdAt > $1.createdAt }
        case .top: shots.sorted { $0.likes > $1.likes }
        }
    }

    private func adjustCommentCount(_ ownerId: String, _ screenshotId: String, by delta: Int) {
        guard let index = store.value.firstIndex(where: { $0.owner.id == ownerId && $0.id == screenshotId }) else { return }
        store.update { $0[index].comments = max($0[index].comments + delta, 0) }
    }
}
