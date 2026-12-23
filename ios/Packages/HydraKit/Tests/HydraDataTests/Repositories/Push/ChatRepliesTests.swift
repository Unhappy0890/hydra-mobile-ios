import Foundation
import HydraModel
import HydraNetwork
import HydraShared
import Synchronization
import Testing
@testable import HydraData

@Suite struct ChatRepliesTests {
    private static let me = "Me000001"
    private static let messages = "/profile/chats/Fr000001/messages"
    private static let read = "/profile/chats/Fr000001/read"

    private final class Notifications: ChatReplyNotifications {
        private struct State {
            var delivered: [ShownPush] = []
            var failed: [(id: String, text: String)] = []
            var failures = 0
        }

        private let state: Mutex<State>

        init(_ delivered: [ShownPush]) {
            state = Mutex(State(delivered: delivered))
        }

        var left: [String] { state.withLock { $0.delivered.map(\.id) } }
        var failed: [String] { state.withLock { $0.failed.map(\.text) } }
        var failures: Int { state.withLock { $0.failures } }

        func deliver(_ push: ShownPush) { state.withLock { $0.delivered.append(push) } }
        func shown() async -> [ShownPush] { state.withLock { $0.delivered } }
        func remove(ids: [String]) async {
            state.withLock { state in
                state.delivered.removeAll { ids.contains($0.id) }
                state.failed.removeAll { ids.contains($0.id) }
            }
        }
        func showReplyFailed(_ text: String, to chat: ChatPush, id: String) async {
            state.withLock { state in
                state.failed.append((id, "\(chat.sender.id): \(text)"))
                state.failures += 1
            }
        }
    }

    private struct Rig {
        let replies: ChatReplies
        let notifications: Notifications
    }

    private let server = StubServer()
    private let offline = testOfflineStore()

    private func rig(
        _ delivered: [ShownPush],
        session: any SessionRepository = TestSession(signedIn: true),
        hanging: Bool = false,
        limits: ChatReplies.Limits = .init(friend: .milliseconds(100))
    ) -> Rig {
        server.on("/profile/me", json: #"{"id":"\#(Self.me)","displayName":"Night Owl"}"#)
        server.on("/profile/chats/unread", json: #"{"totalUnread":0,"conversations":[]}"#)
        let network = TestNetwork()
        let api = server.api
        let account = AccountRepository(api: api, session: session, offline: offline.store, network: network)
        let store = InMemoryKeyValueStore()
        let push = NetworkPushRepository(
            api: api,
            session: session,
            account: account,
            featureFlags: FeatureFlags(api: api, session: session, network: network, store: store),
            store: store,
            environment: .development
        )
        let friends = NetworkFriendsRepository(api: api, session: session, offline: offline.store, network: network)
        let chats = NetworkChatRepository(
            api: api,
            session: session,
            account: account,
            friends: friends,
            offline: offline.store,
            network: network,
            client: UploadServer().session,
            transport: FakeTransport(),
            imagePreparer: FakeImages()
        )
        let notifications = Notifications(delivered)
        let replies = ChatReplies(
            push: push,
            chats: hanging ? FakeChatRepository(faults: FakeFaults(hanging: [.chat])) : chats,
            friends: friends,
            notifications: notifications,
            limits: limits
        )
        return Rig(replies: replies, notifications: notifications)
    }

    private func chat(_ seq: Int?, from senderId: String = "Fr000001", to recipientId: String = me) -> ShownPush {
        var data = ["kind": "chat_message", "recipientId": recipientId, "senderId": senderId, "senderDisplayName": "Kael"]
        data["seq"] = seq.map(String.init)
        return ShownPush(id: "chat:\(senderId):\(recipientId):\(seq ?? 0)", data: data)
    }

    private func answerSends(status: Int = 200, during: @escaping @Sendable () -> Void = {}) {
        server.on(Self.messages, method: "POST") { request in
            during()
            let nonce = request.json["clientNonce"] as? String ?? ""
            return .json(
                #"{"seq":9,"senderId":"\#(Self.me)","body":"hi","clientNonce":"\#(nonce)","createdAt":"2026-10-09T14:00:00.000Z"}"#,
                status: status
            )
        }
    }

    private func answerReads() {
        server.on(Self.read, method: "POST", json: #"{"unreadCount":0}"#)
    }

    private var sent: [String?] { server.requests(method: "POST", path: Self.messages).map { $0.json["body"] as? String } }
    private var marked: [Int?] { server.requests(method: "POST", path: Self.read).map { $0.json["seq"] as? Int } }

    @Test func withAnotherAccountSignedInAReplyOnlyRemoves() async {
        let mine = chat(8)
        let rig = rig([chat(5, to: "Me000002"), mine])

        await rig.replies.send("hi", to: chat(5, to: "Me000002"))

        #expect(sent.isEmpty && marked.isEmpty)
        #expect(rig.notifications.left == [mine.id])
        #expect(rig.notifications.failed.isEmpty)
    }

    @Test func withNobodySignedInAReplyShowsItFailed() async {
        let rig = rig([chat(4)], session: TestSession(signedIn: false))

        await rig.replies.send("hi", to: chat(5))

        #expect(sent.isEmpty && marked.isEmpty)
        #expect(rig.notifications.left == [chat(4).id])
        #expect(rig.notifications.failed == ["Fr000001: hi"])
    }

    @Test func aReplyIsTrimmedSentAndMarksTheChatRead() async {
        answerSends()
        answerReads()
        let other = chat(50, from: "Fr000002")
        let rig = rig([chat(5), chat(7), other])

        await rig.replies.send("  hi \n", to: chat(5))

        #expect(sent == ["hi"])
        #expect(marked == [7])
        #expect(rig.notifications.left == [other.id])
        #expect(rig.notifications.failed.isEmpty)
    }

    @Test func aReplyMarksTheChatReadUpToTheMessageActedOnWhenItIsTheNewest() async {
        answerSends()
        answerReads()
        let stale = chat(500, to: "Me000002")
        let rig = rig([chat(3), stale])

        await rig.replies.send("hi", to: chat(5))

        #expect(marked == [5])
        #expect(rig.notifications.left == [stale.id])
    }

    @Test func aReplyToAMessageWithoutASeqMarksNothing() async {
        answerSends()
        let rig = rig([chat(nil)])

        await rig.replies.send("hi", to: chat(nil))

        #expect(sent == ["hi"])
        #expect(marked.isEmpty)
        #expect(rig.notifications.left.isEmpty)
    }

    @Test func aMessageThatArrivesDuringAReplyStaysUnread() async {
        answerReads()
        let rig = rig([chat(5)])
        answerSends { [notifications = rig.notifications, arriving = chat(6)] in notifications.deliver(arriving) }

        await rig.replies.send("hi", to: chat(5))

        #expect(marked == [5])
        #expect(rig.notifications.left == [chat(6).id])
    }

    @Test(arguments: ["", "  \n "])
    func anEmptyReplyIsIgnored(text: String) async {
        let rig = rig([chat(4)])

        await rig.replies.send(text, to: chat(5))

        #expect(sent.isEmpty && marked.isEmpty)
        #expect(rig.notifications.left == [chat(4).id])
        #expect(rig.notifications.failed.isEmpty)
    }

    @Test func aFailedReplyShowsItsTextAndLeavesTheChatUnread() async {
        answerSends(status: 500)
        let rig = rig([chat(4)])

        await rig.replies.send(" hi ", to: chat(5))

        #expect(sent == ["hi"])
        #expect(marked.isEmpty)
        #expect(rig.notifications.left == [chat(4).id])
        #expect(rig.notifications.failed == ["Fr000001: hi"])
    }

    @Test func aReplyThatNeverAnswersShowsItFailed() async {
        let rig = rig([], hanging: true, limits: .init(friend: .milliseconds(50), reply: .milliseconds(300), late: .milliseconds(50)))

        await rig.replies.send("hi", to: chat(5))

        #expect(rig.notifications.failed == ["Fr000001: hi"])
        #expect(marked.isEmpty)
    }

    @Test(arguments: [Duration.zero, .seconds(4)])
    func aReplyThatArrivesLateTakesItsFailureBack(late: Duration) async throws {
        answerSends()
        answerReads()
        let rig = rig([chat(5)], limits: .init(friend: .milliseconds(100), reply: .zero, late: late))

        await rig.replies.send("hi", to: chat(5))

        try await waitUntil { !marked.isEmpty }
        #expect(sent == ["hi"])
        #expect(rig.notifications.failures == 1)
        #expect(rig.notifications.failed.isEmpty)
        #expect(marked == [5])
        #expect(rig.notifications.left.isEmpty)
    }

    @Test func aColdLaunchWaitsForTheStoredSession() async {
        answerSends()
        answerReads()
        let manager = SessionManager(
            environment: .staging,
            store: SlowSessionStore(),
            authAPI: HydraAuthAPI(client: server.client),
            onboarding: FakeOnboarding(),
            offline: offline.store
        )
        let rig = rig([chat(5)], session: manager)
        #expect(!manager.currentSignedIn)

        await rig.replies.send("hi", to: chat(5))

        #expect(sent == ["hi"])
        #expect(marked == [5])
        #expect(rig.notifications.failed.isEmpty)
    }

    private struct SlowSessionStore: SessionStore {
        func read() -> AuthSession? {
            Thread.sleep(forTimeInterval: 0.1)
            return AuthSession(accessToken: "a1", refreshToken: "r1", expiresAtMillis: .max)
        }

        func write(_ session: AuthSession) throws {}
        func clear() throws {}
    }
}
