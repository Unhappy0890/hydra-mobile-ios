import Foundation
import HydraModel
import Testing

@testable import HydraData

/// First value of a stream, which for state-backed streams is the current state.
private func current<T: Sendable>(_ stream: AsyncStream<T>) async -> T? {
    for await value in stream { return value }
    return nil
}

struct FakeLibraryRepositoryTests {
    @Test func addingAGameShowsUpInTheLibraryAndInIsInLibrary() async throws {
        let library = FakeLibraryRepository(games: [])
        #expect(await current(library.isInLibrary(gameId: FakeData.hades.id)) == false)
        #expect(try await library.addToLibrary(game: FakeData.hades))
        #expect(await current(library.isInLibrary(gameId: FakeData.hades.id)) == true)
        #expect(await current(library.games())?.map(\.game.id) == [FakeData.hades.id])
    }

    @Test func deletingACollectionKeepsTheGamesButDropsMembership() async throws {
        let library = FakeLibraryRepository()
        #expect(try await library.deleteCollection(collectionId: "c-rpg"))
        let games = await current(library.games()) ?? []
        #expect(games.count == FakeData.libraryGames.count)
        #expect(games.allSatisfy { !$0.collectionIds.contains("c-rpg") })
    }

    @Test func collectionNamesAreUniqueIgnoringCase() async throws {
        let library = FakeLibraryRepository()
        #expect(try await library.createCollection(name: "rpgs") == .nameInUse)
        guard case .saved(let collection) = try await library.createCollection(name: "Co-op") else {
            Issue.record("expected saved")
            return
        }
        #expect(await current(library.collections())?.contains(collection) == true)
    }

    @Test func editsToAGameNotInTheLibraryFail() async throws {
        let library = FakeLibraryRepository(games: [])
        #expect(try await library.toggleFavorite(gameId: "steam:0") == false)
    }

    @Test func manualPlaytimeKeepsTheImportedShare() async throws {
        let library = FakeLibraryRepository()
        let id = FakeData.witcher.id
        #expect(try await library.updatePlaytime(gameId: id, hydraMinutes: 60))
        let updated = try #require(await current(library.games())?.first { $0.game.id == id })
        #expect(updated.hydraPlaytimeMinutes == 60)
        #expect(updated.hasManuallyUpdatedPlaytime)
        #expect(try await library.resetPlaytime(gameId: id))
        #expect(await current(library.games())?.first { $0.game.id == id }?.hasManuallyUpdatedPlaytime == false)
    }
}

struct FakeCatalogueRepositoryTests {
    @Test func votingTwiceTakesTheVoteBackAndSwitchingMovesTheCount() async throws {
        let catalogue = FakeCatalogueRepository()
        let before = try #require(FakeData.reviews.first)
        #expect(try await catalogue.voteReview(gameId: before.game.id, reviewId: before.id, vote: .up))
        #expect(catalogue.currentReviewUpdates[before.id]?.upvotes == before.upvotes + 1)
        #expect(try await catalogue.voteReview(gameId: before.game.id, reviewId: before.id, vote: .down))
        #expect(catalogue.currentReviewUpdates[before.id]?.upvotes == before.upvotes)
        #expect(catalogue.currentReviewUpdates[before.id]?.downvotes == before.downvotes + 1)
        #expect(try await catalogue.voteReview(gameId: before.game.id, reviewId: before.id, vote: .down))
        #expect(catalogue.currentReviewUpdates[before.id]?.myVote == nil)
    }

    @Test func deletedReviewsLeaveThePageAndAreAnnounced() async throws {
        let catalogue = FakeCatalogueRepository()
        let review = try #require(FakeData.reviews.first)
        #expect(try await catalogue.deleteReview(gameId: review.game.id, reviewId: review.id))
        #expect(catalogue.currentDeletedReviews == [review.id])
        let page = try await catalogue.reviewPage(gameId: review.game.id, sort: .newest, skip: 0)
        #expect(page.reviews.map(\.id) == ["rv-2"])
    }

    @Test func postingAReplyBumpsTheReplyCount() async throws {
        let catalogue = FakeCatalogueRepository()
        let review = try #require(FakeData.reviews.first)
        _ = try await catalogue.postReply(gameId: review.game.id, reviewId: review.id, text: "Same!")
        // rv-1's thread is the seeded reply plus nine more, ten; the review's count follows the thread.
        let thread = FakeData.replyThreads[review.id]?.count ?? 0
        #expect(catalogue.currentReviewUpdates[review.id]?.replyCount == thread + 1)
        #expect(try await catalogue.replyPage(gameId: review.game.id, reviewId: review.id, skip: 0).totalCount == thread + 1)
    }

    @Test func unknownGamesThrowNotFound() async {
        let catalogue = FakeCatalogueRepository()
        await #expect(throws: NotFoundError.self) {
            for try await _ in catalogue.gameDetails(gameId: "steam:0") {}
        }
    }
}

struct FakeFriendsRepositoryTests {
    @Test func acceptingARequestMakesTheSenderAFriend() async throws {
        let friends = FakeFriendsRepository()
        #expect(try await friends.acceptRequest(requestId: "fr-1"))
        #expect(await current(friends.requests())?.isEmpty == true)
        #expect(await current(friends.friends())?.contains { $0.user.id == FakeData.stranger.id } == true)
    }

    @Test func friendCodesFindUsersIgnoringCase() async throws {
        let friends = FakeFriendsRepository()
        let code = try #require(FakeData.profile(for: FakeData.ana).friendCode)
        #expect(try await friends.findByFriendCode(code: code.lowercased()) == FakeData.ana)
        #expect(try await friends.findByFriendCode(code: "NOPE") == nil)
    }
}

struct FakeChatRepositoryTests {
    @Test func sendingAppendsToTheThreadAndMovesTheConversationToTheTop() async throws {
        let chat = FakeChatRepository()
        #expect(try await chat.send(friend: FakeData.bruno, text: "hi", replyToSeq: nil) == .sent)
        let thread = chat.currentThread(friendId: FakeData.bruno.id)
        #expect(thread.messages.map(\.text) == ["hi"])
        #expect(thread.messages.first?.seq == 1)
        #expect(await current(chat.conversations())?.first?.friend == FakeData.bruno)
    }

    @Test func unreadCountsFollowIncomingMessagesAndMarkRead() async throws {
        let chat = FakeChatRepository()
        #expect(chat.currentTotalUnread == 2)
        chat.receive("yo", from: FakeData.ana)
        #expect(chat.currentTotalUnread == 3)
        chat.markRead(friendId: FakeData.bruno.id)
        #expect(chat.currentTotalUnread == 1)
        chat.setVisibleConversation(friendId: FakeData.ana.id)
        chat.receive("again", from: FakeData.ana)
        #expect(chat.currentTotalUnread == 1)
    }

    @Test func reactingReplacesYourReactionAndNilTakesItBack() async throws {
        let chat = FakeChatRepository()
        _ = try await chat.react(friendId: FakeData.ana.id, seq: 1, emoji: "🔥")
        _ = try await chat.react(friendId: FakeData.ana.id, seq: 1, emoji: "👍")
        #expect(chat.currentThread(friendId: FakeData.ana.id).messages[0].reactions.map(\.emoji) == ["👍"])
        _ = try await chat.react(friendId: FakeData.ana.id, seq: 1, emoji: nil)
        #expect(chat.currentThread(friendId: FakeData.ana.id).messages[0].reactions.isEmpty)
    }
}

struct FakeNotificationsRepositoryTests {
    @Test func markingReadUpToAMessageKeepsTheNewerOnesUnread() async throws {
        let chat = FakeChatRepository()
        chat.receive("one", from: FakeData.bruno)
        let read = chat.currentThread(friendId: FakeData.bruno.id).latestSeq
        chat.receive("two", from: FakeData.bruno)
        #expect(chat.currentTotalUnread == 4)

        #expect(try await chat.markRead(friendId: FakeData.bruno.id, seq: read))

        #expect(chat.currentTotalUnread == 1)
        #expect(await current(chat.conversations())?.first { $0.friend == FakeData.bruno }?.unreadCount == 1)
    }

    @Test func unreadCountTracksReadsDeletesAndClear() async throws {
        let inbox = FakeNotificationsRepository()
        // n-1, n-2 and the gift (n-4) are unread.
        #expect(inbox.currentUnreadCount == 3)
        #expect(try await inbox.markRead(id: "n-1"))
        #expect(inbox.currentUnreadCount == 2)
        #expect(try await inbox.markRead(id: "n-1"))
        #expect(inbox.currentUnreadCount == 2)
        #expect(try await inbox.delete(id: "n-2", wasUnread: true))
        #expect(inbox.currentUnreadCount == 1)
        #expect(try await inbox.delete(id: "n-4", wasUnread: true))
        #expect(inbox.currentUnreadCount == 0)
        #expect(try await inbox.page(skip: 0, unreadOnly: true).notifications.isEmpty)
        #expect(try await inbox.clearAll())
        #expect(try await inbox.page(skip: 0).total == 0)
    }

    @Test func mutationsFireChanges() async throws {
        let inbox = FakeNotificationsRepository()
        var changes = inbox.changes().makeAsyncIterator()
        _ = try await inbox.markAllRead()
        #expect(await changes.next() != nil)
    }
}

struct FakeScreenshotsRepositoryTests {
    @Test func deletingRemovesTheScreenshotAndAnnouncesIt() async throws {
        let screenshots = FakeScreenshotsRepository()
        var changes = screenshots.changes.makeAsyncIterator()
        #expect(try await screenshots.delete(screenshotId: "s-1"))
        #expect(await changes.next() == .deleted(screenshotId: "s-1"))
        await #expect(throws: NotFoundError.self) {
            _ = try await screenshots.screenshot(ownerId: FakeData.me.id, screenshotId: "s-1")
        }
    }

    @Test func likingAdjustsTheCountOnce() async throws {
        let screenshots = FakeScreenshotsRepository()
        let first = try await screenshots.setLiked(ownerId: FakeData.ana.id, screenshotId: "s-2", liked: true)
        let again = try await screenshots.setLiked(ownerId: FakeData.ana.id, screenshotId: "s-2", liked: true)
        #expect(first == ScreenshotLike(likes: 10, likedByMe: true))
        #expect(again == first)
    }

    @Test func postingAndDeletingACommentKeepsTheCountInStep() async throws {
        let screenshots = FakeScreenshotsRepository()
        guard case .posted(let comment, _) = try await screenshots.postComment(ownerId: FakeData.ana.id, screenshotId: "s-2", bodyHtml: "<p>Nice</p>") else {
            Issue.record("expected posted")
            return
        }
        #expect(screenshots.cached(ownerId: FakeData.ana.id, screenshotId: "s-2")?.comments == 1)
        #expect(try await screenshots.deleteComment(ownerId: FakeData.ana.id, screenshotId: "s-2", commentId: comment.id))
        #expect(screenshots.cached(ownerId: FakeData.ana.id, screenshotId: "s-2")?.comments == 0)
    }
}

struct FakeCloudAndProfileTests {
    @Test func pinnedBackupsCantBeDeleted() async throws {
        let cloud = FakeCloudRepository()
        #expect(try await cloud.deleteBackup(backupId: "bk-1") == .pinnedCannotBeDeleted)
        #expect(try await cloud.setBackupPinned(backupId: "bk-1", pinned: false) == .done)
        #expect(try await cloud.deleteBackup(backupId: "bk-1") == .done)
        #expect(try await cloud.backups(gameId: FakeData.witcher.id).map(\.id) == ["bk-2"])
    }

    @Test func profileEditsShowUpOnMe() async throws {
        let profiles = FakeProfileRepository()
        #expect(try await profiles.updateProfileDetails(displayName: "Renamed", bio: nil) == .saved)
        #expect(await current(profiles.me())?.user.displayName == "Renamed")
    }

    @Test func unknownProfilesThrowNotFound() async {
        let profiles = FakeProfileRepository()
        await #expect(throws: NotFoundError.self) {
            for try await _ in profiles.profile(userId: "nobody") {}
        }
    }
}
