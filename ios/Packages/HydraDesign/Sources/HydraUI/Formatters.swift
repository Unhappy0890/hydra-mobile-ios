import Foundation
import HydraData

// Android's core/ui Formatters.kt, producing exactly its output: Java's `String.format` rounding,
// Kotlin's `roundToInt`, and `DateUtils.getRelativeTimeSpanString` as it reads in English.

/// 8 → "8m", 72 → "1h 12m", 1080 → "18h".
public func formatPlaytime(_ minutes: Int) -> String {
    if minutes < 60 { return "\(minutes)m" }
    let hours = minutes / 60
    let rest = minutes % 60
    return hours < 10 && rest != 0 ? "\(hours)h \(rest)m" : "\(hours)h"
}

/// "Now", "5 minutes ago", "3 hours ago", "Yesterday", "2 days ago", then the date ("Dec 15, 2025").
///
/// Android's `DateUtils.getRelativeTimeSpanString(time, now, MINUTE_IN_MILLIS)` behind a "Now"
/// for anything under a minute old (or in the future): minutes and hours count elapsed time, days
/// count calendar days in `timeZone`, and a week or more shows the date with its year, formatted
/// in the device's language as `DateUtils` does (`Locale.getDefault()`), not the app's English.
public func formatRelativeTime(
    _ epochMillis: Int64,
    now: Int64 = currentEpochMillis(),
    timeZone: TimeZone = .current,
    locale: Locale = DeviceLocale.current
) -> String {
    let elapsed = now - epochMillis
    if elapsed < RelativeTime.minute { return "Now" }
    if elapsed < RelativeTime.hour {
        return RelativeTime.ago(Int(elapsed / RelativeTime.minute), one: "minute", other: "minutes")
    }
    if elapsed < RelativeTime.day {
        return RelativeTime.ago(Int(elapsed / RelativeTime.hour), one: "hour", other: "hours")
    }
    if elapsed < RelativeTime.week {
        let days = abs(RelativeTime.julianDay(now, in: timeZone) - RelativeTime.julianDay(epochMillis, in: timeZone))
        switch days {
        case 0: return "Today"
        case 1: return "Yesterday"
        default: return RelativeTime.ago(days, one: "day", other: "days")
        }
    }
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    // FORMAT_SHOW_DATE | FORMAT_SHOW_YEAR | FORMAT_ABBREV_MONTH → ICU's best pattern for "yMMMd".
    formatter.setLocalizedDateFormatFromTemplate("yMMMd")
    return formatter.string(from: Date(epochMillis: epochMillis))
}

/// 1_200_000 → "1.2M", 18_400 → "18.4K", 999 → "999".
public func formatCompact(_ value: Int64) -> String {
    func compact(_ scaled: Double, _ unit: String) -> String {
        let text = JavaFormat.fixed(scaled, fractionDigits: 1)
        return (text.hasSuffix(".0") ? String(text.dropLast(2)) : text) + unit
    }
    if value >= 999_950 { return compact(Double(value) / 1_000_000, "M") }
    if value >= 1_000 { return compact(Double(value) / 1_000, "K") }
    return String(value)
}

/// `formatCompact` for an `Int` count.
public func formatCompact(_ value: Int) -> String { formatCompact(Int64(value)) }

/// 4.25 → "4.3": one decimal, Java's half-up rounding.
public func formatRating(_ value: Double) -> String {
    JavaFormat.fixed(value, fractionDigits: 1)
}

/// 12.4 → "12%", 3.25 → "3.3%".
public func formatPercent(_ value: Double) -> String {
    value >= 10 ? "\(JavaFormat.roundToInt(value))%" : JavaFormat.fixed(value, fractionDigits: 1) + "%"
}

/// "pt" → "Portuguese", named in `displayLocale` and capitalised as a label, like desktop's
/// `Intl.DisplayNames`. Codes the system can't name come back upper-cased ("XX"). Android names
/// it in the device language (`Locale.getDefault()`), and so does this by default.
public func languageName(_ code: String, displayLocale: Locale = DeviceLocale.current) -> String {
    let language = Locale.Language(identifier: code).languageCode?.identifier ?? code
    let name = displayLocale.localizedString(forLanguageCode: language) ?? ""
    if name.trimmingCharacters(in: .whitespaces).isEmpty || name.caseInsensitiveCompare(code) == .orderedSame {
        return code.uppercased(with: displayLocale)
    }
    guard let first = name.first, first.isLowercase else { return name }
    return String(first).uppercased(with: displayLocale) + name.dropFirst()
}

/// Now, in epoch milliseconds (Kotlin's `System.currentTimeMillis()`).
public func currentEpochMillis() -> Int64 {
    Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
}

extension Date {
    /// A date from epoch milliseconds, the unit every Hydra timestamp uses.
    public init(epochMillis: Int64) {
        self.init(timeIntervalSince1970: TimeInterval(epochMillis) / 1000)
    }
}

// MARK: - Helpers

/// Android's English `one`/`other` plurals: "1 reply", "3 replies".
func plural(_ count: Int, one: String, other: String) -> String {
    "\(count) \(count == 1 ? one : other)"
}

enum RelativeTime {
    static let minute: Int64 = 60_000
    static let hour: Int64 = 3_600_000
    static let day: Int64 = 86_400_000
    static let week: Int64 = 604_800_000

    static func ago(_ count: Int, one: String, other: String) -> String {
        plural(count, one: one, other: other) + " ago"
    }

    /// libcore's `julianDay`: local milliseconds over a day, truncated like Java's integer division.
    static func julianDay(_ millis: Int64, in timeZone: TimeZone) -> Int {
        let offset = Int64(timeZone.secondsFromGMT(for: Date(epochMillis: millis))) * 1000
        return Int((millis + offset) / day)
    }
}

/// Java and Kotlin number formatting where Swift's differs.
enum JavaFormat {
    /// `String.format(Locale.US, "%.Nf", value)`. Java rounds the shortest decimal form of the
    /// double half up (1.25 → "1.3", 0.15 → "0.2"), where C's printf rounds its binary value.
    static func fixed(_ value: Double, fractionDigits: Int) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : (value > 0 ? "Infinity" : "-Infinity") }
        var exact = Decimal(string: "\(value)", locale: Locale(identifier: "en_US_POSIX")) ?? Decimal(value)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, fractionDigits, .plain)
        var text = NSDecimalNumber(decimal: rounded).stringValue
        if value.sign == .minus, !text.hasPrefix("-") { text = "-" + text }
        guard fractionDigits > 0 else { return text }
        let parts = text.split(separator: ".", maxSplits: 1)
        let fraction = parts.count > 1 ? String(parts[1]) : ""
        return parts[0] + "." + fraction + String(repeating: "0", count: max(fractionDigits - fraction.count, 0))
    }

    /// Kotlin's `Double.roundToInt()` / Java's `Math.round`: ties go towards positive infinity.
    static func roundToInt(_ value: Double) -> Int {
        guard value.isFinite else { return value.isNaN ? 0 : (value > 0 ? Int.max : Int.min) }
        return Int((value + 0.5).rounded(.down))
    }

    /// Java's `String.hashCode()`: 31-based over UTF-16 units, wrapping in 32 bits.
    static func hashCode(_ string: String) -> Int32 {
        string.utf16.reduce(Int32(0)) { hash, unit in hash &* 31 &+ Int32(unit) }
    }
}
