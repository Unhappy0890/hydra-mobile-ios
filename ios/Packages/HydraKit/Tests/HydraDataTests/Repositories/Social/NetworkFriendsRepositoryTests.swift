import Foundation
import HydraModel
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

/// The friends cases of Android's `AccountRepositoriesTest`, plus the realtime signals.
@Suite struct NetworkFriendsRepositoryTests {
    private let offline = testOfflineStore()
    private let network = TestNetwork()

    private static let twoFriends = #"""
        {"totalFriends":2,"friends":[
            {"id":"Fr000001","displayName":"Ana","isOnline":true,
             "backgroundImageUrl":"https://cdn.example/ana-banner.jpg",
             "currentGame":{"objectId":"1030300","shop":"steam","title":"Silksong","sessionDurationInSeconds":600}},
            {"id":"Fr000002","displayName":"Bia","isOnline":false}]}
        """#

    private static let ownFriend = #"""
        {"totalFriends":1,"friends":[{"id":"Fr000001","displayName":"Ana","isOnline":true}]}
        """#

    private static let ownAndAcceptedFriends = #"""
        {"totalFriends":2,"friends":[
            {"id":"Fr000001","displayName":"Ana","isOnline":true},
            {"id":"Us000004","displayName":"Duda","isOnline":true}]}
        """#

    private static let twoRequests = #"""
        [{"id":"Us000003","displayName":"Caio","type":"RECEIVED","createdAt":"2026-09-01T10:00:00.000Z"},
         {"id":"Us000004","displayName":"Duda","type":"SENT"}]
        """#

    @Test func signedOutEditsNeverReachTheApi() async throws {
        let server = StubServer()
        let friends = NetworkFriendsRepository(api: server.api, session: TestSession(signedIn: false), offline: offline.store, network: network)

        _ = try await friends.sendRequest(userId: "Fr000001")
        _ = try await friends.acceptRequest(requestId: "Us000003")
        _ = try await friends.refuseRequest(requestId: "Us000003")
        _ = try await friends.cancelRequest(requestId: "Us000004")
        _ = try await friends.undoFriendship(userId: "Fr000001")
        _ = try await friends.blockUser(userId: "Fr000001")

        #expect(server.requests.isEmpty)
    }

    @Test func friendsAndRequestsComeFromTheAccount() async throws {
        let server = StubServer()
        server.on("/profile/friends", json: Self.twoFriends)
        server.on("/profile/friend-requests", json: Self.twoRequests)
        server.on("/profile/friend-requests/Us000003", method: "PATCH") { _ in .empty }
        let friends = NetworkFriendsRepository(api: server.api, session: TestSession(signedIn: true), offline: offline.store, network: network)

        let list = try await firstValue(of: friends.friends()) { !$0.isEmpty }
        #expect(list.map(\.presence) == [.inGame, .offline])
        #expect(list.first?.currentGame?.game.id == "steam:1030300")
        #expect(list.map(\.bannerUrl) == ["https://cdn.example/ana-banner.jpg", nil])
        #expect(list.map(\.user.isCloudSubscriber) == [true, false])
        let pending = try await firstValue(of: friends.requests()) { !$0.isEmpty }
        #expect(pending.map(\.direction) == [.received, .sent])

        _ = try await friends.acceptRequest(requestId: "Us000003")
        let answers = server.requests(method: "PATCH", path: "/profile/friend-requests/Us000003")
        #expect(answers.count == 1)
        #expect(answers.first?.json as? [String: String] == ["requestState": "ACCEPTED"])
    }

    @Test func offlineFriendsShowTheLastCopy() async throws {
        let server = StubServer()
        server.on("/profile/friends", json: #"""
            {"totalFriends":1,"friends":[{"id":"Fr000001","displayName":"Ana","isOnline":true,
             "currentGame":{"objectId":"1030300","shop":"steam","title":"Silksong","sessionDurationInSeconds":600}}]}
            """#)
        server.on("/profile/friend-requests", json: #"[{"id":"Us000003","displayName":"Caio","type":"RECEIVED"}]"#)
        let online = NetworkFriendsRepository(api: server.api, session: TestSession(signedIn: true), offline: offline.store, network: network)
        _ = try await firstValue(of: online.friends()) { !$0.isEmpty }
        _ = try await firstValue(of: online.requests()) { !$0.isEmpty }

        // The app opens again with no connection.
        let friends = NetworkFriendsRepository(
            api: HydraAPI(client: unreachableClient()),
            session: TestSession(signedIn: true),
            offline: offline.store,
            network: TestNetwork(online: false)
        )

        // Whether a friend is online or playing was true when saved, not now.
        let ana = try #require(try await firstValue(of: friends.friends()) { !$0.isEmpty }.first)
        #expect(ana.presence == .unknown)
        #expect(ana.currentGame == nil)
        #expect(try await firstValue(of: friends.requests()) { !$0.isEmpty }.map(\.user.displayName) == ["Caio"])
    }

    // MARK: Beyond the Kotlin tests

    @Test func allFriendsArePagedThrough() async throws {
        let server = StubServer()
        let page = (0..<100).map { #"{"id":"F\#($0)","displayName":"Friend \#($0)"}"# }.joined(separator: ",")
        server.on("/profile/friends") { request in
            request.query("skip") == "0"
                ? .json(#"{"totalFriends":101,"friends":[\#(page)]}"#)
                : .json(#"{"totalFriends":101,"friends":[{"id":"F100","displayName":"Friend 100"}]}"#)
        }
        server.on("/profile/friend-requests", json: "[]")
        let friends = NetworkFriendsRepository(api: server.api, session: TestSession(signedIn: true), offline: offline.store, network: network)

        let list = try await firstValue(of: friends.friends()) { !$0.isEmpty }
        #expect(list.count == 101)
        #expect(server.requests(method: "GET", path: "/profile/friends").map { $0.query("skip") } == ["0", "100"])
        #expect(server.requests(method: "GET", path: "/profile/friends").first?.query("take") == "100")
    }

    @Test func realtimeSignalsUpdatePresenceAndReload() async throws {
        let server = StubServer()
        server.on("/profile/friends", json: Self.twoFriends)
        server.on("/profile/friend-requests", json: Self.twoRequests)
        let signals = FriendSignals()
        let friends = NetworkFriendsRepository(
            api: server.api,
            session: TestSession(signedIn: true),
            offline: offline.store,
            network: network,
            friendSignals: signals
        )
        _ = try await firstValue(of: friends.friends()) { !$0.isEmpty }
        _ = try await firstValue(of: friends.requests()) { !$0.isEmpty }

        signals.emit(.presence(friendId: "Fr000002", online: true))
        let online = try await firstValue(of: friends.friends()) { $0.last?.presence == .online }
        #expect(online.first?.presence == .inGame)

        signals.emit(.presence(friendId: "Fr000001", online: false))
        let offlineAna = try await firstValue(of: friends.friends()) { $0.first?.presence == .offline }
        #expect(offlineAna.first?.currentGame == nil)

        signals.emit(.requests)
        try await waitUntil { server.requests(method: "GET", path: "/profile/friend-requests").count == 2 }
        try await waitUntil { server.requests(method: "GET", path: "/profile/friends").count == 2 }

        // A burst of game sessions reloads once now and once after the throttle, not per signal.
        let before = server.requests(method: "GET", path: "/profile/friends").count
        for _ in 0..<5 { signals.emit(.gameSession) }
        try await waitUntil { server.requests(method: "GET", path: "/profile/friends").count == before + 1 }
        try await Task.sleep(for: .milliseconds(200))
        #expect(server.requests(method: "GET", path: "/profile/friends").count == before + 1)
    }

    @Test func anAnsweredRequestReloadsFriendsToo() async throws {
        let server = StubServer()
        let accepted = Mutex(false)
        server.on("/profile/friends") { _ in
            .json(accepted.withLock { $0 } ? Self.ownAndAcceptedFriends : Self.ownFriend)
        }
        server.on("/profile/friend-requests") { _ in
            .json(accepted.withLock { $0 } ? "[]" : #"[{"id":"Us000004","displayName":"Duda","type":"SENT"}]"#)
        }
        let signals = FriendSignals()
        let friends = NetworkFriendsRepository(
            api: server.api,
            session: TestSession(signedIn: true),
            offline: offline.store,
            network: network,
            friendSignals: signals
        )
        _ = try await firstValue(of: friends.friends()) { $0.count == 1 }
        _ = try await firstValue(of: friends.requests()) { $0.count == 1 }

        accepted.withLock { $0 = true }
        signals.emit(.requests)

        let list = try await firstValue(of: friends.friends()) { $0.count == 2 }
        #expect(list.map(\.user.id) == ["Fr000001", "Us000004"])
        _ = try await firstValue(of: friends.requests()) { $0.isEmpty }
    }

    @Test func signingOutEmptiesTheLists() async throws {
        let server = StubServer()
        server.on("/profile/friends", json: Self.twoFriends)
        server.on("/profile/friend-requests", json: Self.twoRequests)
        let session = TestSession(signedIn: true)
        let friends = NetworkFriendsRepository(api: server.api, session: session, offline: offline.store, network: network)
        _ = try await firstValue(of: friends.friends()) { !$0.isEmpty }

        session.state.send(false)

        _ = try await firstValue(of: friends.friends()) { $0.isEmpty }
        _ = try await firstValue(of: friends.requests()) { $0.isEmpty }
    }

    @Test func aFailedEditPutsTheListBack() async throws {
        let server = StubServer()
        server.on("/profile/friends", json: Self.twoFriends)
        server.on("/profile/friend-requests", json: Self.twoRequests)
        let friends = NetworkFriendsRepository(api: server.api, session: TestSession(signedIn: true), offline: offline.store, network: network)
        _ = try await firstValue(of: friends.friends()) { $0.count == 2 }

        // No route for the delete: the API refuses it, and the friend comes back.
        #expect(try await !friends.undoFriendship(userId: "Fr000001"))
        #expect(try await firstValue(of: friends.friends()).count == 2)
        #expect(server.requests(method: "DELETE", path: "/profile/friend-requests/Fr000001").count == 1)
    }

    @Test func friendCodesAreLookedUpTrimmed() async throws {
        let server = StubServer()
        server.on("/users/Fr000009", json: #"{"id":"Fr000009","displayName":"Eva","profileVisibility":"PUBLIC","hasActiveSubscription":true}"#)
        let friends = NetworkFriendsRepository(api: server.api, session: TestSession(signedIn: false), offline: offline.store, network: network)

        #expect(try await friends.findByFriendCode(code: "  Fr000009 ") == UserSummary(id: "Fr000009", displayName: "Eva", avatarUrl: nil, isCloudSubscriber: true))
        #expect(try await friends.findByFriendCode(code: "   ") == nil)
        #expect(try await friends.findByFriendCode(code: "nobody") == nil)
    }
}
