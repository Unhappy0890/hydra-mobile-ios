import Foundation
import HydraModel

/// Text the cloud screens share: sizes, dates and the subscription line.
enum CloudFormat {
    /// Android's `Formatter.formatShortFileSize`.
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    /// Android's `DateUtils.formatDateTime` with date, time and an abbreviated month.
    static func dateTime(_ millis: Int64) -> String {
        date(millis).formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    /// `DateFormat.MEDIUM`.
    static func mediumDate(_ millis: Int64) -> String {
        date(millis).formatted(date: .abbreviated, time: .omitted)
    }

    static func files(_ count: Int) -> String {
        count == 1 ? "\(count) file" : "\(count) files"
    }

    static func gamesWithSaves(_ count: Int) -> String {
        count == 1 ? "game with saves" : "games with saves"
    }

    static func giftTitle(months: Int) -> String {
        months == 1 ? "You received \(months) month of Hydra Cloud" : "You received \(months) months of Hydra Cloud"
    }

    static func subscriptionLine(_ subscription: CloudSubscription?) -> String? {
        guard let subscription else { return nil }
        let date = mediumDate(subscription.expiresAt)
        if subscription.renewing { return "Renews on \(date)" }
        if subscription.active { return "Active until \(date)" }
        return "Expired on \(date)"
    }

    static func variantLabel(_ variant: SnapshotVariant) -> String {
        switch variant {
        case .default: "Default"
        case let .steamAccount(lastDigits): "Steam ••••\(lastDigits)"
        case let .profile(lastDigits): "Profile ••••\(lastDigits)"
        }
    }

    /// The cloud games' total footprint: each game's save snapshot plus its legacy backups.
    static func totalSize(_ games: [CloudGame]) -> Int64 {
        games.reduce(0) { $0 + ($1.snapshot?.sizeBytes ?? 0) + ($1.backups?.sizeBytes ?? 0) }
    }

    private static func date(_ millis: Int64) -> Date {
        Date(timeIntervalSince1970: Double(millis) / 1000)
    }
}
