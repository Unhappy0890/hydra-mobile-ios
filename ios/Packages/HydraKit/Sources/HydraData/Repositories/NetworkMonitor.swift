import Foundation
import HydraModel

/// Whether the device can reach the internet. Advisory only: requests still go out either way,
/// and offline they fall back to the last saved copy. Android's `NetworkMonitor`.
public protocol NetworkMonitor: Sendable {
    /// The current value, then every change.
    var isOnline: AsyncStream<Bool> { get }

    /// The latest `isOnline` value, for code that needs it synchronously.
    var currentIsOnline: Bool { get }

    /// True on Wi-Fi and other networks that don't bill by the byte.
    func isUnmetered() -> Bool

    /// `isUnmetered()` as it changes: the current value, then every change.
    var unmetered: AsyncStream<Bool> { get }
}
