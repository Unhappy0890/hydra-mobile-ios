import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

/// The read-only Hydra conversation against a fake API. Android has no test for it.
@Suite struct NetworkOfficialChatRepositoryTests {
    private let routes = ChatRoutes()
    private let network = TestNetwork()
    private let session = TestSession(signedIn: true)

    private func message(_ seq: Int, unread: Bool = false) -> String {
        #"{"id":"o\#(seq)","seq":\#(seq),"body":"news \#(seq)","createdAt":"2026-10-09T14:0\#(seq):00.000Z","isUnread":\#(unread)}"#
    }

    private func page(_ seqs: [Int], unread: Set<Int> = [], hasMoreBefore: Bool = false, poll: Int? = nil) -> (status: Int, body: String) {
        let messages = seqs.map { message($0, unread: unread.contains($0)) }.joined(separator: ",")
        let pollField = poll.map { #","nextPollSeconds":\#($0)"# } ?? ""
        return route(#"{"messages":[\#(messages)],"unreadCount":\#(unread.count),"hasMoreBefore":\#(hasMoreBefore)\#(pollField)}"#)
    }

    /// Waits recorded on `clock`, which also tells the time.
    private func repository(clock: FakeClock = FakeClock()) -> NetworkOfficialChatRepository {
        NetworkOfficialChatRepository(
            api: routes.server.api,
            session: session,
            network: network,
            language: "pt-BR",
            now: { clock.now },
            sleep: { try await clock.sleep($0) }
        )
    }

    private var pages: [StubRequest] { routes.sent("GET", "/profile/official-messages") }

    @Test func openingLoadsTheLatestPageAndWhatsUnread() async throws {
        routes["GET /profile/official-messages"] = page([1, 2, 3], unread: [3], hasMoreBefore: true)
        let repo = repository()

        try await repo.open()

        let thread = repo.currentThread
        #expect(thread.friendId == OfficialChatRepositoryConstants.senderId)
        #expect(!thread.canSend)
        #expect(thread.load == .loaded)
        #expect(thread.hasMoreBefore)
        #expect(thread.messages.map(\.id) == ["o1", "o2", "o3"])
        #expect(thread.messages.allSatisfy { !$0.fromMe })
        #expect(thread.lastReadSeq == 2)
        #expect(repo.currentUnreadCount == 1)
        #expect(pages.first?.query("language") == "pt-BR")
        #expect(pages.first?.query("limit") == "30")
        #expect(pages.first?.query("beforeSeq") == nil)
    }

    @Test func aFailedFirstLoadShowsTheError() async throws {
        let repo = repository()

        try await repo.open()

        #expect(repo.currentThread.load == .error)
    }

    @Test func olderPagesGoInFront() async throws {
        routes["GET /profile/official-messages"] = page([3, 4], hasMoreBefore: true)
        let repo = repository()
        try await repo.open()

        routes["GET /profile/official-messages"] = page([1, 2])
        try await repo.loadOlder()

        #expect(repo.currentThread.messages.compactMap(\.seq) == [1, 2, 3, 4])
        #expect(!repo.currentThread.hasMoreBefore)
        #expect(!repo.currentThread.loadingOlder)
        #expect(pages.last?.query("beforeSeq") == "3")

        // Nothing more to load: no request.
        try await repo.loadOlder()
        #expect(pages.count == 2)
    }

    @Test func olderPagesLoadOnceWhenAskedForManyTimesAtOnce() async throws {
        routes["GET /profile/official-messages"] = page([3, 4], hasMoreBefore: true)
        let repo = repository()
        try await repo.open()
        routes["GET /profile/official-messages"] = page([1, 2])

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<32 { group.addTask { try await repo.loadOlder() } }
            try await group.waitForAll()
        }

        #expect(pages.filter { $0.query("beforeSeq") != nil }.count == 1)
        #expect(repo.currentThread.messages.compactMap(\.seq) == [1, 2, 3, 4])
        #expect(!repo.currentThread.loadingOlder)
    }

    @Test func aRefreshKeepsTheOlderPagesAndAddsTheNewest() async throws {
        routes["GET /profile/official-messages"] = page([3, 4], hasMoreBefore: true)
        let repo = repository()
        try await repo.open()
        routes["GET /profile/official-messages"] = page([1, 2])
        try await repo.loadOlder()

        routes["GET /profile/official-messages"] = page([4, 5], unread: [5], hasMoreBefore: true)
        try await repo.open()

        #expect(repo.currentThread.messages.compactMap(\.seq) == [1, 2, 3, 4, 5])
        #expect(repo.currentThread.lastReadSeq == 4)
        #expect(repo.currentUnreadCount == 1)
    }

    @Test func markingReadWaitsThenSendsTheNewestSeqOnce() async throws {
        routes["GET /profile/official-messages"] = page([1, 2, 3], unread: [2, 3])
        routes["POST /profile/official-messages/read"] = route("", code: 204)
        let clock = FakeClock()
        let repo = repository(clock: clock)
        try await repo.open()

        repo.markRead()
        try await waitUntil { repo.currentUnreadCount == 0 }

        #expect(clock.waits == [NetworkOfficialChatRepository.markReadDelayMillis])
        let reads = routes.sent("POST", "/profile/official-messages/read")
        #expect(reads.count == 1)
        #expect(reads.first?.json as? [String: Int] == ["upToSeq": 3])
        #expect(repo.currentThread.lastReadSeq == 3)

        // Nothing new since: nothing to send.
        repo.markRead()
        try await waitUntil { clock.waits.count == 2 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(routes.sent("POST", "/profile/official-messages/read").count == 1)

        // A refresh that still counts the read ones as unread doesn't bring the badge back.
        try await repo.open()
        #expect(repo.currentUnreadCount == 0)
    }

    @Test func inTheForegroundAndOnlineItPollsAsOftenAsTheAPIAllows() async throws {
        routes["GET /profile/official-messages"] = page([1], poll: 10)
        let clock = FakeClock(limit: 3)
        let repo = repository(clock: clock)
        try await waitUntil { session.currentSignedIn }
        try await Task.sleep(for: .milliseconds(50))
        #expect(pages.isEmpty)

        repo.setForeground(foreground: true)
        try await waitUntil { clock.waits.count == 3 }

        // Ten seconds asked for, a minute at least.
        #expect(clock.waits == [60_000, 60_000, 60_000])
        #expect(pages.count == 3)
        #expect(repo.currentThread.load == .loaded)

        session.state.send(false)
    }

    @Test func offlineOrInTheBackgroundItDoesNotPoll() async throws {
        routes["GET /profile/official-messages"] = page([1])
        let repo = repository(clock: FakeClock(limit: 1))
        network.online.send(false)
        repo.setForeground(foreground: true)
        try await Task.sleep(for: .milliseconds(100))
        #expect(pages.isEmpty)

        network.online.send(true)
        try await waitUntil { pages.count == 1 }
        session.state.send(false)
    }

    @Test func signedOutThereIsNothingAndSigningOutForgetsIt() async throws {
        routes["GET /profile/official-messages"] = page([1, 2], unread: [2])
        let repo = repository()
        try await repo.open()
        #expect(repo.currentUnreadCount == 1)

        session.state.send(false)
        try await waitUntil { repo.currentThread.messages.isEmpty }

        #expect(repo.currentUnreadCount == 0)
        #expect(repo.currentThread.load == .idle)
        try await repo.open()
        #expect(pages.count == 1)
    }
}
