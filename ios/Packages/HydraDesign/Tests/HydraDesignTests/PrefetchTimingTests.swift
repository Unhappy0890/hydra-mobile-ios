import Foundation
import Synchronization
import Testing
@testable import HydraDesign

// MARK: - Test doubles

/// A clock tests move by hand: a sleeper wakes once `advance(by:)` passes its deadline.
final class ManualClock: Clock {
    struct Instant: InstantProtocol {
        var offset: Swift.Duration

        func advanced(by duration: Swift.Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Swift.Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    private struct Sleeper {
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Instant(offset: .zero)
        var sleepers: [UInt64: Sleeper] = [:]
        var cancelled: Set<UInt64> = []
        var nextID: UInt64 = 0
    }

    private let state = Mutex(State())

    var now: Instant { state.withLock { $0.now } }
    var minimumResolution: Swift.Duration { .zero }

    /// Sleeps begun so far.
    var sleepsStarted: Int { state.withLock { Int($0.nextID) } }
    /// Sleepers waiting now.
    var sleeping: Int { state.withLock { $0.sleepers.count } }

    func sleep(until deadline: Instant, tolerance: Swift.Duration?) async throws {
        let id = state.withLock { state in
            state.nextID += 1
            return state.nextID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                enum Next { case wake, stop, wait }
                let next: Next = state.withLock { state in
                    if state.cancelled.contains(id) { return .stop }
                    if deadline <= state.now { return .wake }
                    state.sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return .wait
                }
                switch next {
                case .wake: continuation.resume()
                case .stop: continuation.resume(throwing: CancellationError())
                case .wait: break
                }
            }
        } onCancel: {
            let sleeper = state.withLock { state in
                state.cancelled.insert(id)
                return state.sleepers.removeValue(forKey: id)
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Swift.Duration) {
        let due = state.withLock { state in
            state.now = state.now.advanced(by: duration)
            let ids = state.sleepers.filter { $0.value.deadline <= state.now }.map(\.key)
            return ids.compactMap { state.sleepers.removeValue(forKey: $0)?.continuation }
        }
        for continuation in due { continuation.resume() }
    }
}

/// Holds every download until the test releases its URL, and notes how each one ended.
final class GatedFetcher: RemoteImageFetching {
    private struct State {
        var requested: [String] = []
        var finished: [String] = []
        var cancelled: [String] = []
        var released: Set<String> = []
        var waiting: [UInt64: (url: String, continuation: CheckedContinuation<Void, any Error>)] = [:]
        var cancelledCalls: Set<UInt64> = []
        var nextID: UInt64 = 0
    }

    private let state = Mutex(State())

    var requested: [String] { state.withLock { $0.requested } }
    var finished: [String] { state.withLock { $0.finished } }
    var cancelled: [String] { state.withLock { $0.cancelled } }

    /// Lets the download of `url` finish, now or whenever it starts.
    func release(_ url: String) {
        let continuations = state.withLock { state in
            state.released.insert(url)
            let ids = state.waiting.filter { $0.value.url == url }.map(\.key)
            return ids.compactMap { state.waiting.removeValue(forKey: $0)?.continuation }
        }
        for continuation in continuations { continuation.resume() }
    }

    func data(from url: URL) async throws -> (Data, URLResponse) {
        let key = url.absoluteString
        let id = state.withLock { state in
            state.requested.append(key)
            state.nextID += 1
            return state.nextID
        }
        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    enum Next { case go, stop, wait }
                    let next: Next = state.withLock { state in
                        if state.cancelledCalls.contains(id) { return .stop }
                        if state.released.contains(key) { return .go }
                        state.waiting[id] = (key, continuation)
                        return .wait
                    }
                    switch next {
                    case .go: continuation.resume()
                    case .stop: continuation.resume(throwing: CancellationError())
                    case .wait: break
                    }
                }
            } onCancel: {
                let continuation = state.withLock { state in
                    state.cancelledCalls.insert(id)
                    return state.waiting.removeValue(forKey: id)?.continuation
                }
                continuation?.resume(throwing: CancellationError())
            }
        } catch {
            state.withLock { $0.cancelled.append(key) }
            throw error
        }
        state.withLock { $0.finished.append(key) }
        return (pngData(), HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!)
    }
}

/// Polls `condition` in real time until it holds, for up to 5 s.
private func eventually(_ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(5)
    while !condition() {
        if ContinuousClock.now > deadline { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

// MARK: - Timing

/// `RemoteImagePrefetcher.run` against Kotlin's `debounce(3 s)` + `collectLatest`.
@Suite struct RemoteImagePrefetcherTimingTests {
    private func prefetcher(_ fetcher: any RemoteImageFetching, clock: ManualClock) -> RemoteImagePrefetcher {
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        return RemoteImagePrefetcher(loader: loader, settle: .seconds(3), clock: clock) { true }
    }

    @Test func aListArrivingMidDownloadDoesNotCancelIt() async {
        let fetcher = GatedFetcher()
        let clock = ManualClock()
        let (updates, continuation) = AsyncStream<[String]>.makeStream()
        let run = Task { [prefetcher = prefetcher(fetcher, clock: clock)] in await prefetcher.run(updates) }

        continuation.yield(["https://a/1.jpg", "https://a/2.jpg"])
        #expect(await eventually { clock.sleeping == 1 })
        clock.advance(by: .seconds(3))
        #expect(await eventually { fetcher.requested == ["https://a/1.jpg"] })

        // A new list arrives mid-download: it waits to settle, and the download carries on.
        continuation.yield(["https://a/new.jpg"])
        #expect(await eventually { clock.sleepsStarted == 2 && clock.sleeping == 1 })
        fetcher.release("https://a/1.jpg")
        #expect(await eventually { fetcher.requested == ["https://a/1.jpg", "https://a/2.jpg"] })
        #expect(fetcher.finished == ["https://a/1.jpg"])
        #expect(fetcher.cancelled.isEmpty)

        // Once it has settled, the new list replaces the old download.
        clock.advance(by: .seconds(3))
        #expect(await eventually { fetcher.requested.last == "https://a/new.jpg" })
        #expect(fetcher.cancelled == ["https://a/2.jpg"])
        fetcher.release("https://a/new.jpg")
        continuation.finish()
        await run.value
        #expect(fetcher.finished == ["https://a/1.jpg", "https://a/new.jpg"])
    }

    @Test func aNewListRestartsTheWait() async throws {
        let fetcher = FakeFetcher(delay: .milliseconds(1))
        let clock = ManualClock()
        let (updates, continuation) = AsyncStream<[String]>.makeStream()
        let run = Task { [prefetcher = prefetcher(fetcher, clock: clock)] in await prefetcher.run(updates) }

        continuation.yield(["https://a/old.jpg"])
        #expect(await eventually { clock.sleeping == 1 })
        clock.advance(by: .seconds(2))
        continuation.yield(["https://a/new.jpg"])
        #expect(await eventually { clock.sleepsStarted == 2 && clock.sleeping == 1 })

        // 4 s in: the old list would have settled at 3 s, the new one waits until 5 s.
        clock.advance(by: .seconds(2))
        try await Task.sleep(for: .milliseconds(50))
        #expect(fetcher.requested.isEmpty)

        clock.advance(by: .seconds(1))
        #expect(await eventually { fetcher.requested.count == 1 })
        continuation.finish()
        await run.value
        #expect(fetcher.requested.map(\.absoluteString) == ["https://a/new.jpg"])
    }

    @Test func aListStillSettlingWhenUpdatesEndGoesAtOnce() async {
        // `debounce` emits its last value when the upstream completes.
        let fetcher = FakeFetcher(delay: .milliseconds(1))
        let clock = ManualClock()
        let (updates, continuation) = AsyncStream<[String]>.makeStream()
        let run = Task { [prefetcher = prefetcher(fetcher, clock: clock)] in await prefetcher.run(updates) }

        continuation.yield(["https://a/1.jpg"])
        #expect(await eventually { clock.sleeping == 1 })
        continuation.finish()
        await run.value
        #expect(fetcher.requested.map(\.absoluteString) == ["https://a/1.jpg"])
        #expect(clock.sleeping == 0)
    }

    @Test func cancellingTheRunStopsBothStages() async {
        let fetcher = GatedFetcher()
        let clock = ManualClock()
        let (updates, continuation) = AsyncStream<[String]>.makeStream()
        let run = Task { [prefetcher = prefetcher(fetcher, clock: clock)] in await prefetcher.run(updates) }

        continuation.yield(["https://a/1.jpg"])
        #expect(await eventually { clock.sleeping == 1 })
        clock.advance(by: .seconds(3))
        #expect(await eventually { fetcher.requested == ["https://a/1.jpg"] })
        continuation.yield(["https://a/2.jpg"])
        #expect(await eventually { clock.sleeping == 1 })

        run.cancel()
        await run.value
        #expect(await eventually { fetcher.cancelled == ["https://a/1.jpg"] })
        #expect(clock.sleeping == 0)
        // Nothing starts afterwards.
        clock.advance(by: .seconds(10))
        try? await Task.sleep(for: .milliseconds(50))
        #expect(fetcher.requested == ["https://a/1.jpg"])
    }
}
