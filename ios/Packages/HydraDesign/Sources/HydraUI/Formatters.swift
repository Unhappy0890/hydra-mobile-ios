import Foundation
import HydraData

// Android's core/ui Formatters.kt, producing exactly its output: Java's `String.format` rounding,
// Kotlin's `roundToInt`, and `DateUtils.getRelativeTimeSpanString` in the device's language.

/// 8 → "8m", 72 → "1h 12m", 1080 → "18h".
public func formatPlaytime(_ minutes: Int) -> String {
    if minutes < 60 { return String(localized: "\(minutes)m", bundle: #bundle) }
    let hours = minutes / 60
    let rest = minutes % 60
    if hours < 10 && rest != 0 { return String(localized: "\(hours)h \(rest)m", bundle: #bundle) }
    return String(localized: "\(String(hours))h", bundle: #bundle)
}

/// "Now", "5 minutes ago", "3 hours ago", "Yesterday", "2 days ago", then the date ("Dec 15, 2025").
///
/// Android's `formatRelativeTime`: `DateUtils.getRelativeTimeSpanString(time, now, resolution)`
/// behind a "Now" for anything under a minute old (or in the future) when `resolution` is a minute.
/// Minutes and hours count elapsed time, days count calendar days in `timeZone`, and a week or more
/// shows the date with its year, all in the device's language (`Locale.getDefault()`).
/// `inSentence` drops the capital for text that follows other words ("Last played yesterday").
public func formatRelativeTime(
    _ epochMillis: Int64,
    now: Int64 = currentEpochMillis(),
    resolution: Int64 = RelativeTime.minute,
    inSentence: Bool = false,
    timeZone: TimeZone = .current,
    locale: Locale = DeviceLocale.current
) -> String {
    let age = now - epochMillis
    if age < RelativeTime.minute && resolution <= RelativeTime.minute {
        let now = String(localized: "Now", bundle: #bundle)
        return inSentence ? now.prefix(1).lowercased(with: locale) + now.dropFirst() : now
    }
    let relative = RelativeDateTimeFormatter()
    relative.locale = locale
    relative.formattingContext = inSentence ? .middleOfSentence : .beginningOfSentence
    if abs(age) < RelativeTime.hour && resolution < RelativeTime.hour {
        return relative.localizedString(from: DateComponents(minute: -Int(age / RelativeTime.minute)))
    }
    if abs(age) < RelativeTime.day && resolution < RelativeTime.day {
        return relative.localizedString(from: DateComponents(hour: -Int(age / RelativeTime.hour)))
    }
    if abs(age) < RelativeTime.week {
        let days = RelativeTime.julianDay(now, in: timeZone) - RelativeTime.julianDay(epochMillis, in: timeZone)
        relative.dateTimeStyle = abs(days) <= 1 ? .named : .numeric
        return relative.localizedString(from: DateComponents(day: -days))
    }
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.setLocalizedDateFormatFromTemplate("yMMMd")
    return formatter.string(from: Date(epochMillis: epochMillis))
}

/// 1_200_000 → "1.2M", 18_400 → "18.4K", with the language's own units ("1,2 млн").
public func formatCompact(_ value: Int64, locale: Locale) -> String {
    value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale))
}

public func formatCompact(_ value: Int64) -> String { formatCompact(value, locale: DeviceLocale.current) }

/// `formatCompact` for an `Int` count.
public func formatCompact(_ value: Int) -> String { formatCompact(Int64(value)) }

/// 4.25 → "4.3": one decimal, Java's half-up rounding, the language's decimal separator ("4,3").
public func formatRating(_ value: Double, locale: Locale) -> String {
    JavaFormat.fixed(value, fractionDigits: 1, locale: locale)
}

public func formatRating(_ value: Double) -> String { formatRating(value, locale: DeviceLocale.current) }

/// 12.4 → "12%", 3.25 → "3.3%" ("3,3%").
public func formatPercent(_ value: Double, locale: Locale) -> String {
    value >= 10 ? "\(JavaFormat.roundToInt(value))%" : JavaFormat.fixed(value, fractionDigits: 1, locale: locale) + "%"
}

public func formatPercent(_ value: Double) -> String { formatPercent(value, locale: DeviceLocale.current) }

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

public enum RelativeTime {
    public static let minute: Int64 = 60_000
    public static let hour: Int64 = 3_600_000
    public static let day: Int64 = 86_400_000
    public static let week: Int64 = 604_800_000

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
    static func fixed(_ value: Double, fractionDigits: Int, locale: Locale) -> String {
        let text = fixed(value, fractionDigits: fractionDigits)
        return text.replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    }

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
