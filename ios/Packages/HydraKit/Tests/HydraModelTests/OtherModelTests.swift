import Foundation
import Testing
@testable import HydraModel

struct ChatTests {
    @Test func messageDefaults() {
        let message = makeMessage(id: "m", seq: nil)
        #expect(message.status == .sent)
        #expect(message.uploadProgress == 0)
        #expect(!message.isReply)
        #expect(!message.hasImages)
    }

    @Test func replyAndImageFlags() {
        var message = makeMessage(id: "m", seq: 1)
        message.replyToSeq = 0
        message.images = [ChatImage(id: "i", url: nil, width: nil, height: nil, spoiler: false)]
        #expect(message.isReply)
        #expect(message.hasImages)
    }

    @Test func latestSeqSkipsUndeliveredMessages() {
        let thread = ChatThread(friendId: "f", messages: [
            makeMessage(id: "a", seq: 1), makeMessage(id: "b", seq: 7), makeMessage(id: "c", seq: nil),
        ])
        #expect(thread.latestSeq == 7)
    }

    @Test func latestSeqIsZeroWithoutDeliveredMessages() {
        #expect(ChatThread(friendId: "f").latestSeq == 0)
        #expect(ChatThread(friendId: "f", messages: [makeMessage(id: "a", seq: nil)]).latestSeq == 0)
    }

    @Test func threadDefaults() {
        let thread = ChatThread(friendId: "f")
        #expect(thread.load == .idle)
        #expect(thread.canSend)
        #expect(!thread.hasMoreBefore)
        #expect(thread.lastReadSeq == 0)
    }

    @Test func reportReasonsUseTheApiStringsInOrder() {
        #expect(ChatReportReason.allCases.map(\.value) == [
            "harassment", "scam", "sexual_content", "hate", "self_harm", "personal_information", "other",
        ])
    }

    @Test func sendResultCarriesItsPayload() {
        #expect(ChatSendResult.rateLimited(untilMillis: 5) == .rateLimited(untilMillis: 5, kept: false))
        #expect(ChatSendResult.rateLimited(untilMillis: 5) != .rateLimited(untilMillis: 5, kept: true))
    }
}

struct ScreenshotTests {
    @Test func refPointsAtOwnerAndId() {
        #expect(makeScreenshot(id: "s", ownerId: "o").ref == ScreenshotRef(ownerId: "o", screenshotId: "s"))
    }

    @Test func approvalFollowsModeration() {
        var shot = makeScreenshot(id: "s")
        #expect(shot.isApproved)
        shot.moderation = .pending
        #expect(!shot.isApproved)
    }

    @Test func sensitiveScreenshotsAreWithheldFromEveryoneButTheOwner() {
        var shot = makeScreenshot(id: "s")
        #expect(!shot.isWithheld)
        shot.isSensitive = true
        #expect(shot.isWithheld)
        shot.isMine = true
        #expect(!shot.isWithheld)
    }

    @Test func gameIdNeedsAnObjectIdAndAStoreGame() {
        #expect(ScreenshotGame(shop: "steam", objectId: "1", title: nil, iconUrl: nil, isCustom: false).gameId == "steam:1")
        #expect(ScreenshotGame(shop: "steam", objectId: "1", title: nil, iconUrl: nil, isCustom: true).gameId == nil)
        #expect(ScreenshotGame(shop: "steam", objectId: nil, title: nil, iconUrl: nil, isCustom: false).gameId == nil)
    }

    @Test func filterIsCustomWithoutAnObjectId() {
        #expect(ScreenshotGameFilter(shop: "s", objectId: nil, title: nil, iconUrl: nil, count: 1).isCustom)
        #expect(!ScreenshotGameFilter(shop: "s", objectId: "1", title: nil, iconUrl: nil, count: 1).isCustom)
    }

    @Test func applyingUpdatedReplacesByIdKeepingOrder() {
        var changed = makeScreenshot(id: "b")
        changed.likes = 9
        let list = [makeScreenshot(id: "a"), makeScreenshot(id: "b"), makeScreenshot(id: "c")]
        let result = list.applying(change: .updated(screenshot: changed))
        #expect(result.map(\.id) == ["a", "b", "c"])
        #expect(result[1].likes == 9)
    }

    @Test func applyingDeletedDropsTheScreenshot() {
        let list = [makeScreenshot(id: "a"), makeScreenshot(id: "b")]
        #expect(list.applying(change: .deleted(screenshotId: "a")).map(\.id) == ["b"])
        #expect(list.applying(change: .deleted(screenshotId: "zzz")).map(\.id) == ["a", "b"])
    }

    @Test func applyingGameClearedDropsOnlyThatOwnersGame() {
        let one = ScreenshotGame(shop: "steam", objectId: "1", title: nil, iconUrl: nil, isCustom: false)
        let two = ScreenshotGame(shop: "steam", objectId: "2", title: nil, iconUrl: nil, isCustom: false)
        let list = [
            makeScreenshot(id: "a", ownerId: "o", game: one),
            makeScreenshot(id: "b", ownerId: "o", game: two),
            makeScreenshot(id: "c", ownerId: "other", game: one),
        ]
        let result = list.applying(change: .gameCleared(ownerId: "o", gameId: "steam:1", count: 1))
        #expect(result.map(\.id) == ["b", "c"])
    }
}

struct RecompilationTests {
    @Test func workingCountCountsOnlyWorkingFeatures() {
        let tested = RecompilationTested(level: .gold, testedVersion: nil, features: [
            TestedFeatureEntry(feature: .launch, status: .works),
            TestedFeatureEntry(feature: .playtime, status: .testing),
            TestedFeatureEntry(feature: .cloudSaves, status: .unsupported),
            TestedFeatureEntry(feature: .controller, status: .works),
        ])
        #expect(tested.workingCount == 2)
        #expect(RecompilationTested(level: .untested, testedVersion: nil, features: []).workingCount == 0)
    }
}

struct LeaderboardTests {
    @Test func userSummaryMarksBannerOwnersAsSubscribers() {
        let withBanner = LeaderboardUser(id: "1", displayName: "A", avatarUrl: "av", bannerUrl: "b")
        #expect(withBanner.toSummary() == UserSummary(id: "1", displayName: "A", avatarUrl: "av", isCloudSubscriber: true))
        let plain = LeaderboardUser(id: "2", displayName: "B", avatarUrl: nil, bannerUrl: nil)
        #expect(!plain.toSummary().isCloudSubscriber)
    }

    @Test func apiValues() {
        #expect(LeaderboardPeriod.week.apiValue == "week")
        #expect(LeaderboardPeriod.allTime.apiValue == "all")
        #expect(LeaderboardScope.global.apiValue == "global")
        #expect(LeaderboardScope.friends.apiValue == "friends")
    }

    @Test func metricIds() {
        #expect([LeaderboardMetric.playtime, LeaderboardMetric.games, LeaderboardMetric.achievements, LeaderboardMetric.streak] == ["playtime", "games", "achievements", "streak"])
    }

    @Test func entryAndViewerDefaults() {
        let user = LeaderboardUser(id: "1", displayName: "A", avatarUrl: nil, bannerUrl: nil)
        #expect(LeaderboardEntry(rank: 1, value: 2, user: user).rankChange == nil)
        #expect(LeaderboardViewer(rank: nil, value: 0, toNext: nil, toTop: nil).rankChange == nil)
    }

    @Test func unavailableErrorMessage() {
        #expect(LeaderboardUnavailableError().localizedDescription == "Leaderboards are not enabled for this account")
    }

    @Test func localDateParsesIsoDates() {
        #expect(LocalDate(iso: "2025-02-28") == LocalDate(year: 2025, month: 2, day: 28))
        #expect(LocalDate(iso: "2025-12-15T10:20:30Z") == LocalDate(year: 2025, month: 12, day: 15))
        #expect(LocalDate(iso: "2024-02-29") != nil)
        #expect(LocalDate(iso: "2025-02-29") == nil)
        #expect(LocalDate(iso: "2025-13-01") == nil)
        #expect(LocalDate(iso: "2025-04-31") == nil)
        #expect(LocalDate(iso: "25-1-1") == nil)
        #expect(LocalDate(iso: "") == nil)
    }

    @Test func localDateOrdersChronologicallyAndPrintsIso() {
        #expect(LocalDate(year: 2024, month: 12, day: 31) < LocalDate(year: 2025, month: 1, day: 1))
        #expect(LocalDate(year: 2025, month: 1, day: 9) < LocalDate(year: 2025, month: 1, day: 10))
        #expect(LocalDate(year: 2025, month: 3, day: 5).iso == "2025-03-05")
    }
}

struct UserTests {
    @Test func profileSouvenirsTotalDefaultsToTheLoadedCount() {
        let souvenir = Souvenir(
            id: "s", game: GameSummary(id: "g", title: "t", coverUrl: "c"), achievementName: "a",
            achievementDescription: nil, achievementIconUrl: "i", screenshotUrl: "u", likes: 0,
            capturedAt: 0, unlockedAt: 0
        )
        func profile(total: Int? = nil) -> UserProfile {
            UserProfile(
                user: makeUser(), backgroundUrl: nil, friendCode: nil, presence: .offline, currentGame: nil,
                stats: ProfileStats(games: 0, playtimeHours: 0, friends: 0), relation: .unrelated,
                recentGames: [], reviews: [], souvenirs: [souvenir, souvenir], souvenirsTotal: total
            )
        }
        #expect(profile().souvenirsTotal == 2)
        #expect(profile(total: 40).souvenirsTotal == 40)
        #expect(profile().bio == "")
        #expect(!profile().isPrivate)
    }

    @Test func visibilityLabels() {
        #expect(ProfileVisibility.allCases.map(\.label) == ["Public", "Friends only", "Private"])
    }

    @Test func settingsDefaults() {
        let settings = UserSettings(profileVisibility: .public, appVersion: "1", cloud: nil)
        #expect(settings.allowCloudGifts)
        #expect(settings.username == nil)
    }

    @Test func limits() {
        #expect(ProfileTextLimits.bioLength == 255)
        #expect(ProfileImageLimits.avatarBytes == 10_485_760)
        #expect(ProfileImageLimits.bannerBytes == 20_971_520)
    }
}

struct NotificationTests {
    @Test func kindsCompareByPayload() {
        #expect(NotificationKind.badgeReceived(badgeTitle: "a") == .badgeReceived(badgeTitle: "a"))
        #expect(NotificationKind.badgeReceived(badgeTitle: "a") != .badgeReceived(badgeTitle: "b"))
        #expect(NotificationKind.screenshotLiked(gameTitle: nil, count: 1) == .screenshotLiked(gameTitle: nil, count: 1, target: nil))
    }
}

struct CloudTests {
    @Test func snapshotVariantsCompareByDigits() {
        #expect(SnapshotVariant.steamAccount(lastDigits: "1") != .profile(lastDigits: "1"))
        #expect(SnapshotVariant.profile(lastDigits: "1") == .profile(lastDigits: "1"))
    }
}
