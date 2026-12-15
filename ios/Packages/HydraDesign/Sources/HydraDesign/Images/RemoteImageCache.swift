import Foundation
import Synchronization
import UIKit

/// What to load: a URL, and optionally the key it's cached under. Screenshots are cached by their
/// URL without the signed query (`cacheKey`), so the thumbnail and the full image share one entry
/// however often the signature changes.
public struct RemoteImageRequest: Hashable, Sendable {
    public let url: URL
    public let cacheKey: String?

    public init(url: URL, cacheKey: String? = nil) {
        self.url = url
        self.cacheKey = cacheKey
    }

    /// Nil for a missing, blank or malformed URL string.
    public init?(_ string: String?, cacheKey: String? = nil) {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty,
              let url = URL(string: trimmed), url.scheme != nil
        else { return nil }
        self.init(url: url, cacheKey: cacheKey)
    }

    /// The key in both caches.
    public var key: String { cacheKey ?? url.absoluteString }
}

// MARK: - Memory

/// Decoded images in memory: an `NSCache` (purged by the system under memory pressure) whose
/// eviction under the cost budget follows `LRUCostLedger`, least recently used first.
public final class RemoteImageMemoryCache: Sendable {
    /// A tenth of the device's memory, at most 256 MB.
    public static let defaultCostLimit = min(Int(ProcessInfo.processInfo.physicalMemory / 10), 256 << 20)

    private let storage: ImageStorage
    private let ledger: Mutex<LRUCostLedger<String>>

    public init(costLimit: Int = RemoteImageMemoryCache.defaultCostLimit) {
        storage = ImageStorage(costLimit: costLimit)
        ledger = Mutex(LRUCostLedger(costLimit: costLimit))
    }

    public func image(forKey key: String) -> UIImage? {
        if let image = storage.object(forKey: key) {
            ledger.withLock { $0.touch(key) }
            return image
        }
        // The system may have purged it.
        ledger.withLock { $0.remove(key) }
        return nil
    }

    public func insert(_ image: UIImage, forKey key: String) {
        let cost = Self.cost(of: image)
        let evicted = ledger.withLock { $0.insert(key, cost: cost) }
        if !evicted.contains(key) { storage.set(image, forKey: key, cost: cost) }
        for old in evicted { storage.remove(forKey: old) }
    }

    public func removeAll() {
        ledger.withLock { $0.removeAll() }
        storage.removeAll()
    }

    /// Bytes of the decoded bitmap.
    static func cost(of image: UIImage) -> Int {
        if let cgImage = image.cgImage { return cgImage.bytesPerRow * cgImage.height }
        let pixels = image.size.width * image.scale * image.size.height * image.scale
        return Int(pixels) * 4
    }
}

/// `NSCache` is thread-safe; this box only states it for Swift's checker.
private final class ImageStorage: @unchecked Sendable {
    private let cache = NSCache<NSString, UIImage>()

    init(costLimit: Int) {
        cache.totalCostLimit = costLimit
    }

    func object(forKey key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func set(_ image: UIImage, forKey key: String, cost: Int) { cache.setObject(image, forKey: key as NSString, cost: cost) }
    func remove(forKey key: String) { cache.removeObject(forKey: key as NSString) }
    func removeAll() { cache.removeAllObjects() }
}

// MARK: - Disk

/// Downloaded image bytes on disk, so artwork shows offline (Coil's disk cache).
public protocol RemoteImageDiskCache: Sendable {
    func data(for request: RemoteImageRequest) -> Data?
    func store(_ data: Data, response: URLResponse, for request: RemoteImageRequest)
    func contains(_ request: RemoteImageRequest) -> Bool
    /// Bytes on disk now.
    var currentUsage: Int { get }
    /// Bytes the cache may hold.
    var capacity: Int { get }
}

/// The disk cache on `URLCache`. Entries are written explicitly after each download and read
/// back regardless of HTTP freshness, so an image downloaded once keeps showing offline.
public final class URLCacheImageStore: RemoteImageDiskCache {
    /// 250 MB in Caches/image_cache: sized for a large library's covers, heroes and logos, like Android.
    public static let shared = URLCacheImageStore(
        cache: URLCache(
            memoryCapacity: 0,
            diskCapacity: 250 * 1024 * 1024,
            directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appending(path: "image_cache", directoryHint: .isDirectory)
        )
    )

    private let cache: URLCache

    public init(cache: URLCache) {
        self.cache = cache
    }

    public func data(for request: RemoteImageRequest) -> Data? {
        cache.cachedResponse(for: Self.urlRequest(for: request))?.data
    }

    public func store(_ data: Data, response: URLResponse, for request: RemoteImageRequest) {
        cache.storeCachedResponse(CachedURLResponse(response: response, data: data), for: Self.urlRequest(for: request))
    }

    public func contains(_ request: RemoteImageRequest) -> Bool {
        cache.cachedResponse(for: Self.urlRequest(for: request)) != nil
    }

    public var currentUsage: Int { cache.currentDiskUsage }
    public var capacity: Int { cache.diskCapacity }

    /// The URL itself, or a stand-in URL that carries the cache key.
    static func urlRequest(for request: RemoteImageRequest) -> URLRequest {
        guard let key = request.cacheKey, key != request.url.absoluteString else { return URLRequest(url: request.url) }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "image-cache.hydra.invalid"
        components.path = "/"
        components.queryItems = [URLQueryItem(name: "key", value: key)]
        return URLRequest(url: components.url ?? request.url)
    }
}
