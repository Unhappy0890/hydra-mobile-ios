import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

/// When `NetworkChatRepository` keeps the socket open (signed in, in the foreground, online), what
/// it does each time it opens, and that nothing it started outlives the session.
@Suite struct ChatSocketLifecycleTests {
    private let routes = ChatRoutes()
    private let offline = testOfflineStore()
    private let network = TestNetwork()
    private let session = TestSession(signedIn: true)
    private let signals = FriendSignals()
    private let kael = UserSummary(id: "Fr000001", displayName: "Kael", avatarUrl: nil, isCloudSubscriber: false)

    init() {
        routes["GET /profile/me"] = route(#"{"id":"Me000001","displayName":"Night Owl"}"#)
        routes["GET /profile/chats/unread"] = route(#"{"totalUnread":0,"conversations":[]}"#)
        routes["POST /auth/realtime"] = route(#"{"token":"rt1","url":"wss://realtime.test/socket","expiresIn":300}"#)
        routes["GET /features"] = route(#"["CHAT_IMAGES"]"#)
        routes["GET /profile/chats/Fr000001/messages"] = route(
            #"{"messages":[{"seq":1,"senderId":"Fr000001","body":"hey","clientNonce":"n1","createdAt":"2026-10-09T14:01:00.000Z"}],"hasMore":false,"canSend":true,"lastReadSeq":1,"unreadCount":0}"#
        )
    }

    private func repository(_ transport: FakeTransport) -> NetworkChatRepository {
        NetworkChatRepository(
            api: routes.server.api,
            session: session,
            account: AccountRepository(api: routes.server.api, session: session, offline: offline.store, network: network),
            friends: FixedFriends(friends: [Friend(user: kael, presence: .online, currentGame: nil)]),
            offline: offline.store,
            network: network,
            client: UploadServer().session,
            transport: transport,
            imagePreparer: FakeImages(),
            friendSignals: signals
        )
    }

    @Test func theSocketOpensOnlyInTheForegroundAndOnline() async throws {
        let transport = FakeTransport { _, socket in socket.open() }
        let repo = repository(transport)
        try await waitUntil { routes.sent("GET", "/features").count == 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(transport.sockets.isEmpty)

        repo.setForeground(foreground: true)
        let socket = try await eventually { transport.sockets.first }
        #expect(socket.authorization == "Bearer rt1")
        #expect(routes.sent("POST", "/auth/realtime").count == 1)

        // Into the background: the socket closes and stays closed.
        repo.setForeground(foreground: false)
        try await waitUntil { socket.closedWith == [RealtimeConnection.normalClosure] }

        // Back in front, but offline: still closed.
        network.online.send(false)
        repo.setForeground(foreground: true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(transport.sockets.count == 1)

        network.online.send(true)
        try await waitUntil { transport.sockets.count == 2 }
        session.state.send(false)
    }

    @Test func eachOpenCatchesUpAndSignalsNotifications() async throws {
        let transport = FakeTransport()
        let repo = repository(transport)
        let notifications = repo.notificationSignals
        try await repo.open(friend: kael)
        // What signing in loads, once each.
        try await waitUntil {
            routes.sent("GET", "/profile/chats/unread").count == 1
                && routes.sent("GET", "/profile/chats").count == 1
                && routes.sent("GET", "/features").count == 1
        }
        #expect(routes.sent("GET", "/profile/chats/Fr000001/messages").count == 1)

        repo.setForeground(foreground: true)
        let socket = try await eventually { transport.sockets.first }
        socket.open()

        // Opening loads it all again, the open conversation included.
        try await firstValue(of: notifications)
        try await waitUntil {
            routes.sent("GET", "/profile/chats/Fr000001/messages").count == 2
                && routes.sent("GET", "/profile/chats/unread").count == 2
                && routes.sent("GET", "/profile/chats").count == 2
                && routes.sent("GET", "/features").count == 2
        }
        try await waitUntil { repo.currentImagesEnabled }
        session.state.send(false)
    }

    @Test func socketFramesReachTheChatAndTheFriendSignals() async throws {
        let transport = FakeTransport()
        let repo = repository(transport)
        try await repo.open(friend: kael)
        let friendSignals = signals.signals()
        let notifications = repo.notificationSignals
        let incoming = repo.incomingMessages()

        repo.setForeground(foreground: true)
        let socket = try await eventually { transport.sockets.first }
        socket.open()
        socket.receive(#"{"v":1,"eventId":"p1","event":"friendPresence","payload":{"friendId":"Fr000002","isOnline":true}}"#)
        socket.receive(#"{"v":1,"eventId":"g1","event":"friendGameSession","payload":{}}"#)
        socket.receive(#"{"v":1,"eventId":"r1","event":"friendRequest","payload":{}}"#)
        socket.receive(#"{"v":1,"eventId":"n1","event":"notification","payload":{}}"#)
        socket.receive(#"""
            {"v":1,"eventId":"m2","event":"chatMessage","payload":{"senderId":"Fr000001","recipientId":"Me000001","seq":2,
             "body":"you there?","clientNonce":"n2","createdAt":"2026-10-09T14:02:00.000Z"}}
            """#)

        var received: [FriendSignal] = []
        for await signal in friendSignals {
            received.append(signal)
            if received.count == 3 { break }
        }
        #expect(received == [.presence(friendId: "Fr000002", online: true), .gameSession, .requests])
        try await firstValue(of: notifications)
        #expect(try await firstValue(of: incoming) == kael.id)
        try await waitUntil { repo.currentThread(friendId: kael.id).messages.map(\.text) == ["hey", "you there?"] }
        session.state.send(false)
    }

    @Test func signingOutClosesTheSocketAndForgetsTheSession() async throws {
        let transport = FakeTransport { _, socket in socket.open() }
        let repo = repository(transport)
        try await repo.open(friend: kael)
        repo.setForeground(foreground: true)
        let socket = try await eventually { transport.sockets.first }
        socket.receive(#"{"v":1,"eventId":"t1","event":"chatTyping","payload":{"senderId":"Fr000001"}}"#)
        try await waitUntil { repo.currentTyping == [kael.id] }
        repo.markRead(friendId: kael.id)
        repo.trustLinkHost(host: "Example.COM")
        #expect(repo.currentTrustedLinkHosts == ["example.com"])

        session.state.send(false)

        try await waitUntil { socket.closedWith == [RealtimeConnection.normalClosure] }
        try await waitUntil { repo.currentTyping.isEmpty }
        #expect(repo.currentThread(friendId: kael.id).load == .idle)
        #expect(repo.currentTrustedLinkHosts.isEmpty)
        #expect(repo.currentConversationPaging == ConversationPaging())
        #expect(!repo.currentImagesEnabled)
        #expect(try await firstValue(of: repo.conversations()).isEmpty)
        // The pending mark-read went with the session.
        try await Task.sleep(for: .milliseconds(700))
        #expect(routes.sent("POST", "/profile/chats/Fr000001/read").isEmpty)
        #expect(transport.sockets.count == 1)
    }

    @Test func theMessagesListAndTrustedHostsShowOffline() async throws {
        routes["GET /profile/chats"] = route(#"""
            {"conversations":[{"friendId":"Fr000001","friend":{"id":"Fr000001","displayName":"Kael","profileImageUrl":null},
             "lastMessage":{"seq":2,"senderId":"Me000001","body":"gg","attachmentCount":0,"createdAt":"2026-10-09T14:00:00.000Z"},
             "lastMessageAt":"2026-10-09T14:00:00.000Z"}],"nextCursor":null}
            """#)
        let online = repository(FakeTransport())
        try await waitUntil { online.currentConversationPaging.firstPageLoaded }
        online.trustLinkHost(host: "store.steampowered.com")
        try await Task.sleep(for: .milliseconds(100))

        // The app opens again with no connection.
        let offlineRepo = NetworkChatRepository(
            api: HydraAPI(client: unreachableClient()),
            session: session,
            account: AccountRepository(api: routes.server.api, session: session, offline: offline.store, network: network),
            friends: FixedFriends(),
            offline: offline.store,
            network: TestNetwork(online: false),
            client: UploadServer().session,
            transport: FakeTransport(),
            imagePreparer: FakeImages()
        )

        let rows = try await firstValue(of: offlineRepo.conversations()) { !$0.isEmpty }
        #expect(rows.map(\.friend.displayName) == ["Kael"])
        #expect(rows.first?.lastMessage == ChatPreview(text: "gg", fromMe: true))
        #expect(try await firstValue(of: offlineRepo.trustedLinkHosts) { !$0.isEmpty } == ["store.steampowered.com"])
        session.state.send(false)
    }
}
