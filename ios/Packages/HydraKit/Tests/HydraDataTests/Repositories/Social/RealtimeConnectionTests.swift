import Foundation
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

/// `RealtimeConnection` on a fake socket: no network, a fake clock and fixed jitter.
@Suite struct RealtimeConnectionTests {
    /// Counts tokens minted: `t1`, `t2`, …, valid for `expiresIn` seconds.
    private final class Tokens: Sendable {
        private let count = Mutex(0)
        private let expiresIn: Int?

        init(expiresIn: Int? = 300) {
            self.expiresIn = expiresIn
        }

        var minted: Int { count.withLock { $0 } }

        func mint() -> RealtimeTokenDTO {
            let number = count.withLock { count in
                count += 1
                return count
            }
            return RealtimeTokenDTO(token: "t\(number)", url: "wss://realtime.test/socket", expiresIn: expiresIn)
        }
    }

    private func connection(
        _ transport: FakeTransport,
        clock: FakeClock,
        tokens: Tokens = Tokens(),
        random: FixedRandom = FixedRandom()
    ) -> RealtimeConnection {
        RealtimeConnection(
            transport: transport,
            mintToken: { tokens.mint() },
            now: { clock.now },
            random: random,
            sleep: { try await clock.sleep($0) }
        )
    }

    private func envelope(_ id: String, _ event: String = "notification") -> String {
        #"{"v":1,"eventId":"\#(id)","event":"\#(event)","payload":{}}"#
    }

    @Test func failuresBackOffExponentiallyWithJitterUpToThirtySeconds() async throws {
        let clock = FakeClock(limit: 8)
        let transport = FakeTransport { _, socket in socket.fail() }
        let tokens = Tokens()
        let run = Task { await connection(transport, clock: clock, tokens: tokens).run() }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 8 }

        // 250 ms plus half (the fixed jitter) of 1 s, 2 s, 4 s, … capped at 30 s.
        #expect(clock.waits == [750, 1_250, 2_250, 4_250, 8_250, 15_250, 15_250, 15_250])
        // The token lasts 300 s less a 30 s margin, so one serves every attempt here.
        #expect(tokens.minted == 1)
        #expect(transport.sockets.allSatisfy { $0.authorization == "Bearer t1" })
        #expect(transport.sockets.first?.request.url?.absoluteString == "wss://realtime.test/socket")
    }

    @Test func aSocketThatOpenedReconnectsSoonAndResetsTheBackoff() async throws {
        let clock = FakeClock(limit: 4)
        let transport = FakeTransport { attempt, socket in
            switch attempt {
            case 1, 2: socket.fail()
            case 3:
                socket.open()
                socket.closeByServer(1001)
            default: socket.fail()
            }
        }
        let run = Task { await connection(transport, clock: clock).run() }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 4 }

        // One to six seconds after a socket that was open (1 s + the fixed 42 ms), then back to the first step.
        #expect(clock.waits == [750, 1_250, 1_042, 750])
    }

    @Test func retryAfterIsHonoured() async throws {
        let clock = FakeClock(limit: 1)
        let transport = FakeTransport { _, socket in socket.fail(status: 429, retryAfter: "7") }
        let run = Task { await connection(transport, clock: clock).run() }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 1 }

        // Retry-After plus 250 ms plus up to a second of jitter.
        #expect(clock.waits == [7_292])
    }

    @Test func aRefusedTokenIsMintedAgain() async throws {
        let clock = FakeClock(limit: 3)
        let tokens = Tokens()
        let transport = FakeTransport { attempt, socket in
            socket.fail(status: attempt == 1 ? 401 : 403)
        }
        let run = Task { await connection(transport, clock: clock, tokens: tokens).run() }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 3 }

        #expect(tokens.minted == 3)
        #expect(transport.sockets.map(\.authorization) == ["Bearer t1", "Bearer t2", "Bearer t3"])
        // An unauthorized answer is still a failure for the backoff.
        #expect(clock.waits == [750, 1_250, 2_250])
    }

    @Test func anExpiringTokenIsRefreshedBeforeConnecting() async throws {
        let clock = FakeClock(limit: 3)
        let tokens = Tokens(expiresIn: 60)
        let transport = FakeTransport { attempt, socket in
            // 60 s less the 30 s margin: past it after the first attempt.
            if attempt == 1 { clock.advance(31_000) }
            socket.fail()
        }
        let run = Task { await connection(transport, clock: clock, tokens: tokens).run() }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 3 }

        #expect(tokens.minted == 2)
        #expect(transport.sockets.map(\.authorization) == ["Bearer t1", "Bearer t2", "Bearer t2"])
    }

    @Test func aTokenWithoutExpiryLastsFiveMinutes() async throws {
        let clock = FakeClock(limit: 2)
        let tokens = Tokens(expiresIn: nil)
        let transport = FakeTransport { attempt, socket in
            if attempt == 1 { clock.advance(269_000) }
            socket.fail()
        }
        let run = Task { await connection(transport, clock: clock, tokens: tokens).run() }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 2 }

        // 269 s + 750 ms of waiting is still inside 300 s less the margin.
        #expect(tokens.minted == 1)
    }

    @Test func aFailedMintIsAFailedAttempt() async throws {
        let clock = FakeClock(limit: 2)
        let transport = FakeTransport()
        let run = Task {
            await RealtimeConnection(
                transport: transport,
                mintToken: { throw APIError.offline },
                now: { clock.now },
                random: FixedRandom(),
                sleep: { try await clock.sleep($0) }
            ).run()
        }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 2 }

        #expect(clock.waits == [750, 1_250])
        #expect(transport.sockets.isEmpty)
    }

    @Test func eventsArriveOnceAndPongsAndNoiseAreDropped() async throws {
        let clock = FakeClock()
        let transport = FakeTransport { _, socket in
            socket.open()
            socket.receive(#"{"v":1,"eventId":"e1","event":"notification","payload":{}}"#)
            socket.receive("pong")
            socket.receive("not json")
            socket.receive(#"{"v":1,"eventId":"e1","event":"notification","payload":{}}"#)
            socket.receive(#"{"v":1,"eventId":"e2","event":"chatTyping","payload":{"senderId":"Fr000001"}}"#)
        }
        let realtime = connection(transport, clock: clock)
        let events = realtime.events()
        let opens = realtime.opens()
        let run = Task { await realtime.run() }
        defer { run.cancel() }

        var received: [RealtimeEnvelopeDTO] = []
        for await event in events {
            received.append(event)
            if received.count == 2 { break }
        }
        var openCount = 0
        for await _ in opens {
            openCount += 1
            break
        }

        #expect(received.map(\.eventId) == ["e1", "e2"])
        #expect(received.last?.decode(ChatTypingEventDTO.self)?.senderId == "Fr000001")
        #expect(openCount == 1)
    }

    @Test func eventsSeenOnAnEarlierSocketStayDeduplicated() async throws {
        let clock = FakeClock()
        let transport = FakeTransport { attempt, socket in
            socket.open()
            socket.receive(#"{"v":1,"eventId":"e1","event":"notification","payload":{}}"#)
            if attempt == 2 { socket.receive(#"{"v":1,"eventId":"e2","event":"notification","payload":{}}"#) }
            socket.closeByServer()
        }
        let realtime = connection(transport, clock: clock)
        let events = realtime.events()
        let run = Task { await realtime.run() }
        defer { run.cancel() }

        var received: [String] = []
        for await event in events {
            received.append(event.eventId)
            if received.count == 2 { break }
        }

        #expect(received == ["e1", "e2"])
    }

    @Test func cancellingClosesTheSocketNormally() async throws {
        let clock = FakeClock()
        let transport = FakeTransport { _, socket in socket.open() }
        let realtime = connection(transport, clock: clock)
        let opens = realtime.opens()
        let run = Task { await realtime.run() }

        for await _ in opens { break }
        run.cancel()
        await run.value

        #expect(transport.sockets.count == 1)
        #expect(transport.sockets.first?.closedWith == [RealtimeConnection.normalClosure])
        #expect(clock.waits.isEmpty)
    }

    @Test func aBadURLIsAFailedAttempt() async throws {
        let clock = FakeClock(limit: 1)
        let transport = FakeTransport()
        let run = Task {
            await RealtimeConnection(
                transport: transport,
                mintToken: { RealtimeTokenDTO(token: "t", url: "not a url") },
                now: { clock.now },
                random: FixedRandom(),
                sleep: { try await clock.sleep($0) }
            ).run()
        }
        defer { run.cancel() }

        try await waitUntil { clock.waits.count == 1 }

        #expect(transport.sockets.isEmpty)
        #expect(clock.waits == [750])
    }
}
