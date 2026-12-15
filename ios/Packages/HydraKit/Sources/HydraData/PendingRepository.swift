import Foundation
import HydraModel

/// Thrown by `PendingRepository` for anything whose real implementation isn't ported yet.
public enum PendingError: Error, Sendable, Hashable, LocalizedError {
    case notPorted(String)

    public var errorDescription: String? {
        switch self {
        case let .notPorted(member): "\(member) is not ported yet"
        }
    }
}

/// Stand-in for repositories not ported yet. Throwing members throw `PendingError.notPorted`,
/// throwing streams finish with it, non-throwing streams finish empty, and synchronous members do
/// nothing. Each port deletes its extension here and swaps the `pending` argument in
/// `HydraDependencies.live`; delete the struct once every argument is live.
///
/// Some members share a name across protocols with different types (`features`, `changes`). Swift
/// can't give one type two of those, so the later ones go through `@_implements`.
struct PendingRepository: CatalogueRepository, LibraryRepository, LibrarySearchHistoryRepository, FriendsRepository, ChatRepository, OfficialChatRepository, ProfileRepository, RecompilationsRepository, CloudRepository, LeaderboardsRepository, ScreenshotsRepository, NotificationsRepository, DisplayPreferencesRepository, SearchHistoryRepository, SettingsRepository, SessionRepository, OnboardingRepository, NetworkMonitor {}

private func failing<T>(_ member: String) -> AsyncThrowingStream<T, any Error> {
    AsyncThrowingStream { $0.finish(throwing: PendingError.notPorted(member)) }
}

private func empty<T>() -> AsyncStream<T> {
    AsyncStream { $0.finish() }
}

private func notPorted(_ member: String) -> PendingError { .notPorted(member) }

extension PendingRepository {
    func featured() -> AsyncThrowingStream<Game?, any Error> { failing("CatalogueRepository.featured") }

    func catalogue(category: CatalogueCategory, take: Int) -> AsyncThrowingStream<[CatalogueEntry], any Error> {
        failing("CatalogueRepository.catalogue")
    }

    func searchPage(
        query: String, mode: CatalogueMode, filters: CatalogueFilters, skip: Int, take: Int
    ) async throws -> CatalogueSearchPage {
        throw notPorted("CatalogueRepository.searchPage")
    }

    func filterOptions(mode: CatalogueMode, filter: CatalogueFilter) async throws -> [CatalogueFilterOption] {
        throw notPorted("CatalogueRepository.filterOptions")
    }

    func gameDetails(gameId: String) -> AsyncThrowingStream<GameDetails, any Error> {
        failing("CatalogueRepository.gameDetails")
    }

    func surpriseGameId() async throws -> String? { throw notPorted("CatalogueRepository.surpriseGameId") }

    func cardStats(gameId: String) async throws -> GameStats? { throw notPorted("CatalogueRepository.cardStats") }

    func reviewPage(
        gameId: String, sort: ReviewSort, skip: Int, take: Int, recompilationSlug: String?
    ) async throws -> ReviewPage {
        throw notPorted("CatalogueRepository.reviewPage")
    }

    func hasReviewed(gameId: String, recompilationSlug: String?) async throws -> Bool? {
        throw notPorted("CatalogueRepository.hasReviewed")
    }

    func compareAchievements(gameId: String, userId: String) async throws -> HydraModel.ComparisonResult {
        throw notPorted("CatalogueRepository.compareAchievements")
    }

    func submitReview(gameId: String, score: Int, text: String, recompilationSlug: String?) async throws -> Bool {
        throw notPorted("CatalogueRepository.submitReview")
    }

    var reviewUpdates: AsyncStream<[String: Review]> { empty() }
    var currentReviewUpdates: [String: Review] { [:] }

    func review(gameId: String, reviewId: String, recompilationSlug: String?) async throws -> Review {
        throw notPorted("CatalogueRepository.review")
    }

    func rememberReviews(reviews: [Review]) {}

    func replyPage(gameId: String, reviewId: String, skip: Int, take: Int) async throws -> ReplyPage {
        throw notPorted("CatalogueRepository.replyPage")
    }

    func voteReview(gameId: String, reviewId: String, vote: Vote) async throws -> Bool {
        throw notPorted("CatalogueRepository.voteReview")
    }

    func voteReply(gameId: String, reviewId: String, reply: ReviewReply, vote: Vote) async throws -> ReviewReply? {
        throw notPorted("CatalogueRepository.voteReply")
    }

    func postReply(gameId: String, reviewId: String, text: String) async throws -> ReviewReply? {
        throw notPorted("CatalogueRepository.postReply")
    }

    func deleteReply(gameId: String, reviewId: String, replyId: String) async throws -> Bool {
        throw notPorted("CatalogueRepository.deleteReply")
    }

    var deletedReviews: AsyncStream<Set<String>> { empty() }
    var currentDeletedReviews: Set<String> { [] }

    func deleteReview(gameId: String, reviewId: String) async throws -> Bool {
        throw notPorted("CatalogueRepository.deleteReview")
    }

    func reportReview(
        gameId: String, reviewId: String, reason: ReviewReportReason, description: String
    ) async throws -> ReviewReportResult {
        throw notPorted("CatalogueRepository.reportReview")
    }

    func reportReply(
        gameId: String, reviewId: String, replyId: String, reason: ReviewReportReason, description: String
    ) async throws -> ReviewReportResult {
        throw notPorted("CatalogueRepository.reportReply")
    }
}

extension PendingRepository {
    func games() -> AsyncStream<[LibraryGame]> { empty() }
    func collections() -> AsyncStream<[GameCollection]> { empty() }
    func isInLibrary(gameId: String) -> AsyncStream<Bool> { empty() }

    func addToLibrary(game: Game) async throws -> Bool { throw notPorted("LibraryRepository.addToLibrary") }
    func removeFromLibrary(gameId: String) async throws -> Bool { throw notPorted("LibraryRepository.removeFromLibrary") }
    func toggleFavorite(gameId: String) async throws -> Bool { throw notPorted("LibraryRepository.toggleFavorite") }

    func createCollection(name: String) async throws -> CollectionResult {
        throw notPorted("LibraryRepository.createCollection")
    }

    func renameCollection(collectionId: String, name: String) async throws -> CollectionResult {
        throw notPorted("LibraryRepository.renameCollection")
    }

    func deleteCollection(collectionId: String) async throws -> Bool {
        throw notPorted("LibraryRepository.deleteCollection")
    }

    func setCollections(gameId: String, collectionIds: Set<String>) async throws -> Bool {
        throw notPorted("LibraryRepository.setCollections")
    }

    func setCollectionOrder(collectionId: String, gameIds: [String]) async throws -> Bool {
        throw notPorted("LibraryRepository.setCollectionOrder")
    }

    func setPinned(gameId: String, pinned: Bool) async throws -> Bool { throw notPorted("LibraryRepository.setPinned") }

    func setHiddenFromOthers(gameId: String, hidden: Bool) async throws -> Bool {
        throw notPorted("LibraryRepository.setHiddenFromOthers")
    }

    func moveToHiddenGames(gameId: String) async throws -> Bool {
        throw notPorted("LibraryRepository.moveToHiddenGames")
    }

    func hiddenGames() async throws -> [LibraryGame] { throw notPorted("LibraryRepository.hiddenGames") }

    func restoreFromHiddenGames(game: LibraryGame) async throws -> Bool {
        throw notPorted("LibraryRepository.restoreFromHiddenGames")
    }

    func updatePlaytime(gameId: String, hydraMinutes: Int) async throws -> Bool {
        throw notPorted("LibraryRepository.updatePlaytime")
    }

    func resetPlaytime(gameId: String) async throws -> Bool { throw notPorted("LibraryRepository.resetPlaytime") }
    func resetAchievements(gameId: String) async throws -> Bool { throw notPorted("LibraryRepository.resetAchievements") }

    func artworkOptions(gameId: String, kind: ArtworkKind) async throws -> [ArtworkOption]? {
        throw notPorted("LibraryRepository.artworkOptions")
    }

    func setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption) async throws -> Bool {
        throw notPorted("LibraryRepository.setArtwork")
    }

    func uploadArtwork(gameId: String, kind: ArtworkKind, bytes: Data, mimeType: String) async throws -> Bool {
        throw notPorted("LibraryRepository.uploadArtwork")
    }

    func resetArtwork(gameId: String, kind: ArtworkKind) async throws -> Bool {
        throw notPorted("LibraryRepository.resetArtwork")
    }

    func sync() async throws -> Bool { throw notPorted("LibraryRepository.sync") }
}

extension PendingRepository {
    func friends() -> AsyncStream<[Friend]> { empty() }
    func requests() -> AsyncStream<[FriendRequest]> { empty() }
    func refreshRequests() async throws { throw notPorted("FriendsRepository.refreshRequests") }
    func refresh() async throws { throw notPorted("FriendsRepository.refresh") }
    func acceptRequest(requestId: String) async throws -> Bool { throw notPorted("FriendsRepository.acceptRequest") }
    func refuseRequest(requestId: String) async throws -> Bool { throw notPorted("FriendsRepository.refuseRequest") }
    func cancelRequest(requestId: String) async throws -> Bool { throw notPorted("FriendsRepository.cancelRequest") }
    func findByFriendCode(code: String) async throws -> UserSummary? { throw notPorted("FriendsRepository.findByFriendCode") }
    func sendRequest(userId: String) async throws -> Bool { throw notPorted("FriendsRepository.sendRequest") }
    func undoFriendship(userId: String) async throws -> Bool { throw notPorted("FriendsRepository.undoFriendship") }
    func blockUser(userId: String) async throws -> Bool { throw notPorted("FriendsRepository.blockUser") }
}

extension PendingRepository {
    func conversations() -> AsyncStream<[ChatConversation]> { empty() }
    func incomingMessages() -> AsyncStream<String> { empty() }

    var conversationPaging: AsyncStream<ConversationPaging> { empty() }
    var currentConversationPaging: ConversationPaging { ConversationPaging() }

    func loadMoreConversations() {}

    var imagesEnabled: AsyncStream<Bool> { empty() }
    var currentImagesEnabled: Bool { false }
    var totalUnread: AsyncStream<Int> { empty() }
    var currentTotalUnread: Int { 0 }
    var typing: AsyncStream<Set<String>> { empty() }
    var currentTyping: Set<String> { [] }

    func thread(friendId: String) -> AsyncStream<ChatThread> { empty() }
    func currentThread(friendId: String) -> ChatThread { ChatThread(friendId: friendId) }

    func open(friend: UserSummary) async throws { throw notPorted("ChatRepository.open") }
    func loadOlder(friendId: String) async throws { throw notPorted("ChatRepository.loadOlder") }

    func send(friend: UserSummary, text: String, replyToSeq: Int?, images: [ChatDraftImage]) async throws -> ChatSendResult {
        throw notPorted("ChatRepository.send")
    }

    func retry(friendId: String, messageId: String) async throws -> ChatSendResult {
        throw notPorted("ChatRepository.retry")
    }

    func dismiss(friendId: String, messageId: String) async throws -> Bool { throw notPorted("ChatRepository.dismiss") }

    func prepareImages(uris: [String], held: [ChatDraftImage]) async throws -> ChatImagePick {
        throw notPorted("ChatRepository.prepareImages")
    }

    func discardImages(images: [ChatDraftImage]) {}

    func report(friendId: String, seq: Int, reason: ChatReportReason, details: String) async throws -> ChatReportResult {
        throw notPorted("ChatRepository.report")
    }

    func react(friendId: String, seq: Int, emoji: String?) async throws -> ChatReactResult {
        throw notPorted("ChatRepository.react")
    }

    func markRead(friendId: String) {}
    func notifyTyping(friendId: String) {}
    func setVisibleConversation(friendId: String?) {}
    func setForeground(foreground: Bool) {}

    var trustedLinkHosts: AsyncStream<Set<String>> { empty() }
    var currentTrustedLinkHosts: Set<String> { [] }
    func trustLinkHost(host: String) {}
}

extension PendingRepository {
    var thread: AsyncStream<ChatThread> { empty() }
    var currentThread: ChatThread { ChatThread(friendId: OfficialChatRepositoryConstants.senderId) }
    // `unreadCount` and `currentUnreadCount` are shared with NotificationsRepository below.
    func open() async throws { throw notPorted("OfficialChatRepository.open") }
    func loadOlder() async throws { throw notPorted("OfficialChatRepository.loadOlder") }
    func markRead() {}
}

extension PendingRepository {
    func me() -> AsyncStream<UserProfile> { empty() }
    func profile(userId: String) -> AsyncThrowingStream<UserProfile, any Error> { failing("ProfileRepository.profile") }

    func libraryPage(
        userId: String, sort: ProfileLibrarySort, platform: ProfileLibraryPlatform, skip: Int, take: Int
    ) async throws -> ProfileLibraryPage {
        throw notPorted("ProfileRepository.libraryPage")
    }

    func souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage {
        throw notPorted("ProfileRepository.souvenirPage")
    }

    func friendPage(userId: String, skip: Int, take: Int) async throws -> FriendPage {
        throw notPorted("ProfileRepository.friendPage")
    }

    func toggleSouvenirLike(ownerId: String, souvenirId: String) async throws -> Bool {
        throw notPorted("ProfileRepository.toggleSouvenirLike")
    }

    func reportUser(userId: String, reason: ReportReason, description: String) async throws -> Bool {
        throw notPorted("ProfileRepository.reportUser")
    }

    func reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String) async throws -> Bool {
        throw notPorted("ProfileRepository.reportSouvenir")
    }

    func setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility) async throws -> Bool {
        throw notPorted("ProfileRepository.setSouvenirVisibility")
    }

    func deleteSouvenir(souvenirId: String) async throws -> Bool { throw notPorted("ProfileRepository.deleteSouvenir") }

    func updateProfileDetails(displayName: String?, bio: String?) async throws -> ProfileEditResult {
        throw notPorted("ProfileRepository.updateProfileDetails")
    }

    func uploadProfileImage(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        throw notPorted("ProfileRepository.uploadProfileImage")
    }

    func uploadBanner(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        throw notPorted("ProfileRepository.uploadBanner")
    }

    func removeBanner() async throws -> ProfileEditResult { throw notPorted("ProfileRepository.removeBanner") }
}

extension PendingRepository {
    var enabled: AsyncStream<Bool> { empty() }
    var currentEnabled: Bool { false }

    func forGame(gameId: String) async throws -> [RecompilationSummary] {
        throw notPorted("RecompilationsRepository.forGame")
    }

    func details(objectId: String, slug: String) async throws -> RecompilationDetails {
        throw notPorted("RecompilationsRepository.details")
    }

    func readme(objectId: String, slug: String, language: String) async throws -> RecompilationReadme {
        throw notPorted("RecompilationsRepository.readme")
    }

    func releases(objectId: String, slug: String) async throws -> [RecompilationRelease] {
        throw notPorted("RecompilationsRepository.releases")
    }
}

extension PendingRepository {
    var cloudActive: AsyncStream<Bool> { empty() }
    var currentCloudActive: Bool { false }
    var changes: AsyncStream<Void> { empty() }

    func cloudGames() async throws -> [CloudGame] { throw notPorted("CloudRepository.cloudGames") }

    func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot? {
        throw notPorted("CloudRepository.snapshot")
    }

    func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool {
        throw notPorted("CloudRepository.deleteSnapshot")
    }

    func backups(gameId: String) async throws -> [CloudBackup] { throw notPorted("CloudRepository.backups") }

    func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile] {
        throw notPorted("CloudRepository.snapshotFiles")
    }

    func emulatorSaves(gameId: String) async throws -> [EmulatorSave] { throw notPorted("CloudRepository.emulatorSaves") }

    func renameEmulatorSave(saveId: String, label: String) async throws -> Bool {
        throw notPorted("CloudRepository.renameEmulatorSave")
    }

    func deleteEmulatorSave(saveId: String) async throws -> Bool { throw notPorted("CloudRepository.deleteEmulatorSave") }

    func renameBackup(backupId: String, label: String) async throws -> Bool {
        throw notPorted("CloudRepository.renameBackup")
    }

    func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult {
        throw notPorted("CloudRepository.setBackupPinned")
    }

    func deleteBackup(backupId: String) async throws -> CloudBackupResult { throw notPorted("CloudRepository.deleteBackup") }
    func gift(giftId: String) async throws -> CloudGift { throw notPorted("CloudRepository.gift") }
    func acceptGift(giftId: String) async throws -> Bool { throw notPorted("CloudRepository.acceptGift") }
}

extension PendingRepository {
    var features: AsyncStream<LeaderboardFeatures> { empty() }
    var currentFeatures: LeaderboardFeatures {
        LeaderboardFeatures(known: false, enabled: false, extended: false, reports: false)
    }

    func viewer() async throws -> LeaderboardUser? { throw notPorted("LeaderboardsRepository.viewer") }

    func globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> LeaderboardBundle {
        throw notPorted("LeaderboardsRepository.globalBoards")
    }

    func gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int) async throws -> LeaderboardBundle {
        throw notPorted("LeaderboardsRepository.gameBoards")
    }

    func myGames(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> [MyGameRanking] {
        throw notPorted("LeaderboardsRepository.myGames")
    }

    func playActivity() async throws -> PlayActivity { throw notPorted("LeaderboardsRepository.playActivity") }
    func friendStreaks() async throws -> [FriendStreak] { throw notPorted("LeaderboardsRepository.friendStreaks") }

    func report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) async throws -> LeaderboardReportResult {
        throw notPorted("LeaderboardsRepository.report")
    }
}

extension PendingRepository {
    @_implements(ScreenshotsRepository, features)
    var screenshotFeatures: AsyncStream<ScreenshotFeatures> { empty() }

    @_implements(ScreenshotsRepository, currentFeatures)
    var currentScreenshotFeatures: ScreenshotFeatures { ScreenshotFeatures(enabled: false, comments: false) }

    @_implements(ScreenshotsRepository, changes)
    var screenshotChanges: AsyncStream<ScreenshotChange> { empty() }

    func publish(screenshot: Screenshot) {}
    func cached(ownerId: String, screenshotId: String) -> Screenshot? { nil }

    func userScreenshots(userId: String, sort: ScreenshotSort, game: ScreenshotGameFilter?, cursor: String?) async throws -> ScreenshotPage {
        throw notPorted("ScreenshotsRepository.userScreenshots")
    }

    func userScreenshotGames(userId: String) async throws -> [ScreenshotGameFilter] {
        throw notPorted("ScreenshotsRepository.userScreenshotGames")
    }

    func screenshot(ownerId: String, screenshotId: String) async throws -> Screenshot {
        throw notPorted("ScreenshotsRepository.screenshot")
    }

    func gameScreenshots(gameId: String, sort: ScreenshotSort, cursor: String?) async throws -> ScreenshotPage {
        throw notPorted("ScreenshotsRepository.gameScreenshots")
    }

    func myGameScreenshots(gameId: String, cursor: String?) async throws -> ScreenshotPage? {
        throw notPorted("ScreenshotsRepository.myGameScreenshots")
    }

    func setLiked(ownerId: String, screenshotId: String, liked: Bool) async throws -> ScreenshotLike? {
        throw notPorted("ScreenshotsRepository.setLiked")
    }

    func report(ownerId: String, screenshotId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult {
        throw notPorted("ScreenshotsRepository.report")
    }

    func update(screenshot: Screenshot, edit: ScreenshotEdit) async throws -> ScreenshotEditResult {
        throw notPorted("ScreenshotsRepository.update")
    }

    func delete(screenshotId: String) async throws -> Bool { throw notPorted("ScreenshotsRepository.delete") }

    func deleteMyGameScreenshots(gameId: String) async throws -> ScreenshotBulkDeleteResult {
        throw notPorted("ScreenshotsRepository.deleteMyGameScreenshots")
    }

    func comments(ownerId: String, screenshotId: String, sort: ScreenshotCommentSort, cursor: String?) async throws -> ScreenshotCommentPage {
        throw notPorted("ScreenshotsRepository.comments")
    }

    func postComment(ownerId: String, screenshotId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        throw notPorted("ScreenshotsRepository.postComment")
    }

    func editComment(ownerId: String, screenshotId: String, commentId: String, bodyHtml: String) async throws -> ScreenshotCommentResult {
        throw notPorted("ScreenshotsRepository.editComment")
    }

    func deleteComment(ownerId: String, screenshotId: String, commentId: String) async throws -> Bool {
        throw notPorted("ScreenshotsRepository.deleteComment")
    }

    func voteComment(ownerId: String, screenshotId: String, commentId: String, vote: Vote) async throws -> VoteTally? {
        throw notPorted("ScreenshotsRepository.voteComment")
    }

    func reportComment(ownerId: String, screenshotId: String, commentId: String, reason: ScreenshotReportReason, description: String) async throws -> ScreenshotReportResult {
        throw notPorted("ScreenshotsRepository.reportComment")
    }
}

extension PendingRepository {
    var unreadCount: AsyncStream<Int> { empty() }
    var currentUnreadCount: Int { 0 }

    @_implements(NotificationsRepository, changes())
    func notificationChanges() -> AsyncStream<Void> { empty() }

    func refreshCount() async throws { throw notPorted("NotificationsRepository.refreshCount") }

    func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage {
        throw notPorted("NotificationsRepository.page")
    }

    func markRead(id: String) async throws -> Bool { throw notPorted("NotificationsRepository.markRead") }
    func markAllRead() async throws -> Bool { throw notPorted("NotificationsRepository.markAllRead") }

    func delete(id: String, wasUnread: Bool) async throws -> Bool { throw notPorted("NotificationsRepository.delete") }
    func clearAll() async throws -> Bool { throw notPorted("NotificationsRepository.clearAll") }

    func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification {
        throw notPorted("NotificationsRepository.fromPush")
    }
}

extension PendingRepository {
    func settings() -> AsyncStream<UserSettings> { empty() }
    func refreshAccount() async throws { throw notPorted("SettingsRepository.refreshAccount") }

    func setProfileVisibility(visibility: ProfileVisibility) async throws -> Bool {
        throw notPorted("SettingsRepository.setProfileVisibility")
    }

    func setSouvenirsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        throw notPorted("SettingsRepository.setSouvenirsVisibility")
    }

    func setScreenshotsVisibility(visibility: ProfileVisibility) async throws -> Bool {
        throw notPorted("SettingsRepository.setScreenshotsVisibility")
    }

    func setScreenshotCommentsPolicy(policy: CommentsPolicy) async throws -> Bool {
        throw notPorted("SettingsRepository.setScreenshotCommentsPolicy")
    }

    func setAllowCloudGifts(allow: Bool) async throws -> Bool { throw notPorted("SettingsRepository.setAllowCloudGifts") }
    func blockedUsers() async throws -> [BlockedUser] { throw notPorted("SettingsRepository.blockedUsers") }
    func unblock(userId: String) async throws -> Bool { throw notPorted("SettingsRepository.unblock") }
}
