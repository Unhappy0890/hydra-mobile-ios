import Foundation
import HydraNetwork
import Synchronization

// Helpers shared by the library and profile repositories.
//
// Android caches the API's DTOs on disk through kotlinx serialization. The Swift DTOs only
// decode, so these repositories cache the response body itself (as a JSON string) and decode it
// the same way whether it came from the network or from the saved copy.

enum RawBodyCache {
    /// Kotlin's `fetch(shelf, key, serializer, onFallback, request)` for a DTO that only decodes.
    /// `request` returns the response body; it is checked to decode before it's saved, so a bad
    /// answer never replaces a good copy. When the network fails the saved body stands in.
    static func fetch<T: Decodable & Sendable>(
        _ offline: OfflineStore,
        _ shelf: OfflineStore.Shelf,
        key: String,
        as type: T.Type = T.self,
        onFallback: @Sendable () -> Void = {},
        request: @Sendable () async throws -> Data
    ) async throws -> T {
        let decoded = Mutex<T?>(nil)
        let body = try await offline.fetch(shelf, key: key, as: String.self, onFallback: onFallback) {
            let data = try await request()
            let value = try decode(T.self, from: data)
            decoded.withLock { $0 = value }
            return String(decoding: data, as: UTF8.self)
        }
        if let value = decoded.withLock({ $0 }) { return value }
        return try decode(T.self, from: Data(body.utf8))
    }

    /// The saved body, or nil if there's none or it no longer decodes.
    static func read<T: Decodable & Sendable>(
        _ offline: OfflineStore,
        _ shelf: OfflineStore.Shelf,
        key: String,
        as type: T.Type = T.self
    ) async -> T? {
        guard let body = await offline.read(shelf, key: key, as: String.self) else { return nil }
        return try? decode(T.self, from: Data(body.utf8))
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try HydraJSON.decoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding("\(T.self): \(error)")
        }
    }

    /// One path segment, percent-encoded like Retrofit's `@Path`.
    static func pathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove("/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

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
