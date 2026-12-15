import Network
import Synchronization

/// The device's connection, for image retries and the prefetcher (Android's `ConnectivityManager`
/// checks in `NetworkImage` and `ImagePrefetcher`). Starts monitoring on first use.
public final class NetworkPath: Sendable {
    public static let shared = NetworkPath()

    private struct Snapshot: Sendable {
        var isOnline: Bool
        var isUnmetered: Bool
    }

    private let monitor = NWPathMonitor()
    private let snapshot = Mutex<Snapshot?>(nil)

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.snapshot.withLock {
                $0 = Snapshot(isOnline: path.status == .satisfied, isUnmetered: !path.isExpensive && !path.isConstrained)
            }
        }
        monitor.start(queue: DispatchQueue(label: "gg.hydralauncher.image-network"))
    }

    /// True until the first path update says otherwise.
    public var isOnline: Bool { snapshot.withLock { $0?.isOnline ?? true } }

    /// Online over Wi-Fi or Ethernet, not a hotspot, cellular or Low Data Mode: the prefetcher's
    /// "unmetered".
    public var isUnmetered: Bool { snapshot.withLock { ($0?.isOnline ?? false) && ($0?.isUnmetered ?? false) } }

    /// Returns once online, polling every `poll`, or after `timeout` at most.
    public func waitUntilOnline(timeout: Duration = .seconds(30), poll: Duration = .seconds(2)) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !isOnline, clock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: poll)
        }
    }
}
