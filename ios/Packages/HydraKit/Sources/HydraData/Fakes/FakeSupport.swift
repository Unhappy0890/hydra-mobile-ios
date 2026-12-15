import Foundation
import Synchronization

/// Hot event stream with no replay: Kotlin's `SharedFlow`. Used by the fakes' `changes`.
final class EventBroadcast<Event: Sendable>: Sendable {
    private let subscribers = Mutex<[UUID: AsyncStream<Event>.Continuation]>([:])

    func send(_ event: Event) {
        subscribers.withLock { subscribers in
            for continuation in subscribers.values { continuation.yield(event) }
        }
    }

    func stream() -> AsyncStream<Event> {
        AsyncStream(bufferingPolicy: .bufferingNewest(16)) { continuation in
            let id = UUID()
            subscribers.withLock { $0[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.subscribers.withLock { _ = $0.removeValue(forKey: id) }
            }
        }
    }
}

extension ValueBroadcast {
    /// The stream of one projection of the value, e.g. a single conversation out of a dictionary.
    func stream<T: Sendable>(of transform: @escaping @Sendable (Value) -> T) -> AsyncStream<T> {
        let source = stream()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                for await value in source { continuation.yield(transform(value)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// A throwing stream that yields one value (or the error) and finishes, like a one-shot network read.
func oneShot<T: Sendable>(_ produce: @escaping @Sendable () throws -> T) -> AsyncThrowingStream<T, any Error> {
    AsyncThrowingStream { continuation in
        do {
            continuation.yield(try produce())
            continuation.finish()
        } catch {
            continuation.finish(throwing: error)
        }
    }
}

extension Array {
    /// `skip`/`take` as the API pages, plus where the next page starts (nil at the end).
    func page(skip: Int, take: Int) -> (items: [Element], nextSkip: Int?) {
        let start = Swift.min(Swift.max(skip, 0), count)
        let end = Swift.min(start + take, count)
        return (Array(self[start..<end]), end < count ? end : nil)
    }
}
