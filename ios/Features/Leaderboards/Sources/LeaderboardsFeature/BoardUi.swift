import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's BoardUi.kt: the strings, shapes and small pieces every ranking screen shares.

enum BoardStyle {
    static let rowShape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
    static let rowSurface = Color(hex: 0xFFFFFF, opacity: 8.0 / 255)
    static let rowHighlight = Color(hex: 0xFFFFFF, opacity: 26.0 / 255)
    static let rowOutline = Color(hex: 0xFFFFFF, opacity: 15.0 / 255)
    static let dimmed = Color(hex: 0x8E919B)
}

private let shinePositions: [CGFloat] = [0, 0.11, 0.16, 0.34, 0.45, 0.56, 0.82, 0.97]
private let countdownTick: Duration = .seconds(30)
private let firstRolloverRetry: TimeInterval = 30
private let maxRolloverRetry: TimeInterval = 300
private let maxRolloverDoublings = 4

// MARK: - Text

func metricTitle(_ metric: LeaderboardMetric) -> String { metricTitle(metric.id, label: metric.label) }

func metricTitle(_ id: String, label: String) -> String {
    switch id {
    case LeaderboardMetric.playtime: String(localized: "Playtime", bundle: #bundle)
    case LeaderboardMetric.games: String(localized: "Games played", bundle: #bundle)
    case LeaderboardMetric.achievements: String(localized: "Achievements", bundle: #bundle)
    case LeaderboardMetric.streak: String(localized: "Streak", bundle: #bundle)
    default: label
    }
}

func periodLabel(_ period: LeaderboardPeriod) -> String {
    switch period {
    case .week: String(localized: "This week", bundle: #bundle)
    case .allTime: String(localized: "All time", bundle: #bundle)
    }
}

/// An integer with the locale's grouping, as Android's `NumberFormat.getIntegerInstance()`.
func groupedInt<Value: BinaryInteger>(_ value: Value) -> String {
    Int64(value).formatted(.number)
}

func rankText(_ rank: Int) -> String { "#" + groupedInt(rank) }

func metricValue(_ metric: LeaderboardMetric, _ value: Double) -> String {
    metricAmount(metric, metric.kind.amount(value))
}

func metricAmount(_ metric: LeaderboardMetric, _ amount: Int64) -> String {
    if metric.kind == .duration { return durationText(amount) }
    if metric.kind == .days { return daysText(Int(amount)) }
    if metric.id == LeaderboardMetric.games { return String(localized: "\(amount) games", bundle: #bundle) }
    return groupedInt(amount)
}

func metricGap(_ metric: LeaderboardMetric, _ amount: Int64) -> String {
    metric.id == LeaderboardMetric.achievements ? String(localized: "\(amount) achievements", bundle: #bundle) : metricAmount(metric, amount)
}

func daysText(_ days: Int) -> String { String(localized: "\(days) days", bundle: #bundle) }

func durationText(_ minutes: Int64) -> String {
    let hours = minutes / 60
    let rest = minutes % 60
    if hours == 0 { return String(localized: "\(rest) min", bundle: #bundle) }
    if rest == 0 { return String(localized: "\(hours) h", bundle: #bundle) }
    return String(localized: "\(hours)\u{00A0}h \(rest)\u{00A0}min", bundle: #bundle)
}

func unrankedText(_ metricId: String, nobodyYet: Bool, oneGame: Bool = false) -> String {
    if metricId == LeaderboardMetric.achievements && nobodyYet { return String(localized: "Nobody has one yet", bundle: #bundle) }
    if metricId == LeaderboardMetric.achievements { return String(localized: "Unlock one to join this ranking", bundle: #bundle) }
    if nobodyYet { return String(localized: "Nobody is here yet", bundle: #bundle) }
    if oneGame { return String(localized: "Play this game to join its ranking", bundle: #bundle) }
    return String(localized: "Play a game to join this ranking", bundle: #bundle)
}

/// "Jan 5 – 11", or "Jan 29 – Feb 4" across a month: the week's days in UTC, in the language's own
/// interval format, as Android's `DateIntervalFormat.getInstance("MMMd", locale)` shows them.
func weekDates(_ range: WeekRange, locale: Locale = DeviceLocale.current) -> String {
    let formatter = DateIntervalFormatter()
    formatter.locale = locale
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateTemplate = "MMMd"
    return formatter.string(from: range.start, to: range.end.addingTimeInterval(-0.001))
}

func countdown(until end: Date, from now: Date) -> String {
    let left = max(Int(end.timeIntervalSince(now)), 0)
    let days = left / 86_400
    let hours = left / 3_600 % 24
    let minutes = left / 60 % 60
    if days > 0 { return String(localized: "\(days) d \(hours) h", bundle: #bundle) }
    if hours > 0 { return String(localized: "\(hours)\u{00A0}h \(minutes)\u{00A0}min", bundle: #bundle) }
    return String(localized: "\(minutes) min", bundle: #bundle)
}

/// The snackbar for a report's outcome (ReportSheet.kt `ReportOutcomeSnackbars`).
func reportOutcomeText(_ outcome: LeaderboardReportResult) -> String {
    switch outcome {
    case .sent: String(localized: "Report sent. Thanks for keeping rankings fair.", bundle: #bundle)
    case .rateLimited: String(localized: "You've sent too many reports. Try again later.", bundle: #bundle)
    case .failed: String(localized: "Couldn't send the report.", bundle: #bundle)
    }
}

// MARK: - Week clock

/// Android's `WeekRollover`: when the week ends, retry the boards with growing pauses until the
/// API serves the new one.
struct WeekRollover {
    private var end: Date?
    private var attempts = 0
    private var nextAt = Date.distantPast

    mutating func shouldRetry(weekEnd: Date, now: Date) -> Bool {
        if weekEnd != end {
            end = weekEnd
            attempts = 0
            nextAt = now
        }
        if now < nextAt { return false }
        let backoff = min(firstRolloverRetry * Double(1 << min(attempts, maxRolloverDoublings)), maxRolloverRetry)
        nextAt = now.addingTimeInterval(backoff)
        attempts += 1
        return true
    }
}

private struct WeekClock: ViewModifier {
    let range: WeekRange
    @Binding var now: Date
    let onWeekEnd: () -> Void
    @State private var rollover = WeekRollover()

    func body(content: Content) -> some View {
        content.task(id: range) {
            while !Task.isCancelled {
                now = Date()
                if now >= range.end, rollover.shouldRetry(weekEnd: range.end, now: now) { onWeekEnd() }
                try? await Task.sleep(for: countdownTick)
            }
        }
    }
}

extension View {
    /// Android's `weekClock`: keeps `now` current every 30 s and calls `onWeekEnd` once the week is over.
    func weekClock(_ range: WeekRange, now: Binding<Date>, onWeekEnd: @escaping () -> Void) -> some View {
        modifier(WeekClock(range: range, now: now, onWeekEnd: onWeekEnd))
    }
}

// MARK: - Pieces

extension RankMedal {
    /// The rankings' own podium shine (BoardUi.kt `RankMedal.shine()`): eight stops at fixed
    /// positions. Android keeps it apart from core/ui's evenly spread seven-stop `brush`, which
    /// the shared rows still use, so it lives here too.
    var shine: LinearGradient {
        let colors: [UInt32] = switch self {
        case .gold: [0xE8AD15, 0xD5900F, 0xE8AD15, 0xCA890E, 0xECBE1A, 0xB3790D, 0x664710, 0x3E2D08]
        case .silver: [0xE3E3E3, 0xCDCDCD, 0xE8E8E8, 0xBEBEBE, 0xEEEEEE, 0xA7A7A7, 0x626262, 0x363636]
        case .bronze: [0xE86615, 0xD5790F, 0xE87F15, 0xCA5D0E, 0xEC831A, 0xB33F0D, 0x662A0A, 0x3E1408]
        }
        return LinearGradient(
            stops: zip(shinePositions, colors).map { Gradient.Stop(color: Color(hex: $1), location: $0) },
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// A rank in its medal's gold, silver or bronze on the podium, plain `color` after.
struct RankText: View {
    let text: String
    let rank: Int?
    let font: Font
    let color: Color

    var body: some View {
        if let rank, let medal = RankMedal.of(rank) {
            Text(text).font(font.weight(.bold)).foregroundStyle(medal.shine).lineLimit(1)
        } else {
            Text(text).font(font).foregroundStyle(color).lineLimit(1)
        }
    }
}

struct BoardEmpty: View {
    let title: String
    let message: String
    var action: String?
    var onAction: () -> Void = {}

    var body: some View {
        EmptyState(icon: .trophy, title: title, message: message) {
            if let action {
                Button(action, action: onAction).hydraButton(.primary, size: .regular)
            }
        }
    }
}

/// Failed loads say try again; rankings switched off for the account say so and offer nothing.
struct BoardFailure<Value: Sendable>: View {
    let load: Load<Value>
    let onRetry: () -> Void

    var body: some View {
        if case .unavailable = load {
            BoardEmpty(title: String(localized: "Rankings aren't available", bundle: #bundle), message: String(localized: "They're not turned on for your account right now.", bundle: #bundle))
        } else {
            BoardEmpty(
                title: String(localized: "Couldn't load this ranking", bundle: #bundle),
                message: String(localized: "Check your connection and try again.", bundle: #bundle),
                action: String(localized: "Try again", bundle: #bundle),
                onAction: onRetry
            )
        }
    }
}

struct SkeletonRow: View {
    let height: CGFloat

    var body: some View {
        BoardStyle.rowShape.fill(BoardStyle.rowSurface)
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

struct SectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(HydraFont.labelMedium)
            .foregroundStyle(HydraColors.body)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Toolbar

/// Search and, signed in, notifications with the unread count: the trailing buttons of every
/// ranking screen (Android's `LeaderboardsTopBar`).
private struct RankingToolbar: ViewModifier {
    let signedIn: Bool
    /// The Rankings tab's search button is where the search screen grows from (Android's
    /// `sharesSearchHeader`, true on the tab root only).
    let sharesSearchHeader: Bool
    @Environment(\.navigate) private var navigate
    /// The shell's unread count (Android's `notificationsBadge`, passed down from the app).
    @Environment(\.notificationsBadge) private var unread

    private var searchButton: some View {
        Button(String(localized: "Search", bundle: #bundle), systemImage: "magnifyingglass") { navigate(.search) }
    }

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if sharesSearchHeader {
                        searchButton.sharedSearchHeader()
                    } else {
                        searchButton
                    }
                }
                if signedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        // The toolbar's own count bubble ("Top bars" artboard: `.badge(unread)`);
                        // Android caps its CountBadge at 99.
                        Button(notificationsLabel(unread: unread), systemImage: "bell") { navigate(.notifications) }
                            .badge(min(unread, CountBadge.max))
                    }
                }
            }
    }
}

/// The bell's spoken name: Android's `leaderboards_notifications` / `leaderboards_notifications_unread`.
func notificationsLabel(unread: Int) -> String {
    unread > 0 ? String(localized: "Notifications, \(unread) unread", bundle: #bundle) : String(localized: "Notifications", bundle: #bundle)
}

extension View {
    func rankingToolbar(signedIn: Bool, sharesSearchHeader: Bool = false) -> some View {
        modifier(RankingToolbar(signedIn: signedIn, sharesSearchHeader: sharesSearchHeader))
    }
}
