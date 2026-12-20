import Foundation

public final class ActionCooldown<Key: Hashable> {
    private let window: Duration
    private let now: () -> ContinuousClock.Instant
    private var running: Set<Key> = []
    private var startedAt: [Key: ContinuousClock.Instant] = [:]

    public init(window: Duration = .milliseconds(500), now: @escaping () -> ContinuousClock.Instant = { .now }) {
        self.window = window
        self.now = now
    }

    public func start(_ key: Key) -> Bool {
        let time = now()
        if let started = startedAt[key], time - started < window { return false }
        guard running.insert(key).inserted else { return false }
        startedAt[key] = time
        return true
    }

    public func finish(_ key: Key) {
        running.remove(key)
    }
}
