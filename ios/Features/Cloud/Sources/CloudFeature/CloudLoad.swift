import Foundation

/// What one section of a cloud screen is showing. Android's `CloudLoad`.
enum CloudLoad<Value: Sendable>: Sendable {
    case loading
    case failed
    case ready(Value)

    var value: Value? {
        if case let .ready(value) = self { value } else { nil }
    }

    var isReady: Bool { value != nil }

    var isFailed: Bool {
        if case .failed = self { true } else { false }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    /// A quiet refresh that fails keeps what the screen already shows.
    func orKept(_ shown: CloudLoad<Value>, quietly: Bool) -> CloudLoad<Value> {
        quietly && isFailed && shown.isReady ? shown : self
    }
}

extension CloudLoad: Equatable where Value: Equatable {}

/// Runs `block`, turning any failure into `.failed`. Cancellation still propagates.
nonisolated(nonsending) func cloudLoad<T: Sendable>(_ block: () async throws -> T) async throws -> CloudLoad<T> {
    do {
        return .ready(try await block())
    } catch is CancellationError {
        throw CancellationError()
    } catch {
        try Task.checkCancellation()
        return .failed
    }
}
