/// Runs at most one operation per key at a time: callers asking for a key that's already loading
/// wait for the same result (Coil's request de-duplication). The shared operation is cancelled
/// only when every caller waiting on it has been cancelled, so a cover leaving the screen stops
/// its download unless another view still shows it.
public actor RequestCoalescer<Key: Hashable & Sendable, Value: Sendable> {
    private struct Entry {
        let id: UInt64
        let task: Task<Value, any Error>
        var waiters: Int
    }

    private var entries: [Key: Entry] = [:]
    private var nextID: UInt64 = 0

    public init() {}

    /// Keys with an operation in flight.
    public var inFlightCount: Int { entries.count }

    public func value(for key: Key, operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        let entry: Entry
        if var existing = entries[key] {
            existing.waiters += 1
            entries[key] = existing
            entry = existing
        } else {
            nextID += 1
            entry = Entry(id: nextID, task: Task { try await operation() }, waiters: 1)
            entries[key] = entry
        }
        let id = entry.id
        do {
            let value = try await withTaskCancellationHandler {
                try await entry.task.value
            } onCancel: {
                Task { await self.leave(key, id: id) }
            }
            finish(key, id: id)
            return value
        } catch {
            finish(key, id: id)
            throw error
        }
    }

    /// A caller was cancelled: drop it, and cancel the operation once nobody is left waiting.
    private func leave(_ key: Key, id: UInt64) {
        guard var entry = entries[key], entry.id == id else { return }
        entry.waiters -= 1
        if entry.waiters <= 0 {
            entry.task.cancel()
            entries[key] = nil
        } else {
            entries[key] = entry
        }
    }

    /// The operation ended: later callers start afresh (and usually hit a cache instead).
    private func finish(_ key: Key, id: UInt64) {
        if entries[key]?.id == id { entries[key] = nil }
    }
}
