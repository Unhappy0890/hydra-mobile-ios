/// Deterministic least-recently-used bookkeeping under a cost budget. `RemoteImageMemoryCache`
/// uses it to decide what to evict from its `NSCache`, whose own eviction order is unspecified
/// (it still purges under memory pressure on its own).
public struct LRUCostLedger<Key: Hashable & Sendable>: Sendable {
    private struct Entry: Sendable {
        var cost: Int
        var lastUse: UInt64
    }

    public let costLimit: Int
    public private(set) var totalCost = 0
    private var entries: [Key: Entry] = [:]
    private var clock: UInt64 = 0

    public init(costLimit: Int) {
        self.costLimit = max(costLimit, 0)
    }

    public var count: Int { entries.count }

    public func contains(_ key: Key) -> Bool { entries[key] != nil }

    /// Keys from least to most recently used.
    public var keysByRecency: [Key] {
        entries.sorted { $0.value.lastUse < $1.value.lastUse }.map(\.key)
    }

    /// Records `key` as just used with `cost`, replacing an earlier entry for it, and returns what
    /// to evict to get back under the budget, least recently used first. An item that alone costs
    /// more than the budget isn't kept: the result is `[key]`.
    public mutating func insert(_ key: Key, cost: Int) -> [Key] {
        remove(key)
        let cost = max(cost, 0)
        guard cost <= costLimit else { return [key] }
        clock += 1
        entries[key] = Entry(cost: cost, lastUse: clock)
        totalCost += cost
        var evicted: [Key] = []
        while totalCost > costLimit, let oldest = leastRecentlyUsed(excluding: key) {
            remove(oldest)
            evicted.append(oldest)
        }
        return evicted
    }

    /// Marks `key` as just used. Unknown keys are ignored.
    public mutating func touch(_ key: Key) {
        guard entries[key] != nil else { return }
        clock += 1
        entries[key]?.lastUse = clock
    }

    public mutating func remove(_ key: Key) {
        guard let entry = entries.removeValue(forKey: key) else { return }
        totalCost -= entry.cost
    }

    public mutating func removeAll() {
        entries.removeAll()
        totalCost = 0
    }

    private func leastRecentlyUsed(excluding excluded: Key) -> Key? {
        entries.lazy.filter { $0.key != excluded }.min { $0.value.lastUse < $1.value.lastUse }?.key
    }
}
