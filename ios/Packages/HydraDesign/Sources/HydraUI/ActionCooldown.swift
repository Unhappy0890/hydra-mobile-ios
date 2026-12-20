import Foundation

public final class ActionCooldown<Key: Hashable> {
    public static var defaultWindow: Duration { .milliseconds(500) }

    private let window: Duration
    private let now: () -> ContinuousClock.Instant
    private var running: Set<Key> = []
    private var startedAt: [Key: ContinuousClock.Instant] = [:]

    public init(window: Duration = ActionCooldown.defaultWindow, now: @escaping () -> ContinuousClock.Instant = { .now }) {
        self.window = window
        self.now = now
    }

    public func start(_ key: Key) -> Bool {
        let time = now()
        startedAt = startedAt.filter { time - $0.value < window }
        guard startedAt[key] == nil, running.insert(key).inserted else { return false }
        startedAt[key] = time
        return true
    }

    public func finish(_ key: Key) {
        running.remove(key)
    }
}
