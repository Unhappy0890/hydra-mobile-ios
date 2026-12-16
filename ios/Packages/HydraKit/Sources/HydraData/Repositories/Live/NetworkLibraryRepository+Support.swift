import Foundation
import HydraNetwork
import Synchronization

/// Kotlin's `Flow.combine`: emits once every flow has a value, then on every change.
enum StreamCombiner {
    static func latest<A: Sendable, B: Sendable, R: Sendable>(
        _ a: AsyncStream<A>,
        _ b: AsyncStream<B>,
        transform: @escaping @Sendable (A, B) -> R
    ) -> AsyncStream<R> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let latest = Mutex<(A?, B?)>((nil, nil))
            let tasks = [
                Task {
                    for await value in a {
                        latest.withLock { state in
                            state.0 = value
                            if let a = state.0, let b = state.1 { continuation.yield(transform(a, b)) }
                        }
                    }
                },
                Task {
                    for await value in b {
                        latest.withLock { state in
                            state.1 = value
                            if let a = state.0, let b = state.1 { continuation.yield(transform(a, b)) }
                        }
                    }
                },
            ]
            continuation.onTermination = { _ in tasks.forEach { $0.cancel() } }
        }
    }

    static func latest<A: Sendable, B: Sendable, C: Sendable, R: Sendable>(
        _ a: AsyncStream<A>,
        _ b: AsyncStream<B>,
        _ c: AsyncStream<C>,
        transform: @escaping @Sendable (A, B, C) -> R
    ) -> AsyncStream<R> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let latest = Mutex<(A?, B?, C?)>((nil, nil, nil))
            let tasks = [
                Task {
                    for await value in a {
                        latest.withLock { state in
                            state.0 = value
                            if let a = state.0, let b = state.1, let c = state.2 { continuation.yield(transform(a, b, c)) }
                        }
                    }
                },
                Task {
                    for await value in b {
                        latest.withLock { state in
                            state.1 = value
                            if let a = state.0, let b = state.1, let c = state.2 { continuation.yield(transform(a, b, c)) }
                        }
                    }
                },
                Task {
                    for await value in c {
                        latest.withLock { state in
                            state.2 = value
                            if let a = state.0, let b = state.1, let c = state.2 { continuation.yield(transform(a, b, c)) }
                        }
                    }
                },
            ]
            continuation.onTermination = { _ in tasks.forEach { $0.cancel() } }
        }
    }
}
