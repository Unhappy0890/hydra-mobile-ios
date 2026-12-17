import Foundation
import Synchronization

// The coroutine tools the chat repositories lean on, as Swift concurrency: Kotlin's
// `MutableSharedFlow(extraBufferCapacity = n)`, `combine`, `distinctUntilChanged`, `Mutex` and a
// scope whose jobs end at sign-out.

/// Kotlin's `MutableSharedFlow<T>(extraBufferCapacity = buffer)` used with `tryEmit`: no replay,
/// events sent while nobody listens are dropped, and a subscriber `buffer` behind loses the newest.
final class SharedSignal<Event: Sendable>: Sendable {
    private let buffer: Int
    private let subscribers = Mutex<[UUID: AsyncStream<Event>.Continuation]>([:])

    init(buffer: Int) {
        self.buffer = buffer
    }

    /// Subscribes when called, so call it before the events you want.
    func stream() -> AsyncStream<Event> {
        AsyncStream(bufferingPolicy: .bufferingOldest(buffer)) { continuation in
            let id = UUID()
            subscribers.withLock { $0[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.subscribers.withLock { _ = $0.removeValue(forKey: id) }
            }
        }
    }

    func emit(_ event: Event) {
        subscribers.withLock { subscribers in
            for continuation in subscribers.values { continuation.yield(event) }
        }
    }
}

/// Kotlin's `combine(a, b) { … }`: the latest of both, recomputed whenever either changes, once
/// both have a value. Ends when both sources end or the consumer stops.
func combineLatest<A: Sendable, B: Sendable, R: Sendable>(
    _ a: AsyncStream<A>,
    _ b: AsyncStream<B>,
    _ transform: @escaping @Sendable (A, B) -> R
) -> AsyncStream<R> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
        let latest = Mutex<(A?, B?)>((nil, nil))
        let emit: @Sendable () -> Void = {
            latest.withLock { values in
                guard let first = values.0, let second = values.1 else { return }
                continuation.yield(transform(first, second))
            }
        }
        let task = Task {
            await withDiscardingTaskGroup { group in
                group.addTask {
                    for await value in a {
                        latest.withLock { $0.0 = value }
                        emit()
                    }
                }
                group.addTask {
                    for await value in b {
                        latest.withLock { $0.1 = value }
                        emit()
                    }
                }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}

/// Kotlin's three-way `combine`.
func combineLatest<A: Sendable, B: Sendable, C: Sendable, R: Sendable>(
    _ a: AsyncStream<A>,
    _ b: AsyncStream<B>,
    _ c: AsyncStream<C>,
    _ transform: @escaping @Sendable (A, B, C) -> R
) -> AsyncStream<R> {
    combineLatest(combineLatest(a, b) { ($0, $1) }, c) { pair, third in transform(pair.0, pair.1, third) }
}

extension AsyncStream where Element: Sendable & Equatable {
    /// Kotlin's `distinctUntilChanged()`.
    func removingDuplicates() -> AsyncStream<Element> {
        let source = self
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                var last: Element?
                for await value in source where value != last {
                    last = value
                    continuation.yield(value)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

extension ValueBroadcast {
    /// Kotlin's `stateFlow.map { … }.stateIn(…)`: one projection of the value, emitted when it changes.
    func distinctStream<T: Sendable & Equatable>(_ transform: @escaping @Sendable (Value) -> T) -> AsyncStream<T> {
        let source = stream()
        return AsyncStream<T>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                var last: T?
                for await value in source {
                    let projected = transform(value)
                    if projected == last { continue }
                    last = projected
                    continuation.yield(projected)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Kotlin's coroutine `Mutex`: `withLock` suspends, rather than blocks, until the lock is free.
/// Waiters go in the order they arrived.
final class AsyncLock: Sendable {
    private struct State {
        var locked = false
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    func withLock<T>(_ body: () async throws -> T) async rethrows -> T {
        await lock()
        defer { unlock() }
        return try await body()
    }

    private func lock() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let acquired = state.withLock { state -> Bool in
                if state.locked {
                    state.waiters.append(continuation)
                    return false
                }
                state.locked = true
                return true
            }
            if acquired { continuation.resume() }
        }
    }

    private func unlock() {
        let next = state.withLock { state -> CheckedContinuation<Void, Never>? in
            if state.waiters.isEmpty {
                state.locked = false
                return nil
            }
            // The lock passes straight to the next waiter.
            return state.waiters.removeFirst()
        }
        next?.resume()
    }
}

/// The jobs a repository launches into Kotlin's application scope for one signed-in session:
/// `cancelAll()` at sign-out ends every one still running, so none outlives the session.
final class SessionTasks: Sendable {
    private let tasks = Mutex<[UUID: Task<Void, Never>]>([:])

    /// Kotlin's `scope.launch { … }`.
    @discardableResult
    func launch(_ operation: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        let id = UUID()
        return tasks.withLock { tasks in
            // Inserted under the lock, so the task can't remove itself before it's in.
            let task = Task { [weak self] in
                await operation()
                self?.finished(id)
            }
            tasks[id] = task
            return task
        }
    }

    /// Kotlin's `scope.async { … }.await()`: runs `operation` to the end even if the caller is
    /// cancelled, unless the session ends first.
    func outliving<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let result = Mutex<Result<T, any Error>?>(nil)
        await launch {
            do {
                let value = try await operation()
                result.withLock { $0 = .success(value) }
            } catch {
                result.withLock { $0 = .failure(error) }
            }
        }.value
        guard let outcome = result.withLock({ $0 }) else { throw CancellationError() }
        return try outcome.get()
    }

    func cancelAll() {
        let running = tasks.withLock { tasks in
            defer { tasks.removeAll() }
            return Array(tasks.values)
        }
        for task in running { task.cancel() }
    }

    private func finished(_ id: UUID) {
        tasks.withLock { _ = $0.removeValue(forKey: id) }
    }
}
