import Foundation
import UIKit

/// Downloads bytes for the loader. `URLSession` in the app; fakes in tests.
public protocol RemoteImageFetching: Sendable {
    func data(from url: URL) async throws -> (Data, URLResponse)
}

/// Plain `URLSession` fetching. Its own HTTP cache is off: `RemoteImageLoader` keeps the bytes in
/// its disk cache itself, so they're served offline whatever the server's cache headers say.
public struct URLSessionImageFetcher: RemoteImageFetching {
    private let session: URLSession

    public init(session: URLSession = URLSessionImageFetcher.defaultSession) {
        self.session = session
    }

    public static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpMaximumConnectionsPerHost = 6
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    public func data(from url: URL) async throws -> (Data, URLResponse) {
        try await session.data(from: url)
    }
}

public enum RemoteImageError: Error, Equatable, Sendable {
    /// The server answered with a non-2xx status.
    case status(Int)
    /// The bytes aren't an image UIKit can decode.
    case undecodable
}

/// How a failed load waits before its one retry: Android waits 2 s, then up to 30 s more for a
/// connection.
public struct RemoteImageRetry: Sendable {
    public let wait: @Sendable () async -> Void

    public init(wait: @escaping @Sendable () async -> Void) {
        self.wait = wait
    }

    public static let standard = RemoteImageRetry {
        try? await Task.sleep(for: .seconds(2))
        await NetworkPath.shared.waitUntilOnline(timeout: .seconds(30), poll: .seconds(2))
    }

    /// Retry at once (tests).
    public static let immediate = RemoteImageRetry {}
}

/// Hydra's image pipeline (Coil's role on Android): memory cache → disk cache → network, with
/// concurrent requests for one image sharing a single download and decode.
public final class RemoteImageLoader: Sendable {
    public static let shared = RemoteImageLoader()

    public let memory: RemoteImageMemoryCache
    public let disk: any RemoteImageDiskCache
    private let fetcher: any RemoteImageFetching
    private let images = RequestCoalescer<String, UIImage>()
    private let downloads = RequestCoalescer<String, Bool>()

    public init(
        memory: RemoteImageMemoryCache = RemoteImageMemoryCache(),
        disk: any RemoteImageDiskCache = URLCacheImageStore.shared,
        fetcher: any RemoteImageFetching = URLSessionImageFetcher()
    ) {
        self.memory = memory
        self.disk = disk
        self.fetcher = fetcher
    }

    /// The decoded image if it's in memory: lets a view show it on its first frame.
    public func cachedImage(for request: RemoteImageRequest) -> UIImage? {
        memory.image(forKey: request.key)
    }

    /// The image from memory, disk or the network, in that order.
    public func image(for request: RemoteImageRequest) async throws -> UIImage {
        if let image = memory.image(forKey: request.key) { return image }
        return try await images.value(for: request.key) { [self] in
            if let image = memory.image(forKey: request.key) { return image }
            if let data = disk.data(for: request), let image = await Self.decode(data) {
                memory.insert(image, forKey: request.key)
                return image
            }
            let (data, response) = try await fetch(request.url)
            guard let image = await Self.decode(data) else { throw RemoteImageError.undecodable }
            disk.store(data, response: response, for: request)
            memory.insert(image, forKey: request.key)
            return image
        }
    }

    /// Tries `requests` in order and returns the first that loads (Android's `fallbackUrls`). A
    /// temporary failure (offline, timeout, 408, 429, 5xx) is retried once per URL after `retry`
    /// waits. Nil when all fail or the task is cancelled.
    public func firstImage(from requests: [RemoteImageRequest], retry: RemoteImageRetry = .standard) async -> UIImage? {
        for request in requests {
            var retried = false
            while !Task.isCancelled {
                do {
                    return try await image(for: request)
                } catch {
                    if error is CancellationError || Task.isCancelled { return nil }
                    guard !retried, Self.isTemporary(error) else { break }
                    retried = true
                    await retry.wait()
                }
            }
            if Task.isCancelled { return nil }
        }
        return nil
    }

    /// Whether the bytes for `request` are on disk.
    public func isOnDisk(_ request: RemoteImageRequest) -> Bool {
        disk.contains(request)
    }

    /// Downloads `request` into the disk cache without decoding it or keeping it in memory: the
    /// prefetcher's "only the download matters".
    public func download(_ request: RemoteImageRequest) async throws {
        if disk.contains(request) { return }
        _ = try await downloads.value(for: request.key) { [self] in
            if disk.contains(request) { return true }
            let (data, response) = try await fetch(request.url)
            disk.store(data, response: response, for: request)
            return true
        }
    }

    private func fetch(_ url: URL) async throws -> (Data, URLResponse) {
        let (data, response) = try await fetcher.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RemoteImageError.status(http.statusCode)
        }
        return (data, response)
    }

    /// Decodes off the main thread, ready to draw.
    static func decode(_ data: Data) async -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        return await image.byPreparingForDisplay() ?? image
    }

    /// Android's `isTemporaryNetworkError`: I/O failures, request timeout, too many requests, and
    /// server errors are worth one retry; bad URLs, 4xx and undecodable bytes aren't.
    public static func isTemporary(_ error: any Error) -> Bool {
        switch error {
        case let RemoteImageError.status(code):
            return code == 408 || code == 429 || code >= 500
        case RemoteImageError.undecodable:
            return false
        case let error as URLError:
            switch error.code {
            case .cancelled, .badURL, .unsupportedURL, .fileDoesNotExist, .noPermissionsToReadFile,
                 .cannotDecodeContentData, .cannotDecodeRawData, .userAuthenticationRequired:
                return false
            default:
                return true
            }
        default:
            return false
        }
    }
}
