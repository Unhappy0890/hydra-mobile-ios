import Foundation

extension AsyncStream where Element: Sendable {
    /// Kotlin's `collectLatest`: runs `body` for each value, cancelling (and waiting out) the run
    /// for the previous value when a new one arrives. `body` also gets the value before this one,
    /// nil for the first. Returns when the stream ends or the caller is cancelled.
    func collectLatest(_ body: @escaping @Sendable (_ previous: Element?, _ value: Element) async -> Void) async {
        var running: Task<Void, Never>?
        var previous: Element?
        for await value in self {
            running?.cancel()
            await running?.value
            let last = previous
            running = Task { await body(last, value) }
            previous = value
        }
        running?.cancel()
    }

    func collectLatest(_ body: @escaping @Sendable (Element) async -> Void) async {
        await collectLatest { _, value in await body(value) }
    }
}

extension NetworkMonitor {
    /// Runs `block` each time the device comes back online; returns only when cancelled.
    /// Android's `whenBackOnline`.
    func whenBackOnline(_ block: () async -> Void) async {
        var first = true
        for await online in isOnline {
            // The stream replays the current value first; only later changes count.
            if first {
                first = false
                continue
            }
            if online { await block() }
        }
    }
}
