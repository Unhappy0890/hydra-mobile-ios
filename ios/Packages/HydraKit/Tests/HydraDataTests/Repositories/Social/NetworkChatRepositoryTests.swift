import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

/// Direct messages against a fake Hydra API, with socket frames fed in by hand.
/// Port of Android's `NetworkChatRepositoryTest`.
@Suite struct NetworkChatRepositoryTests {
    private let routes = ChatRoutes()
    private let uploads = UploadServer()
    private let offline = testOfflineStore()
    private let network = TestNetwork()
    private let session = TestSession(signedIn: true)
    private let images = FakeImages()
    private let transport = FakeTransport()

    private let kael = UserSummary(id: "Fr000001", displayName: "Kael", avatarUrl: nil, isCloudSubscriber: false)
    private var friends: FixedFriends { FixedFriends(friends: [Friend(user: kael, presence: .online, currentGame: nil)]) }

    init() {
        routes["GET /profile/me"] = route(#"{"id":"Me000001","displayName":"Night Owl"}"#)
        routes["GET /profile/chats/unread"] = route(#"{"totalUnread":0,"conversations":[]}"#)
    }

    private func repository(on server: StubServer? = nil) -> NetworkChatRepository {
        let api = (server ?? routes.server).api
        let account = AccountRepository(api: api, session: session, offline: offline.store, network: network)
        return NetworkChatRepository(
            api: api,
            session: session,
            account: account,
            friends: friends,
            offline: offline.store,
            network: network,
            client: uploads.session,
            transport: transport,
            imagePreparer: images
        )
    }

    private func message(_ seq: Int, _ sender: String, _ body: String, _ extra: String = "", nonce: String? = nil) -> String {
        let nonce = nonce ?? "00000000-0000-4000-8000-00000000000\(seq)"
        return #"{"seq":\#(seq),"senderId":"\#(sender)","body":"\#(body)","clientNonce":"\#(nonce)","createdAt":"2026-10-09T14:0\#(seq):00.000Z"\#(extra)}"#
    }

    private var page: String {
        #"""
        {"messages":[
        \#(message(1, "Me000001", "send me your build?", #","reactions":[{"userId":"Fr000001","emoji":"👍","updatedAt":"2026-10-09T14:05:00.000Z"}]"#)),
        \#(message(2, "Fr000001", "bleed build", #","replyToSeq":1,"replyTo":{"senderId":"Me000001","body":"send me your build?"}"#))
        ],"hasMore":true,"canSend":true,"lastReadSeq":1,"unreadCount":1}
        """#
    }

    private func envelope(_ event: String, _ payload: String) throws -> RealtimeEnvelopeDTO {
        let text = #"{"v":1,"eventId":"e-\#(event)-\#(payload.hashValue)","event":"\#(event)","payload":\#(payload)}"#
        return try HydraJSON.decoder().decode(RealtimeEnvelopeDTO.self, from: Data(text.utf8))
    }

    private func opened() async throws -> NetworkChatRepository {
        routes["GET /profile/chats/Fr000001/messages"] = route(page)
        let repo = repository()
        // Let the unread summary fetched on sign-in land first; it replaces the counts.
        try await waitUntil { !routes.sent("GET", "/profile/chats/unread").isEmpty }
        try await Task.sleep(for: .milliseconds(100))
        try await repo.open(friend: kael)
        return repo
    }

    private func thread(_ repo: NetworkChatRepository) -> ChatThread { repo.currentThread(friendId: kael.id) }

    private func conversations(_ repo: NetworkChatRepository) async throws -> [ChatConversation] {
        try await firstValue(of: repo.conversations())
    }

    @Test func openingLoadsTheLatestPageWithRepliesAndReactions() async throws {
        let thread = thread(try await opened())

        #expect(thread.load == .loaded)
        #expect(thread.hasMoreBefore)
        #expect(thread.messages.map(\.seq) == [1, 2])
        #expect(thread.messages[0].reactions == [ChatReaction(emoji: "👍", fromMe: false)])
        #expect(thread.messages[0].fromMe)
        #expect(thread.messages[1].reply == ChatReply(fromMe: true, text: "send me your build?"))
    }

    @Test func aSentMessageReplacesItsOptimisticCopy() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/messages"] = route(message(3, "Me000001", "co-op tonight?", #","replyToSeq":2"#, nonce: "NONCE"))

        let result = try await repo.send(friend: kael, text: "  co-op tonight?  ", replyToSeq: 2)

        #expect(result == .sent)
        let body = try #require(routes.sent("POST", "/profile/chats/Fr000001/messages").first).json
        #expect(body["body"] as? String == "co-op tonight?")
        #expect(body["replyToSeq"] as? Int == 2)
        let last = try #require(thread(repo).messages.last)
        #expect(last.seq == 3)
        #expect(last.status == .sent)
        #expect(thread(repo).messages.count == 3)
    }

    @Test func theSocketEchoOfYourMessageDoesNotDuplicateIt() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/messages"] = route(message(3, "Me000001", "hi", nonce: "NONCE"))
        _ = try await repo.send(friend: kael, text: "hi", replyToSeq: nil)
        let nonce = try #require(thread(repo).messages.last).id

        try await repo.handle(envelope("chatMessage", #"""
            {"senderId":"Me000001","recipientId":"Fr000001","seq":3,"body":"hi",
             "clientNonce":"\#(nonce)","createdAt":"2026-10-09T14:03:00.000Z"}
            """#))

        #expect(thread(repo).messages.map(\.seq) == [1, 2, 3])
        #expect(repo.currentTotalUnread == 0)
    }

    @Test func aRateLimitedMessageIsTakenBackForTheComposer() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/messages"] = route(#"{"message":"chat/rate-limited"}"#, code: 429)

        let result = try await repo.send(friend: kael, text: "spam", replyToSeq: nil)

        guard case .rateLimited(_, kept: false) = result else {
            Issue.record("Expected rateLimited, got \(result)")
            return
        }
        #expect(thread(repo).messages.count == 2)
    }

    @Test func notFriendsStopsSendingButKeepsTheHistory() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/messages"] = route(#"{"message":"chat/not-friends"}"#, code: 403)

        #expect(try await repo.send(friend: kael, text: "hello?", replyToSeq: nil) == .notFriends)
        #expect(!thread(repo).canSend)
        #expect(thread(repo).messages.count == 2)
    }

    @Test func anyOtherFailureKeepsTheMessageToRetryUnderTheSameNonce() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/messages"] = route(#"{"message":"oops"}"#, code: 500)
        #expect(try await repo.send(friend: kael, text: "hello", replyToSeq: nil) == .failed)
        let failed = try #require(thread(repo).messages.last)
        #expect(failed.status == .failed)

        routes["POST /profile/chats/Fr000001/messages"] = route(message(3, "Me000001", "hello", nonce: "NONCE"))
        #expect(try await repo.retry(friendId: kael.id, messageId: failed.id) == .sent)

        let bodies = routes.sent("POST", "/profile/chats/Fr000001/messages").map(\.bodyText)
        #expect(bodies.count == 2)
        #expect(bodies.allSatisfy { $0.contains(failed.id) })
        #expect(thread(repo).messages.last?.status == .sent)
    }

    @Test func reactingSavesWhatTheApiReturns() async throws {
        let repo = try await opened()
        routes["PUT /profile/chats/Fr000001/messages/2/reaction"] = route(
            #"{"seq":2,"reactions":[{"userId":"Me000001","emoji":"🔥","updatedAt":"2026-10-09T14:06:00.000Z"}]}"#
        )

        #expect(try await repo.react(friendId: kael.id, seq: 2, emoji: "🔥") == .saved)

        let sent = routes.sent("PUT", "/profile/chats/Fr000001/messages/2/reaction")
        #expect(sent.count == 1)
        #expect(sent.first?.json as? [String: String] == ["emoji": "🔥"])
        #expect(thread(repo).messages[1].reactions == [ChatReaction(emoji: "🔥", fromMe: true)])
    }

    @Test func aFailedReactionGoesBack() async throws {
        let repo = try await opened()
        routes["DELETE /profile/chats/Fr000001/messages/1/reaction"] = route(#"{"message":"chat/rate-limited"}"#, code: 429)
        routes["PUT /profile/chats/Fr000001/messages/1/reaction"] = route(#"{"message":"chat/rate-limited"}"#, code: 429)

        #expect(try await repo.react(friendId: kael.id, seq: 1, emoji: "❤️") == .rateLimited)

        #expect(thread(repo).messages[0].reactions == [ChatReaction(emoji: "👍", fromMe: false)])
    }

    @Test func socketEventsUpdateTheConversation() async throws {
        let repo = try await opened()

        try await repo.handle(envelope("chatTyping", #"{"senderId":"Fr000001"}"#))
        #expect(repo.currentTyping == [kael.id])

        try await repo.handle(envelope("chatMessage", #"""
            {"senderId":"Fr000001","recipientId":"Me000001","seq":3,"body":"you there?",
             "clientNonce":"00000000-0000-4000-8000-000000000003","createdAt":"2026-10-09T14:03:00.000Z"}
            """#))
        try await repo.handle(envelope(
            "chatReaction",
            #"{"senderId":"Fr000001","recipientId":"Me000001","seq":1,"emoji":null,"updatedAt":"2026-10-09T14:04:00.000Z"}"#
        ))

        let thread = thread(repo)
        #expect(thread.messages.last?.text == "you there?")
        #expect(thread.messages[0].reactions.isEmpty)
        #expect(repo.currentTyping.isEmpty)
        #expect(repo.currentTotalUnread == 2)

        let rows = try await conversations(repo)
        #expect(rows.count == 1)
        #expect(rows.first?.lastMessage?.text == "you there?")
        #expect(rows.first?.unreadCount == 2)
    }

    @Test func aChangedFriendRequestRefreshesTheUnreadNotifications() async throws {
        routes["GET /profile/notifications/count"] = route(#"{"count":1}"#)
        let repo = repository()
        let notifications = NetworkNotificationsRepository(
            api: routes.server.api, session: session, notificationSignals: { repo.notificationSignals }
        )
        try await waitUntil { notifications.currentUnreadCount == 1 }

        routes["GET /profile/notifications/count"] = route(#"{"count":0}"#)
        try await repo.handle(envelope("friendRequest", #"{"invalidate":"friendRequests"}"#))

        try await waitUntil { notifications.currentUnreadCount == 0 }
    }

    @Test func aMessageForTheConversationOnScreenIsMarkedRead() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/read"] = route(#"{"unreadCount":0}"#)
        network.online.send(false) // keeps the socket closed
        repo.setForeground(foreground: true)
        repo.setVisibleConversation(friendId: kael.id)

        repo.markRead(friendId: kael.id)
        try await waitUntil { !routes.sent("POST", "/profile/chats/Fr000001/read").isEmpty }

        let reads = routes.sent("POST", "/profile/chats/Fr000001/read")
        #expect(reads.count == 1)
        #expect(reads.first?.json as? [String: Int] == ["seq": 2])
        try await waitUntil { repo.currentTotalUnread == 0 }
        #expect(try await conversations(repo).first { $0.unreadCount > 0 } == nil)
        #expect(transport.sockets.isEmpty)
    }

    @Test func aConversationThatWasNeverOpenedIsMarkedReadUpToTheGivenMessage() async throws {
        routes["POST /profile/chats/Fr000001/read"] = route(#"{"unreadCount":0}"#)
        let repo = repository()

        #expect(try await repo.markRead(friendId: kael.id, seq: 7))

        let reads = routes.sent("POST", "/profile/chats/Fr000001/read")
        #expect(reads.count == 1)
        #expect(reads.first?.json as? [String: Int] == ["seq": 7])
    }

    @Test func aReadThatAnswersAfterSignOutLeavesTheCountsAlone() async throws {
        let server = StubServer()
        let repo = repository(on: server)
        server.on("/profile/chats/Fr000001/read", method: "POST") { _ in
            repo.reset()
            return .json(#"{"unreadCount":3}"#)
        }

        #expect((try? await repo.markRead(friendId: kael.id, seq: 7)) != true)
        try await Task.sleep(for: .milliseconds(100))

        #expect(repo.currentTotalUnread == 0)
    }

    private func attachment(_ id: String, url: String? = nil, defaultURL: Bool = true, spoiler: Bool = false) -> String {
        let link = url ?? (defaultURL ? "https://cdn.test/\(id).jpg" : nil)
        let value = link.map { "\"\($0)\"" } ?? "null"
        return #"{"id":"\#(id)","contentType":"image/jpeg","width":800,"height":600,"spoiler":\#(spoiler),"url":\#(value)}"#
    }

    @Test func openingShowsImagesRemovedMessagesAndHeldOnes() async throws {
        routes["GET /profile/chats/Fr000001/messages"] = route(#"""
            {"messages":[
            \#(message(1, "Fr000001", "", #","attachments":[\#(attachment("a1", spoiler: true)),\#(attachment("a2"))]"#)),
            \#(message(2, "Fr000001", "", #","hidden":true"#)),
            \#(message(3, "Me000001", "what was that?", #","replyToSeq":2,"replyTo":{"senderId":"Fr000001","body":"","hidden":true,"attachmentCount":0}"#))
            ],"hasMore":false,"canSend":true,"lastReadSeq":3,"unreadCount":0,
            "pendingMessages":[{"clientNonce":"00000000-0000-4000-8000-0000000000aa","status":"blocked","body":"",
                "createdAt":"2026-10-09T14:04:00.000Z","attachments":[\#(attachment("a3"))]}]}
            """#)
        let repo = repository()
        try await repo.open(friend: kael)

        #expect(thread(repo).load == .loaded)
        let messages = thread(repo).messages
        try #require(messages.count == 4)
        #expect(messages[0].images.map(\.id) == ["a1", "a2"])
        #expect(messages[0].images[0].spoiler)
        #expect(messages[1].hidden)
        #expect(messages[2].reply == ChatReply(fromMe: false, text: "", hidden: true))
        #expect(messages[3].status == .blocked)
        #expect(messages[3].seq == nil)
    }

    @Test func imagesGoUpThenTheMessageIsHeldUntilTheSocketDeliversIt() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/attachments"] = route(#"{"id":"a1","uploadUrl":"https://uploads.test/upload/a1","expiresAt":""}"#, code: 201)
        routes["POST /profile/chats/Fr000001/messages"] = route(
            #"{"clientNonce":"NONCE","status":"checking","body":"look","createdAt":"2026-10-09T14:05:00.000Z","attachments":[\#(attachment("a1", defaultURL: false, spoiler: true))]}"#,
            code: 202
        )
        var picked = try await images.prepare(uri: "shot")
        picked.spoiler = true

        let result = try await repo.send(friend: kael, text: "look", replyToSeq: nil, images: [picked])

        #expect(result == .sent)
        let reservations = routes.sent("POST", "/profile/chats/Fr000001/attachments")
        #expect(reservations.count == 1)
        #expect(reservations.first?.json["contentType"] as? String == "image/jpeg")
        #expect((reservations.first?.json["size"] as? NSNumber)?.int64Value == picked.bytes)
        let put = try #require(uploads.requests.first)
        #expect(uploads.requests.count == 1)
        #expect(put.method == "PUT")
        #expect(put.path == "/upload/a1")
        #expect(Int64(put.body?.count ?? 0) == picked.bytes)
        #expect(put.authorization == nil)
        let post = try #require(routes.sent("POST", "/profile/chats/Fr000001/messages").first).json
        let sentAttachments = post["attachments"] as? [[String: Any]]
        #expect(sentAttachments?.count == 1)
        #expect(sentAttachments?.first?["id"] as? String == "a1")
        #expect(sentAttachments?.first?["spoiler"] as? Bool == true)
        let held = try #require(thread(repo).messages.last)
        #expect(held.status == .checking)
        // The API's copy has no URL yet; the one on the device still shows.
        #expect(held.images.first?.url?.hasPrefix("file:") == true)

        try await repo.handle(envelope("chatMessage", #"""
            {"senderId":"Me000001","recipientId":"Fr000001","seq":3,"body":"look","clientNonce":"\#(held.id)",
             "createdAt":"2026-10-09T14:05:00.000Z","attachments":[\#(attachment("a1", spoiler: true))]}
            """#))

        let delivered = try #require(thread(repo).messages.last)
        #expect(delivered.seq == 3)
        #expect(delivered.status == .sent)
        #expect(delivered.images.first?.url == "https://cdn.test/a1.jpg")
        #expect(images.discarded == [picked.id])
    }

    @Test func aRejectedMessageCanBeRemoved() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/attachments"] = route(#"{"id":"a1","uploadUrl":"https://uploads.test/upload/a1","expiresAt":""}"#, code: 201)
        routes["POST /profile/chats/Fr000001/messages"] = route(
            #"{"clientNonce":"NONCE","status":"checking","body":"","createdAt":"2026-10-09T14:05:00.000Z","attachments":[\#(attachment("a1", defaultURL: false))]}"#,
            code: 202
        )
        _ = try await repo.send(friend: kael, text: "", replyToSeq: nil, images: [try await images.prepare(uri: "shot")])
        let held = try #require(thread(repo).messages.last)

        try await repo.handle(envelope(
            "chatMessageRejected",
            #"{"senderId":"Me000001","recipientId":"Fr000001","clientNonce":"\#(held.id)","reason":"blocked"}"#
        ))
        #expect(thread(repo).messages.last?.status == .blocked)

        routes["DELETE /profile/chats/Fr000001/pending/\(held.id)"] = route("", code: 204)
        #expect(try await repo.dismiss(friendId: kael.id, messageId: held.id))

        #expect(thread(repo).messages.map(\.seq) == [1, 2])
    }

    @Test func theDailyImageLimitKeepsTheMessageToRetry() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/attachments"] = route(#"{"message":"chat/attachments-daily-limit"}"#, code: 429)

        // A 429 with the daily limit's code isn't the send cooldown.
        #expect(try await repo.send(friend: kael, text: "", replyToSeq: nil, images: [try await images.prepare(uri: "shot")]) == .failed)

        let failed = try #require(thread(repo).messages.last)
        #expect(failed.status == .failed)
        #expect(failed.failure == .dailyImageLimit)
        #expect(routes.sent("POST", "/profile/chats/Fr000001/messages").isEmpty)
    }

    @Test func moderationHidesAndRestoresAMessage() async throws {
        let repo = try await opened()

        try await repo.handle(envelope("chatMessageHidden", #"{"senderId":"Me000001","recipientId":"Fr000001","seq":1}"#))

        var messages = thread(repo).messages
        #expect(messages[0].hidden)
        #expect(messages[0].text == "")
        #expect(messages[1].reply?.hidden == true)

        routes["GET /profile/chats/Fr000001/messages"] = route(
            #"{"messages":[\#(message(1, "Me000001", "send me your build?"))],"hasMore":true,"canSend":true,"lastReadSeq":1,"unreadCount":0}"#
        )
        try await repo.handle(envelope("chatMessageRestored", #"{"senderId":"Me000001","recipientId":"Fr000001","seq":1}"#))
        try await waitUntil { !thread(repo).messages[0].hidden }

        messages = thread(repo).messages
        #expect(messages[0].text == "send me your build?")
        #expect(messages[1].reply == ChatReply(fromMe: true, text: "send me your build?"))
        #expect(routes.sent("GET", "/profile/chats/Fr000001/messages").last?.query("after") == "0")
    }

    @Test func reportingSendsTheReasonAndOnlyNonBlankDetails() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/messages/2/report"] = route("", code: 204)

        #expect(try await repo.report(friendId: kael.id, seq: 2, reason: .scam, details: "   ") == .sent)
        #expect(try await repo.report(friendId: kael.id, seq: 2, reason: .other, details: " fake giveaway link ") == .sent)

        let bodies = routes.sent("POST", "/profile/chats/Fr000001/messages/2/report").map { $0.json as? [String: String] }
        #expect(bodies == [["reason": "scam"], ["reason": "other", "description": "fake giveaway link"]])

        routes["POST /profile/chats/Fr000001/messages/2/report"] = route(#"{"message":"chat/rate-limited"}"#, code: 429)
        #expect(try await repo.report(friendId: kael.id, seq: 2, reason: .hate, details: "") == .rateLimited)
    }

    @Test func reportDetailsStopAtFiveHundredUTF16Units() async throws {
        let repo = try await opened()
        routes["POST /profile/chats/Fr000001/messages/2/report"] = route("", code: 204)

        // 600 emoji are 1,200 UTF-16 units: Kotlin's `take(500)` keeps 250 of them.
        #expect(try await repo.report(friendId: kael.id, seq: 2, reason: .other, details: String(repeating: "😀", count: 600)) == .sent)

        let description = try #require(routes.sent("POST", "/profile/chats/Fr000001/messages/2/report").first?.json["description"] as? String)
        #expect(description.utf16.count == 500)
        #expect(description == String(repeating: "😀", count: 250))
    }

    @Test func olderMessagesLoadOnceWhenAskedForTwiceAtOnce() async throws {
        // The account comes in slowly, so both calls are past their first wait at the same time.
        let slowAccount = StubServer()
        slowAccount.on("/profile/me") { _ in
            Thread.sleep(forTimeInterval: 0.2)
            return .json(#"{"id":"Me000001","displayName":"Night Owl"}"#)
        }
        let repo = NetworkChatRepository(
            api: routes.server.api,
            session: session,
            account: AccountRepository(api: slowAccount.api, session: session, offline: offline.store, network: network),
            friends: friends,
            offline: offline.store,
            network: network,
            client: uploads.session,
            transport: transport,
            imagePreparer: images
        )
        repo.holder(kael.id).send(ChatThread(
            friendId: kael.id,
            messages: [ChatMessage(id: "m3", seq: 3, fromMe: false, text: "gg", createdAt: 0)],
            load: .loaded,
            hasMoreBefore: true
        ))
        routes["GET /profile/chats/Fr000001/messages"] = route(
            #"{"messages":[\#(message(1, "Me000001", "one")),\#(message(2, "Fr000001", "two"))],"hasMore":false,"canSend":true,"lastReadSeq":3,"unreadCount":0}"#
        )

        async let first: Void = repo.loadOlder(friendId: kael.id)
        async let second: Void = repo.loadOlder(friendId: kael.id)
        _ = try await (first, second)

        let pages = routes.sent("GET", "/profile/chats/Fr000001/messages")
        #expect(pages.count == 1)
        #expect(pages.first?.query("before") == "3")
        #expect(thread(repo).messages.compactMap(\.seq) == [1, 2, 3])
        #expect(!thread(repo).hasMoreBefore)
        #expect(!thread(repo).loadingOlder)
    }

    @Test func theMessagesListComesFromTheApi() async throws {
        routes["GET /profile/chats"] = route(#"""
            {"conversations":[
            {"friendId":"Fr000002","friend":{"id":"Fr000002","displayName":"Mira","profileImageUrl":null},
             "lastMessage":{"seq":9,"senderId":"Fr000002","body":"","hidden":false,"attachmentCount":2,"createdAt":"2026-10-09T15:00:00.000Z"},
             "lastMessageAt":"2026-10-09T15:00:00.000Z","lastReadSeq":9,"unreadCount":0,"canSend":false},
            {"friendId":"Fr000001","friend":{"id":"Fr000001","displayName":"Kael","profileImageUrl":null},
             "lastMessage":{"seq":2,"senderId":"Me000001","body":"gg","hidden":false,"attachmentCount":0,"createdAt":"2026-10-09T14:00:00.000Z"},
             "lastMessageAt":"2026-10-09T14:00:00.000Z","lastReadSeq":2,"unreadCount":0,"canSend":true}
            ],"nextCursor":"next"}
            """#)
        let repo = repository()
        try await waitUntil { repo.currentConversationPaging.firstPageLoaded }

        let rows = try await conversations(repo)
        #expect(rows.map(\.friend.displayName) == ["Mira", "Kael"])
        #expect(rows.first?.lastMessage?.imageCount == 2)
        #expect(rows.last?.lastMessage?.fromMe == true)

        routes["GET /profile/chats"] = route(#"{"conversations":[],"nextCursor":null}"#)
        repo.loadMoreConversations()
        try await waitUntil { routes.sent("GET", "/profile/chats").count >= 2 }
        #expect(routes.sent("GET", "/profile/chats").map { $0.query("cursor") } == [nil, "next"])
    }

    @Test func theMessagesListReportsHowItsPagesLoad() async throws {
        let repo = repository()
        // No route for the list yet, so the first page fails.
        try await waitUntil { repo.currentConversationPaging.firstPageFailed }

        routes["GET /profile/chats"] = route(#"""
            {"conversations":[
            {"friendId":"Fr000001","friend":{"id":"Fr000001","displayName":"Kael","profileImageUrl":null},
             "lastMessage":{"seq":2,"senderId":"Me000001","body":"gg","hidden":false,"attachmentCount":0,"createdAt":"2026-10-09T14:00:00.000Z"},
             "lastMessageAt":"2026-10-09T14:00:00.000Z","lastReadSeq":2,"unreadCount":0,"canSend":true}
            ],"nextCursor":"next"}
            """#)
        repo.loadMoreConversations()
        try await waitUntil { repo.currentConversationPaging.firstPageLoaded }
        #expect(!repo.currentConversationPaging.firstPageFailed)

        routes["GET /profile/chats"] = route(#"{"message":"boom"}"#, code: 500)
        repo.loadMoreConversations()
        try await waitUntil { repo.currentConversationPaging.olderFailed }
        #expect(!repo.currentConversationPaging.loadingOlder)

        routes["GET /profile/chats"] = route(#"{"conversations":[],"nextCursor":null}"#)
        repo.loadMoreConversations()
        try await waitUntil { !repo.currentConversationPaging.olderFailed && !repo.currentConversationPaging.loadingOlder }
        #expect(routes.sent("GET", "/profile/chats").last?.query("cursor") == "next")
        #expect(routes.sent("GET", "/profile/chats").last?.query("take") == "50")
        #expect(try await conversations(repo).count == 1)
    }

    @Test func picksStopAtFourImagesAndSixteenMegabytes() async throws {
        let held = [try await images.prepare(uri: "a"), try await images.prepare(uri: "b")]

        let tooMany = try await images.pick(uris: ["c", "d", "e"], held: held)
        #expect(tooMany.images.count == 2)
        #expect(tooMany.error == .tooMany)

        let tooLarge = try await images.pick(uris: ["big", "c"], held: held)
        #expect(tooLarge.images.map { URL(fileURLWithPath: $0.path).lastPathComponent } == ["c"])
        #expect(tooLarge.error == .tooLarge)
        #expect(images.discarded.contains { $0.hasPrefix("big") })
    }
}
