import Foundation
import Synchronization

/// Android's `ImagePrefetcher`: downloads artwork into the disk cache while on an unmetered
/// connection, so it shows offline even for games you haven't scrolled to yet. A big library may
/// not fit: pass covers first, and prefetching stops at `prefetchShare` of the disk cache.
///
/// The app feeds it URL lists built with `order(_:)` (your avatar and banner, then every cover,
/// then heroes and logos) whenever the library or profile changes:
///
/// ```swift
/// Task { await RemoteImagePrefetcher.shared.run(urlUpdates) }
/// ```
public final class RemoteImagePrefetcher: Sendable {
    public static let shared = RemoteImagePrefetcher()

    /// How much of the disk cache prefetching may fill, leaving room for what you browse.
    public static let prefetchShare = 0.7

    private let loader: RemoteImageLoader
    private let settle: Duration
    private let isUnmetered: @Sendable () -> Bool
    /// URLs already on disk, so later library changes only fetch what's new.
    private let fetched = Mutex<Set<String>>([])

    /// - Parameters:
    ///   - settle: how long an update must stand before it's fetched. The library arrives in a
    ///     burst of updates on launch; this waits for it to settle (Android's debounce).
    ///   - isUnmetered: whether downloading is allowed now.
    public init(
        loader: RemoteImageLoader = .shared,
        settle: Duration = .seconds(3),
        isUnmetered: @escaping @Sendable () -> Bool = { NetworkPath.shared.isUnmetered }
    ) {
        self.loader = loader
        self.settle = settle
        self.isUnmetered = isUnmetered
    }

    /// Prefetches each URL list from `updates`. A new list replaces one still settling or
    /// downloading (`collectLatest`). Returns when `updates` ends, after the last list is done,
    /// or when the calling task is cancelled.
    public func run(_ updates: AsyncStream<[String]>) async {
        let pending = Mutex<Task<Void, Never>?>(nil)
        await withTaskCancellationHandler {
            for await urls in updates {
                let next = Task { [self] in
                    try? await Task.sleep(for: settle)
                    guard !Task.isCancelled else { return }
                    await prefetch(urls)
                }
                pending.withLock { previous in
                    previous?.cancel()
                    previous = next
                }
            }
            await pending.withLock { $0 }?.value
        } onCancel: {
            pending.withLock { $0?.cancel() }
        }
    }

    /// Downloads `urls` in order into the disk cache, stopping when the connection turns metered,
    /// the cache passes `prefetchShare`, or the task is cancelled.
    public func prefetch(_ urls: [String]) async {
        guard !urls.isEmpty, isUnmetered() else { return }
        let disk = loader.disk
        for url in urls {
            if Task.isCancelled || !isUnmetered() { return }
            if fetched.withLock({ $0.contains(url) }) { continue }
            if Double(disk.currentUsage) > Double(disk.capacity) * Self.prefetchShare { return }
            guard let request = RemoteImageRequest(url) else { continue }
            var done = loader.isOnDisk(request)
            if !done {
                done = (try? await loader.download(request)) != nil
            }
            if done { _ = fetched.withLock { $0.insert(url) } }
        }
    }

    /// Flattens URL groups in priority order, dropping missing, blank and repeated URLs.
    public static func order(_ groups: [[String?]]) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for url in groups.joined() {
            guard let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, seen.insert(url).inserted else { continue }
            ordered.append(url)
        }
        return ordered
    }
}
