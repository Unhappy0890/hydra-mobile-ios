import Foundation
import Synchronization

/// Android's `MutableStateFlow` for the data layer: holds the latest value and streams it,
/// current value first, to any number of subscribers. Repositories expose `stream()` where the
/// Kotlin exposes a `StateFlow`, and call `send`/`update` where it assigns `.value`.
public final class ValueBroadcast<Value: Sendable>: Sendable {
    private struct State {
        var value: Value
        var subscribers: [UUID: AsyncStream<Value>.Continuation] = [:]
    }

    private let state: Mutex<State>

    public init(_ initial: Value) {
        state = Mutex(State(value: initial))
    }

    public var value: Value {
        state.withLock { $0.value }
    }

    public func send(_ value: Value) {
        state.withLock { state in
            state.value = value
            for subscriber in state.subscribers.values { subscriber.yield(value) }
        }
    }

    /// StateFlow semantics: assigning an equal value emits nothing.
    public func send(_ value: Value) where Value: Equatable {
        state.withLock { state in
            guard state.value != value else { return }
            state.value = value
            for subscriber in state.subscribers.values { subscriber.yield(value) }
        }
    }

    public func update(_ transform: (inout Value) -> Void) where Value: Equatable {
        state.withLock { state in
            let old = state.value
            transform(&state.value)
            guard state.value != old else { return }
            let value = state.value
            for subscriber in state.subscribers.values { subscriber.yield(value) }
        }
    }

    public func update(_ transform: (inout Value) -> Void) {
        state.withLock { state in
            transform(&state.value)
            let value = state.value
            for subscriber in state.subscribers.values { subscriber.yield(value) }
        }
    }

    /// The current value, then every change. Slow consumers see the newest value, never a backlog.
    public func stream() -> AsyncStream<Value> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let id = UUID()
            state.withLock { state in
                state.subscribers[id] = continuation
                continuation.yield(state.value)
            }
            continuation.onTermination = { [weak self] _ in
                self?.state.withLock { _ = $0.subscribers.removeValue(forKey: id) }
            }
        }
    }
}
