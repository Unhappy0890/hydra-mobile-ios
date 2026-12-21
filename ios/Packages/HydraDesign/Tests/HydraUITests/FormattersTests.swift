import Foundation
import Testing
import HydraData
@testable import HydraUI

/// core/ui has no Kotlin tests; these cases come from Formatters.kt's KDoc and its logic.
@Suite struct FormattersTests {
    private let utc = TimeZone(identifier: "UTC")!
    private let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
    private let enUS = Locale(identifier: "en_US")
    private let now = FakeData.now // 2025-12-15 12:00 UTC
    private let minute: Int64 = 60_000

    @Test(arguments: [
        (0, "0m"), (8, "8m"), (59, "59m"), (60, "1h"), (72, "1h 12m"), (599, "9h 59m"),
        (600, "10h"), (659, "10h"), (1_080, "18h"),
    ])
    func playtime(minutes: Int, expected: String) {
        #expect(formatPlaytime(minutes) == expected)
    }

    @Test(arguments: [
        (Int64(0), "0"), (-5, "-5"), (999, "999"), (1_000, "1K"), (1_250, "1.2K"), (1_350, "1.4K"), (18_400, "18.4K"),
        (999_949, "999.9K"), (999_950, "1M"), (1_200_000, "1.2M"), (1_250_000, "1.2M"), (12_345_678, "12.3M"),
    ])
    func compact(value: Int64, expected: String) {
        #expect(formatCompact(value, locale: enUS) == expected)
    }

    @Test func compactUsesTheLanguagesUnits() {
        #expect(formatCompact(1_200_000, locale: Locale(identifier: "ru")) == "1,2\u{00A0}млн")
        #expect(formatCompact(18_400, locale: Locale(identifier: "ru")) == "18,4\u{00A0}тыс.")
    }

    @Test func compactTakesInts() {
        #expect(formatCompact(18_400 as Int) == formatCompact(Int64(18_400)))
    }

    /// Java rounds the shortest decimal form half up, unlike printf.
    @Test(arguments: [(4.6, "4.6"), (4.0, "4.0"), (4.25, "4.3"), (4.35, "4.4"), (0.15, "0.2"), (0.04, "0.0")])
    func rating(value: Double, expected: String) {
        #expect(formatRating(value, locale: enUS) == expected)
    }

    @Test func ratingAndPercentUseTheLanguagesDecimalSeparator() {
        #expect(formatRating(4.25, locale: Locale(identifier: "pt_BR")) == "4,3")
        #expect(formatPercent(3.25, locale: Locale(identifier: "ru")) == "3,3%")
        #expect(formatPercent(12.4, locale: Locale(identifier: "ru")) == "12%")
    }

    @Test(arguments: [
        (12.4, "12%"), (12.5, "13%"), (10.0, "10%"), (9.95, "10.0%"), (3.25, "3.3%"), (0.5, "0.5%"), (99.5, "100%"),
    ])
    func percent(value: Double, expected: String) {
        #expect(formatPercent(value, locale: enUS) == expected)
    }

    @Test func javaFixedHandlesExponentsAndNegatives() {
        #expect(JavaFormat.fixed(0.00001, fractionDigits: 1) == "0.0")
        #expect(JavaFormat.fixed(1e20, fractionDigits: 1) == "100000000000000000000.0")
        #expect(JavaFormat.fixed(-1.25, fractionDigits: 1) == "-1.3")
        #expect(JavaFormat.fixed(2.675, fractionDigits: 2) == "2.68")
        #expect(JavaFormat.fixed(7, fractionDigits: 0) == "7")
    }

    @Test func roundToIntTiesTowardsPositiveInfinity() {
        #expect(JavaFormat.roundToInt(2.5) == 3)
        #expect(JavaFormat.roundToInt(-2.5) == -2)
        #expect(JavaFormat.roundToInt(2.49) == 2)
    }

    @Test func javaHashCode() {
        #expect(JavaFormat.hashCode("") == 0)
        #expect(JavaFormat.hashCode("hello") == 99_162_322)
        #expect(JavaFormat.hashCode("Aa") == JavaFormat.hashCode("BB"))
        #expect(JavaFormat.hashCode("polygenelubricants") == Int32.min)
    }

    // MARK: Relative time

    private func relative(
        _ ago: Int64, resolution: Int64 = RelativeTime.minute, inSentence: Bool = false,
        timeZone: TimeZone? = nil, locale: Locale? = nil
    ) -> String {
        formatRelativeTime(now - ago, now: now, resolution: resolution, inSentence: inSentence, timeZone: timeZone ?? utc, locale: locale ?? enUS)
    }

    @Test func underAMinuteOrInTheFutureIsNow() {
        #expect(relative(0) == "Now")
        #expect(relative(59_999) == "Now")
        #expect(relative(-5 * minute) == "Now")
    }

    @Test func minutesAndHoursCountElapsedTime() {
        #expect(relative(minute) == "1 minute ago")
        #expect(relative(59 * minute + 59_000) == "59 minutes ago")
        #expect(relative(60 * minute) == "1 hour ago")
        #expect(relative(3 * 60 * minute) == "3 hours ago")
        #expect(relative(24 * 60 * minute - 1) == "23 hours ago")
    }

    @Test func daysCountCalendarDays() {
        let hour = 60 * minute
        #expect(relative(24 * hour) == "Yesterday")
        #expect(relative(36 * hour) == "Yesterday")
        #expect(relative(37 * hour) == "2 days ago")
        #expect(relative(6 * 24 * hour) == "6 days ago")
        #expect(relative(6 * 24 * hour + 23 * hour) == "7 days ago")
    }

    @Test func dayBoundariesFollowTheTimeZone() {
        let hour = 60 * minute
        // 02:00 UTC on the 14th is 23:00 on the 13th in São Paulo.
        #expect(relative(34 * hour) == "Yesterday")
        #expect(relative(34 * hour, timeZone: saoPaulo) == "2 days ago")
    }

    @Test func aWeekOrMoreShowsTheDate() {
        let day = 24 * 60 * minute
        #expect(relative(7 * day) == "Dec 8, 2025")
        #expect(relative(400 * day) == "Nov 10, 2024")
    }

    @Test func relativeTimeIsInTheDevicesLanguage() {
        let ru = Locale(identifier: "ru")
        #expect(relative(5 * minute, locale: ru) == "5 минут назад")
        #expect(relative(24 * 60 * minute, locale: ru) == "Вчера")
        #expect(relative(400 * 24 * 60 * minute, locale: ru).contains("2024"))
    }

    @Test func inSentenceDropsTheCapital() {
        let day = 24 * 60 * minute
        #expect(relative(0, inSentence: true) == "now")
        #expect(relative(day, inSentence: true) == "yesterday")
        #expect(relative(3 * day, inSentence: true) == "3 days ago")
        #expect(relative(7 * day, inSentence: true) == "Dec 8, 2025")
    }

    @Test(arguments: [
        ("pt_BR", "ontem", "há 3 dias"),
        ("ru", "вчера", "3 дня назад"),
        ("es_ES", "ayer", "hace 3 días"),
    ])
    func inSentenceLowercasesOnlyRelativeWordsInEveryShippedLanguage(identifier: String, yesterday: String, threeDays: String) {
        let locale = Locale(identifier: identifier)
        let day = 24 * 60 * minute
        #expect(relative(day, inSentence: true, locale: locale) == yesterday)
        #expect(relative(3 * day, inSentence: true, locale: locale) == threeDays)
        #expect(relative(7 * day, inSentence: true, locale: locale) == relative(7 * day, locale: locale))
        #expect(relative(400 * day, inSentence: true, locale: locale) == relative(400 * day, locale: locale))
    }

    @Test func dayResolutionCountsCalendarDays() {
        #expect(relative(30_000, resolution: RelativeTime.day) == "Today")
        #expect(relative(3 * 60 * minute, resolution: RelativeTime.day, inSentence: true) == "today")
        #expect(relative(24 * 60 * minute, resolution: RelativeTime.day) == "Yesterday")
    }

    // MARK: Language names

    @Test func languageNamesAreCapitalisedLabels() {
        #expect(languageName("pt", displayLocale: enUS) == "Portuguese")
        #expect(languageName("pt-BR", displayLocale: enUS) == "Portuguese")
        #expect(languageName("ja", displayLocale: enUS) == "Japanese")
        #expect(languageName("pt", displayLocale: Locale(identifier: "pt_BR")) == "Português")
    }

    @Test func unknownLanguagesComeBackUpperCased() {
        #expect(languageName("xx", displayLocale: enUS) == "XX")
    }
}
