import Foundation
import Synchronization

// Port of Android's `FriendSignals.kt`.

enum FriendSignal: Sendable, Equatable {
    case presence(friendId: String, online: Bool)
    case gameSession
    case requests
}

/// Realtime events that tell the friends repository what to refresh. Android's `MutableSharedFlow`
/// with a 32-signal buffer per subscriber: signals sent while nobody listens are dropped, and a
/// subscriber that falls 32 behind loses the newest ones (`tryEmit` returning false).
final class FriendSignals: Sendable {
    private static let signalBuffer = 32

    private let subscribers = Mutex<[UUID: AsyncStream<FriendSignal>.Continuation]>([:])

    init() {}

    /// Kotlin's `signals: SharedFlow`. Subscribes when called, so call it before the signals you want.
    func signals() -> AsyncStream<FriendSignal> {
        AsyncStream(bufferingPolicy: .bufferingOldest(Self.signalBuffer)) { continuation in
            let id = UUID()
            subscribers.withLock { $0[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.subscribers.withLock { _ = $0.removeValue(forKey: id) }
            }
        }
    }

    func emit(_ signal: FriendSignal) {
        subscribers.withLock { subscribers in
            for continuation in subscribers.values { continuation.yield(signal) }
        }
    }
}
