import Foundation
import Testing
@testable import HydraNetwork

/// One representative endpoint per domain file: path, method, query and body on the wire.
@Suite struct EndpointTests {
    // MARK: Catalogue

    @Test func catalogueKeepsDefaultsInTheQuery() async throws {
        let recorder = EndpointRecorder(response: "[]")
        _ = try await recorder.api.catalogue(category: "hot", take: 5)
        let sent = recorder.request
        #expect(sent.method == "GET")
        #expect(sent.path == "/catalogue/hot")
        #expect(sent.query == "take=5&skip=0")
    }

    @Test func searchPostsTheRequestBody() async throws {
        let recorder = EndpointRecorder(response: #"{"edges":[],"count":0}"#)
        let request = CatalogueSearchRequestDTO(title: "hollow", shops: ["launchbox"], take: 12, skip: 24)
        _ = try await recorder.api.search(request: request)
        let sent = recorder.request
        #expect(sent.method == "POST")
        #expect(sent.path == "/catalogue/search")
        let body = try #require(sent.body)
        #expect(body.contains(#""title":"hollow""#))
        #expect(body.contains(#""shops":["launchbox"]"#))
        #expect(body.contains(#""take":12"#) && body.contains(#""skip":24"#))
        #expect(!body.contains("platforms") && !body.contains("releaseYear"))
    }

    @Test func nullBodyAnswersNilForOptionalReturns() async throws {
        let recorder = EndpointRecorder(response: "null")
        let details = try await recorder.api.shopDetails(shop: "launchbox", objectId: "7", language: "pt-BR")
        #expect(details == nil)
        #expect(recorder.request.path == "/games/launchbox/7/shop-details")
        #expect(recorder.request.query == "language=pt-BR")
    }

    // MARK: Games

    @Test func achievementsPathAndLanguage() async throws {
        let recorder = EndpointRecorder(response: "[]")
        _ = try await recorder.api.achievements(shop: "steam", objectId: "1030300", language: "en")
        #expect(recorder.request.method == "GET")
        #expect(recorder.request.path == "/games/steam/1030300/achievements")
        #expect(recorder.request.query == "language=en")
    }

    @Test func gameArtworkSendsFiltersAsQueryMap() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.gameArtwork(shop: "steam", objectId: "1", kind: "grids", filters: ["styles": "alternate", "dimensions": "600x900"])
        #expect(recorder.request.path == "/games/steam/1/artwork/grids")
        #expect(recorder.request.query == "dimensions=600x900&styles=alternate")
    }

    // MARK: Reviews

    @Test func reviewsDropNilRecompilationSlug() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.reviews(shop: "steam", objectId: "1", sortBy: "newest")
        #expect(recorder.request.path == "/games/steam/1/reviews")
        #expect(recorder.request.query == "sortBy=newest&take=20&skip=0")

        let withSlug = EndpointRecorder()
        _ = try await withSlug.api.reviews(shop: "launchbox", objectId: "1", sortBy: "newest", recompilationSlug: "ship")
        #expect(withSlug.request.query == "sortBy=newest&take=20&skip=0&recompilationSlug=ship")
    }

    @Test func voteReviewPutsTheVoteInThePath() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.voteReview(shop: "steam", objectId: "1", reviewId: "r1", vote: "upvote")
        #expect(recorder.request.method == "PUT")
        #expect(recorder.request.path == "/games/steam/1/reviews/r1/upvote")
    }

    @Test func postReviewBody() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.postReview(shop: "steam", objectId: "1", request: CreateReviewRequestDTO(reviewHtml: "<p>ok</p>", score: 5))
        #expect(recorder.request.method == "POST")
        #expect(recorder.request.body == #"{"reviewHtml":"<p>ok<\/p>","score":5}"#)
    }

    // MARK: Users

    @Test func userRepeatsTheShopParameter() async throws {
        let recorder = EndpointRecorder(response: #"{"id":"u1","displayName":"Neo"}"#)
        let profile = try await recorder.api.user(userId: "u1")
        #expect(profile.displayName == "Neo")
        #expect(recorder.request.path == "/users/u1")
        #expect(recorder.request.query == "shop=steam&shop=epic&shop=launchbox")
    }

    @Test func userLibraryQueryOrder() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.userLibrary(userId: "u1", shops: ["steam"])
        #expect(recorder.request.query == "take=12&skip=0&sortBy=playedRecently&shop=steam")
    }

    @Test func userSouvenirsReturnsTheRawBody() async throws {
        let recorder = EndpointRecorder(response: "")
        let data = try await recorder.api.userSouvenirs(userId: "u1", shops: ["epic"], language: "pt")
        #expect(data.isEmpty)
        #expect(recorder.request.query == "take=24&skip=0&sortBy=recent&shop=epic&language=pt")
    }

    @Test func reportUserPostsTheReason() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.reportUser(userId: "u1", request: ReportRequestDTO(reason: "spam"))
        #expect(recorder.request.method == "POST")
        #expect(recorder.request.path == "/users/u1/report")
        #expect(recorder.request.body == #"{"reason":"spam"}"#)
    }

    // MARK: Leaderboards

    @Test func leaderboardsQuery() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.leaderboards(window: "weekly", scope: "friends", take: 10, neighbors: 2)
        #expect(recorder.request.path == "/leaderboards")
        #expect(recorder.request.query == "window=weekly&scope=friends&take=10&neighbors=2")
    }

    @Test func reportLeaderboardEntryBody() async throws {
        let recorder = EndpointRecorder()
        let context = LeaderboardReportContextDTO(source: "leaderboard", metric: "playtime", window: "weekly", scope: "global", rank: 1, value: 3.5)
        try await recorder.api.reportLeaderboardEntry(userId: "u1", request: LeaderboardReportRequestDTO(reason: "cheating", context: context))
        let body = try #require(recorder.request.body)
        #expect(body.contains(#""context":{"#) && body.contains(#""rank":1"#) && body.contains(#""value":3.5"#))
    }

    // MARK: Screenshots

    @Test func updateScreenshotKeepsAnExplicitNull() async throws {
        let recorder = EndpointRecorder(response: #"{"id":"s1","owner":{"id":"u1"}}"#)
        _ = try await recorder.api.updateScreenshot(id: "s1", request: UpdateScreenshotRequestDTO(customGameTitle: .null))
        #expect(recorder.request.method == "PATCH")
        #expect(recorder.request.path == "/profile/screenshots/s1")
        #expect(recorder.request.body == #"{"customGameTitle":null}"#)
    }

    @Test func screenshotCommentsCursorIsOptional() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.screenshotComments(userId: "u1", id: "s1", sort: "top")
        #expect(recorder.request.path == "/users/u1/screenshots/s1/comments")
        #expect(recorder.request.query == "sort=top&take=20")
    }

    @Test func deleteGameScreenshotsIsADeleteWithQuery() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.deleteGameScreenshots(shop: "steam", objectId: "1")
        #expect(recorder.request.method == "DELETE")
        #expect(recorder.request.path == "/profile/screenshots")
        #expect(recorder.request.query == "shop=steam&objectId=1")
    }

    // MARK: Profile

    @Test func updateProfileFieldsSendsTheObjectAsIs() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.updateProfileFields(body: ["bio": .null, "displayName": .string("Neo")])
        #expect(recorder.request.method == "PATCH")
        #expect(recorder.request.path == "/profile")
        #expect(recorder.request.body == #"{"bio":null,"displayName":"Neo"}"#)
    }

    @Test func imageUploadUrlBody() async throws {
        let recorder = EndpointRecorder(response: #"{"presignedUrl":"https://s3","profileImageUrl":"https://cdn"}"#)
        let upload = try await recorder.api.profileImageUploadUrl(request: ImageUploadRequestDTO(imageExt: "png", imageLength: 1234))
        #expect(upload.profileImageUrl == "https://cdn")
        #expect(recorder.request.path == "/presigned-urls/profile-image")
        #expect(recorder.request.body == #"{"imageExt":"png","imageLength":1234}"#)
    }

    // MARK: Cloud

    @Test func renameGameArtifactPutsTheLabel() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.renameGameArtifact(id: "a1", request: GameArtifactLabelDTO(label: "Before boss"))
        #expect(recorder.request.method == "PUT")
        #expect(recorder.request.path == "/profile/games/artifacts/a1")
        #expect(recorder.request.body == #"{"label":"Before boss"}"#)
    }

    @Test func deleteCloudSnapshotsQuery() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.deleteCloudSnapshots(shop: "launchbox", objectId: "9", recompilationSlug: "ship")
        #expect(recorder.request.method == "DELETE")
        #expect(recorder.request.query == "shop=launchbox&objectId=9&recompilationSlug=ship")
    }

    // MARK: Notifications

    @Test func notificationsFilterIsOptional() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.notifications(take: 20, skip: 0)
        #expect(recorder.request.path == "/profile/notifications")
        #expect(recorder.request.query == "take=20&skip=0")
    }

    @Test func markNotificationReadPatchesWithTheId() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.markNotificationRead(id: "n1", request: MarkNotificationReadDTO(id: "n1"))
        #expect(recorder.request.method == "PATCH")
        #expect(recorder.request.path == "/profile/notifications/n1/read")
        #expect(recorder.request.body == #"{"id":"n1"}"#)
    }

    @Test func registerPushTokenPutsTheInstallation() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.registerPushToken(request: RegisterPushTokenRequestDTO(installationId: "i", platform: "ios", language: "en"))
        #expect(recorder.request.method == "PUT")
        #expect(recorder.request.path == "/profile/push-token")
    }

    // MARK: Library

    @Test func addGameSendsExplicitNulls() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.addGame(body: HydraAPI.addGameBody(shop: "steam", objectId: "42"))
        #expect(recorder.request.method == "POST")
        #expect(recorder.request.path == "/profile/games")
        #expect(recorder.request.body == #"{"lastTimePlayed":null,"objectId":"42","playTimeInMilliseconds":0,"shop":"steam"}"#)
    }

    @Test func myGamesDefaults() async throws {
        let recorder = EndpointRecorder(response: "[]")
        _ = try await recorder.api.myGames()
        #expect(recorder.request.query == "take=100&skip=0")
        let launchbox = EndpointRecorder(response: "[]")
        _ = try await launchbox.api.myGames(shop: "launchbox")
        #expect(launchbox.request.query == "take=100&skip=0&shop=launchbox")
    }

    @Test func hiddenGamesRepeatsShop() async throws {
        let recorder = EndpointRecorder(response: "[]")
        _ = try await recorder.api.hiddenGames(shops: ["steam", "epic"])
        #expect(recorder.request.path == "/profile/games/hidden")
        #expect(recorder.request.query == "take=100&skip=0&shop=steam&shop=epic")
    }

    @Test func unhideIsADelete() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.unhideGame(shop: "steam", objectId: "1")
        #expect(recorder.request.method == "DELETE")
        #expect(recorder.request.path == "/profile/games/steam/1/hide")
        #expect(recorder.request.body == nil)
    }

    // MARK: Friends

    @Test func answerFriendRequestPatches() async throws {
        let recorder = EndpointRecorder()
        try await recorder.api.answerFriendRequest(userId: "u2", request: AnswerFriendRequestDTO(requestState: "ACCEPTED"))
        #expect(recorder.request.method == "PATCH")
        #expect(recorder.request.path == "/profile/friend-requests/u2")
        #expect(recorder.request.body == #"{"requestState":"ACCEPTED"}"#)
    }

    @Test func myFriendsDefaults() async throws {
        let recorder = EndpointRecorder(response: #"{"totalFriends":0,"friends":[]}"#)
        _ = try await recorder.api.myFriends()
        #expect(recorder.request.query == "take=100&skip=0")
    }

    // MARK: Chat

    @Test func chatMessagesOmitsEmptyCursors() async throws {
        let recorder = EndpointRecorder()
        _ = try await recorder.api.chatMessages(friendId: "f1", before: 10)
        #expect(recorder.request.path == "/profile/chats/f1/messages")
        #expect(recorder.request.query == "before=10&take=50")
    }

    @Test func sendChatMessageBody() async throws {
        let recorder = EndpointRecorder(response: """
            {"seq":1,"senderId":"me","body":"hi","clientNonce":"n","createdAt":"2025-01-01T00:00:00.000Z"}
            """)
        let message = try await recorder.api.sendChatMessage(friendId: "f1", request: SendChatMessageRequestDTO(body: "hi", clientNonce: "n"))
        #expect(message.seq == 1)
        #expect(recorder.request.method == "POST")
        #expect(recorder.request.body == #"{"body":"hi","clientNonce":"n"}"#)
    }

    @Test func sendChatImagesReturnsPendingOrStoredObject() async throws {
        let recorder = EndpointRecorder(status: 202, response: #"{"clientNonce":"n","status":"checking"}"#)
        let request = SendChatMessageRequestDTO(body: "", clientNonce: "n", attachments: [SendChatAttachmentDTO(id: "a1", spoiler: true)])
        let answer = try await recorder.api.sendChatImages(friendId: "f1", request: request)
        #expect(answer.status == 202)
        #expect(answer.body["status"] == .string("checking"))
        #expect(recorder.request.body == #"{"attachments":[{"id":"a1","spoiler":true}],"body":"","clientNonce":"n"}"#)
    }

    @Test func sendChatImagesReportsTheStoredStatusAndDecodesIntoTheDTO() async throws {
        let recorder = EndpointRecorder(status: 201, response: """
            {"seq":4,"senderId":"me","body":"","clientNonce":"n","createdAt":"2025-01-01T00:00:00.000Z"}
            """)
        let answer = try await recorder.api.sendChatImages(friendId: "f1", request: SendChatMessageRequestDTO(body: "", clientNonce: "n"))
        #expect(answer.status == 201)
        #expect(recorder.request.path == "/profile/chats/f1/messages")
        #expect(try JSONValue.object(answer.body).decoded(ChatMessageDTO.self).seq == 4)
    }

    @Test func sendChatImagesRejectsABodyThatIsNotAnObject() async throws {
        let recorder = EndpointRecorder(status: 201, response: "[1]")
        await #expect(throws: APIError.self) {
            _ = try await recorder.api.sendChatImages(friendId: "f1", request: SendChatMessageRequestDTO(body: "", clientNonce: "n"))
        }
    }

    @Test func chatReactionUsesTheSeqInThePath() async throws {
        let recorder = EndpointRecorder(response: #"{"seq":7}"#)
        _ = try await recorder.api.setChatReaction(friendId: "f1", seq: 7, request: ChatReactionRequestDTO(emoji: "🔥"))
        #expect(recorder.request.method == "PUT")
        #expect(recorder.request.path == "/profile/chats/f1/messages/7/reaction")
    }

    @Test func serverErrorsSurfaceAsAPIError() async throws {
        let recorder = EndpointRecorder(status: 403, response: #"{"message":"chat/not-friends"}"#)
        await #expect(throws: APIError.self) {
            _ = try await recorder.api.sendChatMessage(friendId: "f1", request: SendChatMessageRequestDTO(body: "hi", clientNonce: "n"))
        }
    }

    // MARK: Steam

    @Test func steamStoreAppDetailsGoesToTheStoreHostUnsigned() async throws {
        let recorder = EndpointRecorder(response: #"{"1":{"success":false}}"#)
        let store = SteamStoreAPI(client: recorder.client)
        let result = try await store.appDetails(appId: "1", language: "english")
        #expect(result["1"]?.success == false)
        #expect(recorder.request.path == "/api/appdetails")
        #expect(recorder.request.query == "appids=1&l=english&cc=us")
        #expect(recorder.request.authorization == nil)
    }

    @Test func steam250ListsAndExtractsAppIds() async throws {
        let html = """
            <a class="x" data-title="One" href="https://store.steampowered.com/app/10/One/">One</a>
            <a data-title="Two" href='/app/20'>Two</a>
            <a data-title="Dup" href="/app/10">Dup</a>
            <a href="/app/30">No title</a>
            """
        let recorder = EndpointRecorder(response: html)
        let page = try await Steam250API(client: recorder.client).list(list: "top250")
        #expect(recorder.request.path == "/top250")
        #expect(steam250AppIds(page) == ["10", "20"])
    }
}
