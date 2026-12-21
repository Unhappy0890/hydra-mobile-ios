import Foundation
import HydraData
import HydraModel

/// Text the cloud screens share: sizes, dates and the subscription line.
enum CloudFormat {
    /// Android's `Formatter.formatShortFileSize`.
    /// Android's `Formatter.formatShortFileSize`: SI units ("B", "kB", "MB"…), stepping up past
    /// 900; whole numbers for bytes and from 100 up, two decimals under 1, one under 10. So
    /// "0 B", "512 B", "4.2 MB", "12 MB", where `ByteCountFormatter` says "Zero KB" and "12.3 MB".
    static func bytes(_ value: Int64, locale: Locale = DeviceLocale.current) -> String {
        let units = [
            String(localized: "byteShort", defaultValue: "B", bundle: #bundle),
            String(localized: "kilobyteShort", defaultValue: "kB", bundle: #bundle),
            String(localized: "megabyteShort", defaultValue: "MB", bundle: #bundle),
            String(localized: "gigabyteShort", defaultValue: "GB", bundle: #bundle),
            String(localized: "terabyteShort", defaultValue: "TB", bundle: #bundle),
            String(localized: "petabyteShort", defaultValue: "PB", bundle: #bundle),
        ]
        var result = Double(value.magnitude)
        var unit = 0
        while result > 900, unit < units.count - 1 {
            result /= 1000
            unit += 1
        }
        let digits = unit == 0 || result >= 100 ? 0 : result < 1 ? 2 : result < 10 ? 1 : 0
        let number = (value < 0 ? -result : result)
            .formatted(.number.precision(.fractionLength(digits)).grouping(.never).locale(locale))
        return "\(number) \(units[unit])"
    }

    /// Android's `DateUtils.formatDateTime` with date, time and an abbreviated month.
    static func dateTime(_ millis: Int64) -> String {
        date(millis).formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(DeviceLocale.current))
    }

    /// `DateFormat.MEDIUM`.
    static func mediumDate(_ millis: Int64) -> String {
        date(millis).formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: DeviceLocale.current))
    }

    static func files(_ count: Int) -> String {
        String(localized: "\(count) files", bundle: #bundle)
    }

    static func gamesWithSaves(_ count: Int) -> String {
        String(localized: "cloud_games_with_saves", defaultValue: "\(count) games with saves", bundle: #bundle)
    }

    static func giftTitle(months: Int) -> String {
        String(localized: "You received \(months) months of Hydra Cloud", bundle: #bundle)
    }

    static func subscriptionLine(_ subscription: CloudSubscription?) -> String? {
        guard let subscription else { return nil }
        let date = mediumDate(subscription.expiresAt)
        if subscription.renewing { return String(localized: "Renews on \(date)", bundle: #bundle) }
        if subscription.active { return String(localized: "Active until \(date)", bundle: #bundle) }
        return String(localized: "Expired on \(date)", bundle: #bundle)
    }

    /// The cloud games' total footprint: each game's save snapshot plus its legacy backups.
    static func totalSize(_ games: [CloudGame]) -> Int64 {
        games.reduce(0) { $0 + ($1.snapshot?.sizeBytes ?? 0) + ($1.backups?.sizeBytes ?? 0) }
    }

    private static func date(_ millis: Int64) -> Date {
        Date(timeIntervalSince1970: Double(millis) / 1000)
    }
}
