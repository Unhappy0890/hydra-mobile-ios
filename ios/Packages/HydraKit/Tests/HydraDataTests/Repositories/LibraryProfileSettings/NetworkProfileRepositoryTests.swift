import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

/// The profile cases of Android's `NetworkRepositoriesTest` and `AccountRepositoriesTest`.
@Suite struct NetworkProfileRepositoryTests {
    private let table = RouteTable()
    private let offline = testOfflineStore()
    private let network = TestNetwork()

    private static let me = """
    {"id":"Me000001","displayName":"Night Owl","profileVisibility":"FRIENDS",
     "subscription":{"expiresAt":"2999-01-01T23:59:59.999Z","plan":{"type":"Cloud"}}}
    """

    private func account(signedIn: Bool, api: HydraAPI? = nil) -> AccountRepository {
        AccountRepository(api: api ?? table.api, session: TestSession(signedIn: signedIn), offline: offline.store, network: network)
    }

    private func profiles(
        signedIn: Bool = false,
        api: HydraAPI? = nil,
        friends: any FriendsRepository = ControllableFriends()
    ) -> NetworkProfileRepository {
        NetworkProfileRepository(
            api: api ?? table.api,
            account: account(signedIn: signedIn, api: api),
            friends: friends,
            session: TestSession(signedIn: signedIn),
            offline: offline.store,
            uploadClient: table.client,
            language: { "en" }
        )
    }

    private func routeFixtures() throws {
        table["GET /users/user0001"] = .json(try fixtureText("user"))
        table["GET /users/user0001/stats"] = .json(try fixtureText("stats"))
        table["GET /users/user0001/library"] = .json(try fixtureText("library"))
        table["GET /users/user0001/reviews"] = .json(try fixtureText("ureviews"))
        table["GET /users/user0001/souvenirs"] = .empty
    }

    private func first(_ stream: AsyncThrowingStream<UserProfile, any Error>) async throws -> UserProfile {
        for try await profile in stream { return profile }
        throw TimedOut()
    }

    @Test func remoteProfileIsReadAnonymously() async throws {
        try routeFixtures()

        let profile = try await first(profiles().profile(userId: "user0001"))

        #expect(profile.relation == .unknown)
        #expect(profile.friendCode == nil)
        #expect(!profile.recentGames.isEmpty)
        #expect(profile.stats.playtimeHours > 0)
        #expect(profile.stats.playtimeTopPercent == 1.0)
        #expect(profile.stats.karma == 102)
        // Achievements and points are Hydra Cloud only; this user doesn't share them.
        #expect(profile.stats.points == nil)
        #expect(profile.souvenirs.isEmpty)
    }

    @Test func remoteProfileLibraryPagesUseTheLibraryCard() async throws {
        try routeFixtures()

        let page = try await profiles().libraryPage(userId: "user0001", sort: .playedRecently, platform: .all, skip: 0)

        let first = try #require(page.games.first)
        #expect(first.game.id == "steam:1030300")
        #expect(first.game.title == "Hollow Knight: Silksong")
        #expect(first.isFavorite)
        #expect(first.playtimeMinutes == 907194 / 60)
    }

    @Test func offlineAVisitedProfileOpensFromItsCopy() async throws {
        try routeFixtures()
        let before = try await first(profiles().profile(userId: "user0001"))

        let after = try await first(profiles(api: unreachableAPI).profile(userId: "user0001"))

        #expect(before.user == after.user)
        #expect(before.stats == after.stats)
        #expect(before.recentGames == after.recentGames)
    }

    @Test func offlineAProfileNeverVisitedIsAnErrorNotNotFound() async throws {
        do {
            _ = try await first(profiles(api: unreachableAPI).profile(userId: "user0001"))
            Issue.record("expected a failure")
        } catch {
            #expect(error as? APIError == .offline)
        }
    }

    @Test func anUnknownUserIsNotFound() async throws {
        do {
            _ = try await first(profiles().profile(userId: "nobody"))
            Issue.record("expected a failure")
        } catch {
            #expect(error is NotFoundError)
        }
    }

    @Test func ownProfileUsesTheAccountAndOthersFollowYourFriendLists() async throws {
        table["GET /profile/me"] = .json(Self.me)
        table["GET /users/Me000001"] = .json(#"{"id":"Me000001","displayName":"Night Owl","profileVisibility":"FRIENDS"}"#)
        table["GET /users/Fr000009"] = .json(#"{"id":"Fr000009","displayName":"Eva","profileVisibility":"FRIENDS"}"#)
        let friends = ControllableFriends()
        let profiles = profiles(signedIn: true, friends: friends)

        let own = try await first(profiles.profile(userId: "me"))
        #expect(own.relation == .myself)
        #expect(own.friendCode == "Me000001")
        #expect(own.user.isCloudSubscriber)
        #expect(!own.isPrivate)

        let other = try await first(profiles.profile(userId: "Fr000009"))
        // Friends-only and not friends: hidden, and you can send a request.
        #expect(other.isPrivate)
        #expect(other.relation == .unrelated)

        let light = try await firstValue(of: profiles.me()) { $0.user.id == "Me000001" }
        #expect(light.user.displayName == "Night Owl")
    }

    @Test func theRelationFollowsYourFriendListsAsTheyChange() async throws {
        table["GET /profile/me"] = .json(Self.me)
        table["GET /users/Fr000009"] = .json(#"{"id":"Fr000009","displayName":"Eva","profileVisibility":"PUBLIC"}"#)
        let friends = ControllableFriends()
        var iterator = profiles(signedIn: true, friends: friends).profile(userId: "Fr000009").makeAsyncIterator()

        var relation = try await iterator.next()?.relation
        // The first emission may precede the friend lists; both settle on none.
        if relation != .unrelated { relation = try await iterator.next()?.relation }
        #expect(relation == .unrelated)

        let user = UserSummary(id: "Fr000009", displayName: "Eva", avatarUrl: nil, isCloudSubscriber: false)
        friends.requestList.send([FriendRequest(id: "r", user: user, direction: .sent, createdAt: 0)])
        #expect(try await iterator.next()?.relation == .requestSent)
        friends.requestList.send([FriendRequest(id: "r", user: user, direction: .received, createdAt: 0)])
        #expect(try await iterator.next()?.relation == .requestReceived)
        friends.requestList.send([])
        friends.friendList.send([Friend(user: user, presence: .online, currentGame: nil)])
        var last: Relation?
        while last != .friends, let next = try await iterator.next() { last = next.relation }
        #expect(last == .friends)
    }

    @Test func aPrivateProfileHidesItsDataButNotItsBadges() async throws {
        table["GET /users/Pr000001"] = .json(#"{"id":"Pr000001","displayName":"Hidden","profileVisibility":"PRIVATE","friends":[{"id":"F1","displayName":"A"}],"badges":["x"]}"#)
        table["GET /badges"] = .json(#"[{"name":"x","title":"Ex","description":"d","badge":{"url":"https://cdn/x.png"}}]"#)

        let profile = try await first(profiles().profile(userId: "Pr000001"))

        #expect(profile.isPrivate)
        #expect(profile.friends.isEmpty)
        #expect(profile.badges.map(\.title) == ["Ex"])
        #expect(table.sent("GET", "/users/Pr000001/stats").isEmpty)
        #expect(table.sent("GET", "/users/Pr000001/reviews").isEmpty)
        #expect(table.sent("GET", "/users/Pr000001/souvenirs").isEmpty)
    }

    @Test func badgeNamesComeFromYourOwnProfile() async throws {
        table["GET /profile/me"] = .json(Self.me)
        table["GET /users/Me000001"] = .json(#"{"id":"Me000001","displayName":"Night Owl","badges":["TESTER_NEO","x","x"]}"#)

        #expect(try await profiles(signedIn: true).badgeNames() == ["TESTER_NEO", "x"])
        #expect(try await profiles(signedIn: false).badgeNames() == nil)
    }

    @Test func badgeNamesAreUnknownWhenTheProfileFails() async throws {
        table["GET /profile/me"] = .json(Self.me)
        table["GET /users/Me000001"] = .json("{}", status: 500)

        #expect(try await profiles(signedIn: true).badgeNames() == nil)
    }

    @Test func meIsAPlaceholderUntilTheAccountLoads() async throws {
        let signedOut = try await firstValue(of: profiles(signedIn: false).me()) { _ in true }
        #expect(signedOut.user.id == "guest")
        #expect(signedOut.user.displayName == "Guest")

        // Signed in, but /profile/me hasn't answered.
        let signedIn = try await firstValue(of: profiles(signedIn: true).me()) { _ in true }
        #expect(signedIn.user.id == "me")
    }

    @Test func profileLibraryPagesFilterAndSouvenirActionsUseTheOwnersPaths() async throws {
        let pinned = #"{"objectId":"5","shop":"steam","title":"Pinned","isPinned":true,"achievementCount":10,"unlockedAchievementCount":10}"#
        let page = ["1", "2", "3", "4", "6"].map {
            #"{"objectId":"\#($0)","shop":"steam","title":"Game \#($0)","playTimeInSeconds":7260}"#
        }.joined(separator: ",")
        table["GET /users/Fr000009/library"] = .json(#"{"library":[\#(page)],"pinnedGames":[\#(pinned)],"totalCount":7}"#)
        table["POST /users/Fr000009/souvenirs/Sv000001/like"] = .empty
        table["POST /users/Fr000009/report"] = .empty
        let profiles = profiles(signedIn: true)

        let library = try await profiles.libraryPage(userId: "Fr000009", sort: .playtime, platform: .pc, skip: 0, take: 5)

        #expect(library.games.map(\.game.id) == ["steam:1", "steam:2", "steam:3", "steam:4", "steam:6"])
        #expect(library.pinned.single?.isPinned == true)
        #expect(library.total == 7)
        #expect(library.nextSkip == 5)
        let request = try #require(table.sent("GET", "/users/Fr000009/library").single)
        #expect(request.query("sortBy") == "playtime")
        // PC is Steam and Epic games, as the desktop asks for them.
        #expect(request.queryItems.filter { $0.name == "shop" }.compactMap(\.value) == ["steam", "epic"])

        #expect(try await profiles.toggleSouvenirLike(ownerId: "Fr000009", souvenirId: "Sv000001"))
        // Refused likes report back, so the screen can undo its optimistic heart.
        #expect(try await profiles.toggleSouvenirLike(ownerId: "Fr000009", souvenirId: "Sv000404") == false)
        #expect(try await profiles.reportUser(userId: "Fr000009", reason: .sexualContent, description: "  spam links "))
        let body = table.sent("POST", "/users/Fr000009/report").single?.json
        #expect(body?["reason"] as? String == "sexual_content")
        #expect(body?["description"] as? String == "spam links")
    }

    @Test func libraryPagesAreSmallestFiveAndTheLastOneHasNoNext() async throws {
        table["GET /users/U1/library"] = .json(#"{"library":[{"objectId":"1","shop":"steam","title":"One"}],"totalCount":1}"#)
        let profiles = profiles()

        let page = try await profiles.libraryPage(userId: "U1", sort: .achievements, platform: .classics, skip: 0, take: 1)

        #expect(page.nextSkip == nil)
        let request = try #require(table.sent("GET", "/users/U1/library").single)
        #expect(request.query("take") == "5")
        #expect(request.query("sortBy") == "achievementCount")
        #expect(request.queryItems.filter { $0.name == "shop" }.compactMap(\.value) == ["launchbox"])
    }

    @Test func souvenirPagesReportHiddenReasonsAndTheNextOffset() async throws {
        table.on("GET /users/U1/souvenirs") { request in
            request.query("skip") == "0"
                ? .json(#"{"items":[{"id":"s1","objectId":"1","shop":"steam","imageUrl":"https://i/1.png"},{"id":"s2","objectId":"2","shop":"steam","imageUrl":"https://i/2.png"}],"total":5}"#)
                : .json(#"{"items":[],"total":5,"hiddenReason":"FRIENDS_ONLY","hasReachedLimit":true}"#)
        }
        let profiles = profiles()

        let first = try await profiles.souvenirPage(userId: "U1", sort: .rarest, skip: 0, take: 2)
        #expect(first.souvenirs.count == 2)
        #expect(first.total == 5)
        #expect(first.nextSkip == 2)
        #expect(table.sent("GET", "/users/U1/souvenirs").first?.query("sortBy") == "rare")

        let second = try await profiles.souvenirPage(userId: "U1", sort: .rarest, skip: 2, take: 2)
        #expect(second.hidden == .friendsOnly)
        #expect(second.limitReached)
        #expect(second.nextSkip == nil)
        #expect(second.total == 5.clamped(atLeast: 2))
    }

    @Test func friendPagesStopAtTheTotal() async throws {
        table["GET /users/U1/friends"] = .json(#"{"totalFriends":6,"friends":[{"id":"a","displayName":"A"},{"id":"b","displayName":"B"},{"id":"c","displayName":"C"},{"id":"d","displayName":"D"},{"id":"e","displayName":"E","isOnline":true}]}"#)

        let page = try await profiles().friendPage(userId: "U1", skip: 0, take: 5)

        #expect(page.total == 6)
        #expect(page.nextSkip == 5)
        // Lists of other users don't say who's online, so no presence rather than a wrong one.
        #expect(page.friends.map(\.presence) == [.unknown, .unknown, .unknown, .unknown, .online])
    }

    @Test func souvenirEditsReachTheApi() async throws {
        table["PATCH /profile/souvenirs/S1/visibility"] = .empty
        table["DELETE /profile/souvenirs/S1"] = .json("{}", code: 500)
        table["POST /users/O1/souvenirs/S1/report"] = .empty
        let profiles = profiles(signedIn: true)

        #expect(try await profiles.setSouvenirVisibility(souvenirId: "S1", visibility: .friendsOnly))
        #expect(table.sent("PATCH", "/profile/souvenirs/S1/visibility").single?.json["visibility"] as? String == "FRIENDS")
        #expect(try await profiles.deleteSouvenir(souvenirId: "S1") == false)
        #expect(try await profiles.reportSouvenir(ownerId: "O1", souvenirId: "S1", reason: .spam, description: "   "))
        // A blank description is left out: the API refuses an empty one.
        #expect(table.sent("POST", "/users/O1/souvenirs/S1/report").single?.json["description"] == nil)
    }

    @Test func profileDetailsAreCheckedThenSavedIntoTheAccount() async throws {
        table["GET /profile/me"] = .json(Self.me)
        table["PATCH /profile"] = .empty
        let account = account(signedIn: true)
        _ = try await eventually { account.currentMe }
        let profiles = NetworkProfileRepository(
            api: table.api, account: account, friends: ControllableFriends(), session: TestSession(signedIn: true),
            offline: offline.store, uploadClient: table.client, language: { "en" }
        )

        #expect(try await profiles.updateProfileDetails(displayName: nil, bio: nil) == .saved)
        #expect(try await profiles.updateProfileDetails(displayName: "ab", bio: nil) == .failed)
        #expect(try await profiles.updateProfileDetails(displayName: nil, bio: String(repeating: "x", count: 256)) == .failed)
        #expect(table.sent("PATCH", "/profile").filter { $0.json["displayName"] != nil || $0.json["bio"] != nil }.isEmpty)

        #expect(try await profiles.updateProfileDetails(displayName: "  Day Owl ", bio: " hi ") == .saved)
        let body = try #require(table.sent("PATCH", "/profile").last { $0.json["displayName"] != nil }?.json)
        #expect(body["displayName"] as? String == "Day Owl")
        #expect(body["bio"] as? String == "hi")
        #expect(account.currentMe?.displayName == "Day Owl")
        #expect(account.currentMe?.bio == "hi")

        table["PATCH /profile"] = .json("{}", code: 500)
        #expect(try await profiles.updateProfileDetails(displayName: "Other", bio: nil) == .failed)
        #expect(account.currentMe?.displayName == "Day Owl")
    }

    @Test func imageUploadsAreCheckedUploadedAndRecorded() async throws {
        table["GET /profile/me"] = .json(Self.me)
        table["PATCH /profile"] = .empty
        table["POST /presigned-urls/profile-image"] = .json(#"{"presignedUrl":"https://storage.example/up/avatar","profileImageUrl":"https://cdn/avatar.jpeg"}"#)
        table["POST /presigned-urls/background-image"] = .json(#"{"presignedUrl":"https://storage.example/up/banner","backgroundImageUrl":"https://cdn/banner.png"}"#)
        table["PUT /up/avatar"] = .empty
        table["PUT /up/banner"] = .empty
        let account = account(signedIn: true)
        _ = try await eventually { account.currentMe }
        let profiles = NetworkProfileRepository(
            api: table.api, account: account, friends: ControllableFriends(), session: TestSession(signedIn: true),
            offline: offline.store, uploadClient: table.client, language: { "en" }
        )
        let bytes = Data(repeating: 1, count: 8)

        #expect(try await profiles.uploadProfileImage(bytes: bytes, mimeType: "image/bmp") == .unsupported)
        #expect(try await profiles.uploadProfileImage(bytes: Data(count: ProfileImageLimits.avatarBytes + 1), mimeType: "image/png") == .tooLarge)
        #expect(try await profiles.uploadBanner(bytes: Data(count: ProfileImageLimits.bannerBytes + 1), mimeType: "image/png") == .tooLarge)

        #expect(try await profiles.uploadProfileImage(bytes: bytes, mimeType: "IMAGE/JPG") == .saved)
        #expect(table.sent("POST", "/presigned-urls/profile-image").single?.json["imageExt"] as? String == "jpeg")
        #expect(table.server.requests(method: "PUT", path: "/up/avatar").single?.headers["Content-Type"] == "image/jpeg")
        // The account is reloaded after a new avatar.
        #expect(table.sent("GET", "/profile/me").count >= 2)

        #expect(try await profiles.uploadBanner(bytes: bytes, mimeType: "image/png") == .saved)
        #expect(account.currentMe?.backgroundImageUrl == "https://cdn/banner.png")

        // A banner without Hydra Cloud is refused with a subscription error.
        table["PATCH /profile"] = .json(#"{"message":"subscription/required"}"#, code: 403)
        #expect(try await profiles.uploadBanner(bytes: bytes, mimeType: "image/png") == .needsCloud)
        table["PATCH /profile"] = .json("{}", code: 500)
        #expect(try await profiles.uploadBanner(bytes: bytes, mimeType: "image/png") == .failed)
        #expect(try await profiles.uploadProfileImage(bytes: bytes, mimeType: "image/png") == .failed)
    }

    @Test func removingTheBannerSendsAnExplicitNull() async throws {
        table["GET /profile/me"] = .json(Self.me.replacingOccurrences(of: #""displayName""#, with: #""backgroundImageUrl":"https://cdn/b.png","displayName""#))
        table["PATCH /profile"] = .empty
        let account = account(signedIn: true)
        _ = try await eventually { account.currentMe }
        let profiles = NetworkProfileRepository(
            api: table.api, account: account, friends: ControllableFriends(), session: TestSession(signedIn: true),
            offline: offline.store, uploadClient: table.client, language: { "en" }
        )

        #expect(try await profiles.removeBanner() == .saved)

        #expect(table.sent("PATCH", "/profile").last { $0.json["backgroundImageUrl"] != nil }?.json["backgroundImageUrl"] is NSNull)
        #expect(account.currentMe?.backgroundImageUrl == nil)
    }
}

private extension Collection {
    var single: Element? { count == 1 ? first : nil }
}

private extension Int {
    func clamped(atLeast minimum: Int) -> Int { Swift.max(self, minimum) }
}
