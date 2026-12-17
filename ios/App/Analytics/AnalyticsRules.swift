import Foundation
import Synchronization
import HydraData

// The pure rules of usage analytics. Android's `AnalyticsRules.kt`.

/// Whether this install sends usage events, and the detailed ones (screen views) too.
nonisolated struct Sampling: Equatable, Sendable {
    let usage: Bool
    let detail: Bool

    static let off = Sampling(usage: false, detail: false)
}

nonisolated enum AnalyticsRules {
    /// Installs are split into this many buckets; the remote settings take a percentage of them.
    static let buckets = 10_000
    static let other = "other"

    private static let settingsVersion = 1
    private static let maxPercent = 100.0
    private static let bucketsPerPercent = 100.0

    /// Android's `samplingOf`: the remote settings file decides, for this install's `bucket`.
    /// Anything unreadable, another version, switched off or out of range turns analytics off.
    static func sampling(settingsText: String, bucket: Int) -> Sampling {
        guard let file = try? JSONDecoder().decode(SettingsFile.self, from: Data(settingsText.utf8)) else { return .off }
        let shares = [file.mobile.percent, file.mobile.detailPercent]
        if file.version != settingsVersion || !file.enabled || shares.contains(where: { !(0...maxPercent).contains($0) }) {
            return .off
        }
        let usage = Double(bucket) < file.mobile.percent * bucketsPerPercent
        return Sampling(usage: usage, detail: usage && Double(bucket) < file.mobile.detailPercent * bucketsPerPercent)
    }

    /// Android's `screenNameOf`: a Kotlin route (`gg…navigation.ReviewThreadRoute/{gameId}…`) to its
    /// screen name (`review_thread`); `other` when the result isn't a valid name.
    static func screenName(route: String?) -> String {
        var name = Substring(route ?? "")
        name = name.prefix { $0 != "/" }
        name = name.prefix { $0 != "?" }
        if let dot = name.lastIndex(of: ".") { name = name[name.index(after: dot)...] }
        if name.hasSuffix("Route") { name = name.dropLast("Route".count) }
        return validScreenName(snakeCase(String(name)).lowercased())
    }

    /// The name itself when it's a valid screen name (`[a-z0-9_]{1,64}`), else `other`.
    static func validScreenName(_ name: String) -> String {
        name.wholeMatch(of: #/[a-z0-9_]{1,64}/#) != nil ? name : other
    }

    /// Android's `publicIdOf`: only ids that look like Hydra's public ones are sent.
    static func publicID(_ id: String?) -> String? {
        guard let id, id.wholeMatch(of: #/[A-Za-z0-9_-]{1,200}/#) != nil else { return nil }
        return id
    }

    /// Android's `versionOf`.
    static func version(_ name: String?) -> String {
        guard let name, name.wholeMatch(of: #/[0-9][A-Za-z0-9.+-]{0,31}/#) != nil else { return other }
        return name
    }

    /// Android's `languageOf`.
    static func language(_ code: String) -> String {
        let lowered = code.lowercased()
        return lowered.wholeMatch(of: #/[a-z]{2,3}/#) != nil ? lowered : "en"
    }

    /// Kotlin's `replace(Regex("(?<=[a-z0-9])(?=[A-Z])"), "_")`.
    private static func snakeCase(_ name: String) -> String {
        var result = ""
        var previous: Character?
        for character in name {
            if let previous, previous.isASCIILowerOrDigit, character.isASCIIUpper { result.append("_") }
            result.append(character)
            previous = character
        }
        return result
    }

    private struct Share: Decodable {
        var percent = maxPercent
        var detailPercent = maxPercent

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            // kotlinx: a missing key takes the default, an explicit null is an error.
            if container.contains(.percent) { percent = try container.decode(Double.self, forKey: .percent) }
            if container.contains(.detailPercent) { detailPercent = try container.decode(Double.self, forKey: .detailPercent) }
        }

        init() {}

        enum CodingKeys: String, CodingKey { case percent, detailPercent }
    }

    private struct SettingsFile: Decodable {
        var version = 0
        var enabled = false
        var mobile = Share()

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if container.contains(.version) { version = try container.decode(Int.self, forKey: .version) }
            if container.contains(.enabled) { enabled = try container.decode(Bool.self, forKey: .enabled) }
            if container.contains(.mobile) { mobile = try container.decode(Share.self, forKey: .mobile) }
        }

        enum CodingKeys: String, CodingKey { case version, enabled, mobile }
    }
}

private extension Character {
    nonisolated var isASCIIUpper: Bool { isASCII && isUppercase }
    nonisolated var isASCIILowerOrDigit: Bool { isASCII && (isLowercase || isNumber) }
}

/// Events sent today (UTC). Android's `DayCount`.
nonisolated struct DayCount: Equatable, Sendable {
    static let maxEventsPerDay = 60
    static let maxDetailEventsPerDay = 40

    var day = ""
    var events = 0

    /// The count with one more event, or nil when today's cap (lower for detail events) is reached.
    func take(today: String, detail: Bool) -> DayCount? {
        let used = day == today ? events : 0
        let max = detail ? Self.maxDetailEventsPerDay : Self.maxEventsPerDay
        return used < max ? DayCount(day: today, events: used + 1) : nil
    }
}

/// Android's `takeFromToday`: the daily cap, kept on the device. PostHog calls it from its own
/// queue (before sending each event), so it's locked.
nonisolated final class DailyEventLimit: Sendable {
    static let keyDay = "hydra_analytics.day"
    static let keyDayEvents = "hydra_analytics.day_events"

    private let store: any KeyValueStore
    private let lock = Mutex(())
    private let today: @Sendable () -> String

    init(store: any KeyValueStore, today: @escaping @Sendable () -> String = DailyEventLimit.utcToday) {
        self.store = store
        self.today = today
    }

    func take(detail: Bool) -> Bool {
        lock.withLock { _ in
            let counted = DayCount(
                day: store.string(forKey: Self.keyDay) ?? "",
                events: Int(store.int64(forKey: Self.keyDayEvents) ?? 0)
            )
            guard let next = counted.take(today: today(), detail: detail) else { return false }
            store.set(next.day, forKey: Self.keyDay)
            store.set(Int64(next.events), forKey: Self.keyDayEvents)
            return true
        }
    }

    /// `LocalDate.now(ZoneOffset.UTC).toString()`: `2026-12-16`.
    @Sendable static func utcToday() -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// Screens seen and the time spent on each since the last summary. Android's `UiSummary`.
/// Times are milliseconds on a clock that keeps running while the device sleeps.
final class UiSummary {
    private static let millisPerSecond: Int64 = 1_000
    private static let tenthsPerSecond = 10.0

    private var screens: [String: Int] = [:]
    private var screenMillis: [String: Int64] = [:]
    private var screen: String?
    private var countedAt: Int64?

    func show(_ name: String, now: Int64) {
        count(now)
        screen = name
        screens[name, default: 0] += 1
    }

    func resume(now: Int64) {
        countedAt = now
    }

    func restart(now: Int64) {
        screens.removeAll()
        screenMillis.removeAll()
        if countedAt != nil { countedAt = now }
    }

    func pause(now: Int64) {
        count(now)
        countedAt = nil
    }

    /// The `ui_summary` properties, then a fresh start; nil when there's nothing worth sending.
    func take() -> [String: Any]? {
        let totalMillis = screenMillis.values.reduce(0, +)
        let properties: [String: Any] = [
            "screens": screens,
            "screen_seconds": screenMillis.mapValues(Self.seconds),
            "duration_s": Self.seconds(totalMillis),
        ]
        let empty = screens.isEmpty && totalMillis < Self.millisPerSecond
        screens.removeAll()
        screenMillis.removeAll()
        return empty ? nil : properties
    }

    private func count(_ now: Int64) {
        guard let since = countedAt else { return }
        countedAt = now
        if let screen { screenMillis[screen, default: 0] += now - since }
    }

    /// Seconds to one decimal: `(millis * 10.0 / 1000).roundToLong() / 10.0`.
    private static func seconds(_ millis: Int64) -> Double {
        (Double(millis) * tenthsPerSecond / Double(millisPerSecond)).rounded() / tenthsPerSecond
    }
}
