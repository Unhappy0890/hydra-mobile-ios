import Foundation
import Network

/// Follows the device's path to the internet. Android's `ConnectivityNetworkMonitor`: online once
/// the path is satisfied; unmetered when it is neither expensive (cellular, personal hotspot) nor
/// constrained (Low Data Mode), the closest iOS has to `NET_CAPABILITY_NOT_METERED`.
public final class PathNetworkMonitor: NetworkMonitor {
    private let monitor: NWPathMonitor
    private let online: ValueBroadcast<Bool>
    private let unmeteredState: ValueBroadcast<Bool>

    /// Starts monitoring at once. Until the first path arrives (a moment after launch) the device
    /// counts as online, so nothing waits on the monitor; whether it's unmetered stays unknown (false).
    public init() {
        monitor = NWPathMonitor()
        online = ValueBroadcast(true)
        unmeteredState = ValueBroadcast(false)
        monitor.pathUpdateHandler = { [online, unmeteredState] path in
            Self.apply(
                satisfied: path.status == .satisfied,
                expensive: path.isExpensive,
                constrained: path.isConstrained,
                online: online,
                unmetered: unmeteredState
            )
        }
        monitor.start(queue: DispatchQueue(label: "gg.hydralauncher.mobile.network-monitor"))
    }

    deinit {
        monitor.cancel()
    }

    public var isOnline: AsyncStream<Bool> { online.stream() }

    public var currentIsOnline: Bool { online.value }

    public func isUnmetered() -> Bool { unmeteredState.value }

    public var unmetered: AsyncStream<Bool> { unmeteredState.stream() }

    /// Runs on the monitor's serial queue. Publishes changes only, like a `StateFlow`.
    static func apply(
        satisfied: Bool,
        expensive: Bool,
        constrained: Bool,
        online: ValueBroadcast<Bool>,
        unmetered: ValueBroadcast<Bool>
    ) {
        let isUnmetered = satisfied && !expensive && !constrained
        if online.value != satisfied { online.send(satisfied) }
        if unmetered.value != isUnmetered { unmetered.send(isUnmetered) }
    }
}
