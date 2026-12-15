import Foundation
import Synchronization
import SwiftUI
import Testing
import UIKit
@testable import HydraDesign

// MARK: - LRU ledger

@Suite struct LRUCostLedgerTests {
    @Test func evictsLeastRecentlyUsedFirst() {
        var ledger = LRUCostLedger<String>(costLimit: 30)
        #expect(ledger.insert("a", cost: 10).isEmpty)
        #expect(ledger.insert("b", cost: 10).isEmpty)
        #expect(ledger.insert("c", cost: 10).isEmpty)
        #expect(ledger.insert("d", cost: 10) == ["a"])
        #expect(ledger.keysByRecency == ["b", "c", "d"])
        #expect(ledger.totalCost == 30)
    }

    @Test func touchingKeepsAnEntry() {
        var ledger = LRUCostLedger<String>(costLimit: 30)
        _ = ledger.insert("a", cost: 10)
        _ = ledger.insert("b", cost: 10)
        _ = ledger.insert("c", cost: 10)
        ledger.touch("a")
        #expect(ledger.insert("d", cost: 10) == ["b"])
        #expect(ledger.contains("a"))
    }

    @Test func evictsAsManyAsNeeded() {
        var ledger = LRUCostLedger<String>(costLimit: 30)
        _ = ledger.insert("a", cost: 10)
        _ = ledger.insert("b", cost: 10)
        _ = ledger.insert("c", cost: 10)
        #expect(ledger.insert("big", cost: 25) == ["a", "b", "c"])
        #expect(ledger.count == 1)
        #expect(ledger.totalCost == 25)
    }

    @Test func rejectsAnItemLargerThanTheBudget() {
        var ledger = LRUCostLedger<String>(costLimit: 30)
        _ = ledger.insert("a", cost: 10)
        #expect(ledger.insert("huge", cost: 31) == ["huge"])
        #expect(!ledger.contains("huge"))
        #expect(ledger.contains("a"))
        #expect(ledger.totalCost == 10)
    }

    @Test func reinsertingReplacesTheCost() {
        var ledger = LRUCostLedger<String>(costLimit: 30)
        _ = ledger.insert("a", cost: 10)
        _ = ledger.insert("a", cost: 20)
        #expect(ledger.count == 1)
        #expect(ledger.totalCost == 20)
    }

    @Test func removeAndRemoveAll() {
        var ledger = LRUCostLedger<String>(costLimit: 30)
        _ = ledger.insert("a", cost: 10)
        _ = ledger.insert("b", cost: 5)
        ledger.remove("a")
        ledger.remove("missing")
        #expect(ledger.totalCost == 5)
        ledger.removeAll()
        #expect(ledger.count == 0 && ledger.totalCost == 0)
    }
}

// MARK: - Request coalescing

private actor Counter {
    private(set) var value = 0
    private(set) var cancelled = 0
    func increment() { value += 1 }
    func markCancelled() { cancelled += 1 }
}

@Suite struct RequestCoalescerTests {
    @Test func concurrentRequestsForOneKeyShareOneOperation() async throws {
        let coalescer = RequestCoalescer<String, Int>()
        let counter = Counter()
        let operation: @Sendable () async throws -> Int = {
            await counter.increment()
            try await Task.sleep(for: .milliseconds(100))
            return 42
        }
        async let a = coalescer.value(for: "cover", operation: operation)
        async let b = coalescer.value(for: "cover", operation: operation)
        async let c = coalescer.value(for: "cover", operation: operation)
        let results = try await [a, b, c]
        #expect(results == [42, 42, 42])
        #expect(await counter.value == 1)
        #expect(await coalescer.inFlightCount == 0)
    }

    @Test func differentKeysRunSeparately() async throws {
        let coalescer = RequestCoalescer<String, Int>()
        let counter = Counter()
        async let a = coalescer.value(for: "a") { await counter.increment(); return 1 }
        async let b = coalescer.value(for: "b") { await counter.increment(); return 2 }
        #expect(try await [a, b] == [1, 2])
        #expect(await counter.value == 2)
    }

    @Test func aFinishedOperationRunsAgainNextTime() async throws {
        let coalescer = RequestCoalescer<String, Int>()
        let counter = Counter()
        _ = try await coalescer.value(for: "k") { await counter.increment(); return 1 }
        _ = try await coalescer.value(for: "k") { await counter.increment(); return 1 }
        #expect(await counter.value == 2)
    }

    @Test func failuresReachEveryWaiter() async {
        struct Boom: Error {}
        let coalescer = RequestCoalescer<String, Int>()
        let operation: @Sendable () async throws -> Int = {
            try await Task.sleep(for: .milliseconds(50))
            throw Boom()
        }
        let first = Task { try await coalescer.value(for: "k", operation: operation) }
        let second = Task { try await coalescer.value(for: "k", operation: operation) }
        await #expect(throws: Boom.self) { try await first.value }
        await #expect(throws: Boom.self) { try await second.value }
    }

    @Test func cancellingTheOnlyWaiterCancelsTheOperation() async throws {
        let coalescer = RequestCoalescer<String, Int>()
        let counter = Counter()
        let waiter = Task {
            try await coalescer.value(for: "k") {
                do {
                    try await Task.sleep(for: .seconds(10))
                    return 1
                } catch {
                    await counter.markCancelled()
                    throw error
                }
            }
        }
        try await Task.sleep(for: .milliseconds(50))
        waiter.cancel()
        let result = await waiter.result
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(await counter.cancelled == 1)
        #expect(await coalescer.inFlightCount == 0)
    }

    @Test func cancellingOneOfTwoWaitersKeepsTheOperation() async throws {
        let coalescer = RequestCoalescer<String, Int>()
        let counter = Counter()
        let operation: @Sendable () async throws -> Int = {
            do {
                try await Task.sleep(for: .milliseconds(200))
                return 7
            } catch {
                await counter.markCancelled()
                throw error
            }
        }
        let leaving = Task { try await coalescer.value(for: "k", operation: operation) }
        let staying = Task { try await coalescer.value(for: "k", operation: operation) }
        try await Task.sleep(for: .milliseconds(50))
        leaving.cancel()
        #expect(try await staying.value == 7)
        #expect(await counter.cancelled == 0)
    }
}

// MARK: - Loader

/// A tiny PNG, decodable by UIKit.
private func pngData(_ color: UIColor = .systemTeal, side: CGFloat = 4) -> Data {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).pngData { context in
        color.setFill()
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    }
}

/// Answers each URL with scripted statuses, one per attempt; the last repeats.
private final class FakeFetcher: RemoteImageFetching {
    private let script: [String: [Int]]
    private let delay: Duration
    private let log = Mutex<[URL]>([])

    init(_ script: [String: [Int]] = [:], delay: Duration = .milliseconds(20)) {
        self.script = script
        self.delay = delay
    }

    var requested: [URL] { log.withLock { $0 } }
    func count(_ url: String) -> Int { requested.filter { $0.absoluteString == url }.count }

    func data(from url: URL) async throws -> (Data, URLResponse) {
        let attempt = log.withLock { log in
            log.append(url)
            return log.filter { $0 == url }.count - 1
        }
        try await Task.sleep(for: delay)
        let statuses = script[url.absoluteString] ?? [200]
        let status = statuses[min(attempt, statuses.count - 1)]
        if status == -1 { throw URLError(.notConnectedToInternet) }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (status == 200 ? pngData() : Data("nope".utf8), response)
    }
}

private final class FakeDisk: RemoteImageDiskCache {
    private let store = Mutex<[String: Data]>([:])
    let capacity: Int

    init(capacity: Int = 1_000_000) {
        self.capacity = capacity
    }

    func data(for request: RemoteImageRequest) -> Data? { store.withLock { $0[request.key] } }
    func store(_ data: Data, response: URLResponse, for request: RemoteImageRequest) { store.withLock { $0[request.key] = data } }
    func contains(_ request: RemoteImageRequest) -> Bool { store.withLock { $0[request.key] != nil } }
    var currentUsage: Int { store.withLock { $0.values.reduce(0) { $0 + $1.count } } }
    func put(_ data: Data, forKey key: String) { store.withLock { $0[key] = data } }
}

@Suite struct RemoteImageLoaderTests {
    private func request(_ string: String, cacheKey: String? = nil) -> RemoteImageRequest {
        RemoteImageRequest(string, cacheKey: cacheKey)!
    }

    @Test func concurrentLoadsOfOneImageDownloadOnce() async throws {
        let fetcher = FakeFetcher()
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let cover = request("https://cdn.example/cover.jpg")
        async let a = loader.image(for: cover)
        async let b = loader.image(for: cover)
        async let c = loader.image(for: cover)
        _ = try await (a, b, c)
        #expect(fetcher.count("https://cdn.example/cover.jpg") == 1)
    }

    @Test func memoryThenDiskBeforeNetwork() async throws {
        let fetcher = FakeFetcher()
        let disk = FakeDisk()
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: disk, fetcher: fetcher)
        let cover = request("https://cdn.example/a.jpg")
        _ = try await loader.image(for: cover)
        #expect(loader.cachedImage(for: cover) != nil)
        _ = try await loader.image(for: cover)
        #expect(fetcher.requested.count == 1)

        // A fresh memory cache still finds the bytes on disk: offline artwork.
        let offline = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: disk, fetcher: fetcher)
        _ = try await offline.image(for: cover)
        #expect(fetcher.requested.count == 1)
    }

    @Test func cacheKeySharesOneEntryAcrossSignedURLs() async throws {
        let fetcher = FakeFetcher()
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        _ = try await loader.image(for: request("https://cdn.example/shot.png?sig=1", cacheKey: "https://cdn.example/shot.png"))
        _ = try await loader.image(for: request("https://cdn.example/shot.png?sig=2", cacheKey: "https://cdn.example/shot.png"))
        #expect(fetcher.requested.count == 1)
    }

    @Test func failingURLsFallBackInOrder() async {
        let fetcher = FakeFetcher(["https://cdn.example/hero.jpg": [404]])
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let image = await loader.firstImage(
            from: [request("https://cdn.example/hero.jpg"), request("https://cdn.example/cover.jpg")],
            retry: .immediate
        )
        #expect(image != nil)
        // 404 isn't retried.
        #expect(fetcher.requested.map(\.absoluteString) == ["https://cdn.example/hero.jpg", "https://cdn.example/cover.jpg"])
    }

    @Test func aTemporaryFailureIsRetriedOnce() async {
        let fetcher = FakeFetcher(["https://cdn.example/a.jpg": [503, 200]])
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let image = await loader.firstImage(from: [request("https://cdn.example/a.jpg")], retry: .immediate)
        #expect(image != nil)
        #expect(fetcher.count("https://cdn.example/a.jpg") == 2)
    }

    @Test func onlyOneRetryPerURL() async {
        let fetcher = FakeFetcher(["https://cdn.example/a.jpg": [-1], "https://cdn.example/b.jpg": [500]])
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let image = await loader.firstImage(from: [request("https://cdn.example/a.jpg"), request("https://cdn.example/b.jpg")], retry: .immediate)
        #expect(image == nil)
        #expect(fetcher.count("https://cdn.example/a.jpg") == 2)
        #expect(fetcher.count("https://cdn.example/b.jpg") == 2)
    }

    @Test func undecodableBytesFail() async {
        let fetcher = FakeFetcher()
        let disk = FakeDisk()
        disk.put(Data("not an image".utf8), forKey: "https://cdn.example/broken.jpg")
        // Corrupt bytes on disk fall through to the network.
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: disk, fetcher: fetcher)
        #expect(await loader.firstImage(from: [request("https://cdn.example/broken.jpg")], retry: .immediate) != nil)
        #expect(fetcher.requested.count == 1)
    }

    @Test func cancellingTheLoadCancelsTheDownload() async throws {
        let fetcher = FakeFetcher(delay: .seconds(10))
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let load = Task { await loader.firstImage(from: [request("https://cdn.example/slow.jpg")], retry: .immediate) }
        try await Task.sleep(for: .milliseconds(50))
        load.cancel()
        let started = ContinuousClock.now
        #expect(await load.value == nil)
        #expect(ContinuousClock.now - started < .seconds(5))
    }

    @Test func downloadFillsTheDiskOnly() async throws {
        let fetcher = FakeFetcher()
        let disk = FakeDisk()
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: disk, fetcher: fetcher)
        let cover = request("https://cdn.example/cover.jpg")
        try await loader.download(cover)
        #expect(loader.isOnDisk(cover))
        #expect(loader.cachedImage(for: cover) == nil)
        try await loader.download(cover)
        #expect(fetcher.requested.count == 1)
    }

    @Test func temporaryErrorClassification() {
        #expect(RemoteImageLoader.isTemporary(URLError(.notConnectedToInternet)))
        #expect(RemoteImageLoader.isTemporary(URLError(.timedOut)))
        #expect(RemoteImageLoader.isTemporary(URLError(.networkConnectionLost)))
        #expect(!RemoteImageLoader.isTemporary(URLError(.cancelled)))
        #expect(!RemoteImageLoader.isTemporary(URLError(.badURL)))
        #expect(RemoteImageLoader.isTemporary(RemoteImageError.status(408)))
        #expect(RemoteImageLoader.isTemporary(RemoteImageError.status(429)))
        #expect(RemoteImageLoader.isTemporary(RemoteImageError.status(503)))
        #expect(!RemoteImageLoader.isTemporary(RemoteImageError.status(404)))
        #expect(!RemoteImageLoader.isTemporary(RemoteImageError.undecodable))
        #expect(!RemoteImageLoader.isTemporary(CancellationError()))
    }

    @Test func requestsParseLikeAndroidStrings() {
        #expect(RemoteImageRequest(nil) == nil)
        #expect(RemoteImageRequest("  ") == nil)
        #expect(RemoteImageRequest("not a url") == nil)
        #expect(RemoteImageRequest(" https://cdn.example/a.jpg ")?.url.absoluteString == "https://cdn.example/a.jpg")
        #expect(RemoteImageRequest("https://cdn.example/a.jpg?s=1", cacheKey: "k")?.key == "k")
        #expect(RemoteImageRequest("https://cdn.example/a.jpg")?.key == "https://cdn.example/a.jpg")
    }

    @MainActor @Test func cacheKeyAppliesToTheFirstURLOnly() {
        let requests = RemoteImage<Color, EmptyView>.requests("https://a.example/1.jpg", cacheKey: "k", fallbackURLs: ["https://a.example/2.jpg", ""])
        #expect(requests.map(\.key) == ["k", "https://a.example/2.jpg"])
        #expect(RemoteImage<Color, EmptyView>.requests(nil, cacheKey: "k", fallbackURLs: []).isEmpty)
    }

    @Test func urlCacheStoreKeysByCacheKey() {
        let plain = URLCacheImageStore.urlRequest(for: RemoteImageRequest(url: URL(string: "https://cdn.example/a.jpg")!))
        #expect(plain.url?.absoluteString == "https://cdn.example/a.jpg")
        let keyed = URLCacheImageStore.urlRequest(for: RemoteImageRequest(url: URL(string: "https://cdn.example/a.jpg?sig=9")!, cacheKey: "https://cdn.example/a.jpg"))
        let other = URLCacheImageStore.urlRequest(for: RemoteImageRequest(url: URL(string: "https://cdn.example/a.jpg?sig=10")!, cacheKey: "https://cdn.example/a.jpg"))
        #expect(keyed.url == other.url)
        #expect(keyed.url != plain.url)
    }
}

// MARK: - Memory cache

@Suite struct RemoteImageMemoryCacheTests {
    private func image(side: CGFloat) -> UIImage {
        UIImage(data: pngData(side: side))!
    }

    @Test func evictsLeastRecentlyUsedUnderTheBudget() {
        let small = image(side: 10)
        let cost = RemoteImageMemoryCache.cost(of: small)
        let cache = RemoteImageMemoryCache(costLimit: cost * 2)
        cache.insert(small, forKey: "a")
        cache.insert(small, forKey: "b")
        _ = cache.image(forKey: "a")
        cache.insert(small, forKey: "c")
        #expect(cache.image(forKey: "a") != nil)
        #expect(cache.image(forKey: "b") == nil)
        #expect(cache.image(forKey: "c") != nil)
    }

    @Test func costIsTheDecodedBitmap() {
        let tile = image(side: 10)
        #expect(RemoteImageMemoryCache.cost(of: tile) >= 10 * 10 * 4)
    }

    @Test func skipsImagesLargerThanTheBudget() {
        let cache = RemoteImageMemoryCache(costLimit: 16)
        cache.insert(image(side: 10), forKey: "big")
        #expect(cache.image(forKey: "big") == nil)
    }
}

// MARK: - Prefetcher

@Suite struct RemoteImagePrefetcherTests {
    @Test func ordersGroupsAndDropsBlanksAndRepeats() {
        let urls = RemoteImagePrefetcher.order([
            ["https://a/avatar.png", nil, "https://a/banner.png"],
            ["https://a/c1.jpg", "", "https://a/c2.jpg", "https://a/avatar.png"],
            ["https://a/h1.jpg", "  "],
        ])
        #expect(urls == ["https://a/avatar.png", "https://a/banner.png", "https://a/c1.jpg", "https://a/c2.jpg", "https://a/h1.jpg"])
    }

    @Test func downloadsEverythingWhenUnmetered() async {
        let fetcher = FakeFetcher(delay: .milliseconds(1))
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let prefetcher = RemoteImagePrefetcher(loader: loader, settle: .zero) { true }
        await prefetcher.prefetch(["https://a/1.jpg", "https://a/2.jpg"])
        #expect(fetcher.requested.count == 2)
        // Already fetched: nothing new.
        await prefetcher.prefetch(["https://a/1.jpg", "https://a/2.jpg", "https://a/3.jpg"])
        #expect(fetcher.requested.count == 3)
    }

    @Test func staysIdleOnAMeteredConnection() async {
        let fetcher = FakeFetcher(delay: .milliseconds(1))
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let prefetcher = RemoteImagePrefetcher(loader: loader, settle: .zero) { false }
        await prefetcher.prefetch(["https://a/1.jpg"])
        #expect(fetcher.requested.isEmpty)
    }

    @Test func stopsAtItsShareOfTheDiskCache() async {
        let fetcher = FakeFetcher(delay: .milliseconds(1))
        let tile = pngData().count
        // 70% of the cache is 2.5 tiles: still under it after two downloads, past it after three.
        let disk = FakeDisk(capacity: Int(Double(tile) * 2.5 / RemoteImagePrefetcher.prefetchShare))
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: disk, fetcher: fetcher)
        let prefetcher = RemoteImagePrefetcher(loader: loader, settle: .zero) { true }
        await prefetcher.prefetch((1...5).map { "https://a/\($0).jpg" })
        #expect(fetcher.requested.count == 3)
    }

    @Test func aNewListReplacesOneStillSettling() async {
        let fetcher = FakeFetcher(delay: .milliseconds(1))
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let prefetcher = RemoteImagePrefetcher(loader: loader, settle: .milliseconds(150)) { true }
        let (updates, continuation) = AsyncStream<[String]>.makeStream()
        let run = Task { await prefetcher.run(updates) }
        continuation.yield(["https://a/old.jpg"])
        continuation.yield(["https://a/new.jpg"])
        continuation.finish()
        await run.value
        #expect(fetcher.requested.map(\.absoluteString) == ["https://a/new.jpg"])
    }
}
