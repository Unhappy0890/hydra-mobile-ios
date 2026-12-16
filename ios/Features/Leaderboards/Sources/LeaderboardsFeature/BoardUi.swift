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

private let countdownTick: Duration = .seconds(30)
private let firstRolloverRetry: TimeInterval = 30
private let maxRolloverRetry: TimeInterval = 300
private let maxRolloverDoublings = 4

// MARK: - Text

func metricTitle(_ metric: LeaderboardMetric) -> String { metricTitle(metric.id, label: metric.label) }

func metricTitle(_ id: String, label: String) -> String {
    switch id {
    case LeaderboardMetric.playtime: "Playtime"
    case LeaderboardMetric.games: "Games played"
    case LeaderboardMetric.achievements: "Achievements"
    case LeaderboardMetric.streak: "Streak"
    default: label
    }
}

func periodLabel(_ period: LeaderboardPeriod) -> String {
    switch period {
    case .week: "This week"
    case .allTime: "All time"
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
    if metric.id == LeaderboardMetric.games { return countText(amount, one: "game", other: "games") }
    return groupedInt(amount)
}

func metricGap(_ metric: LeaderboardMetric, _ amount: Int64) -> String {
    metric.id == LeaderboardMetric.achievements ? countText(amount, one: "achievement", other: "achievements") : metricAmount(metric, amount)
}

func daysText(_ days: Int) -> String { "\(days) \(days == 1 ? "day" : "days")" }

private func countText(_ amount: Int64, one: String, other: String) -> String {
    "\(groupedInt(amount)) \(amount == 1 ? one : other)"
}

func durationText(_ minutes: Int64) -> String {
    let hours = minutes / 60
    let rest = minutes % 60
    if hours == 0 { return "\(rest) min" }
    if rest == 0 { return "\(groupedInt(hours)) h" }
    return "\(groupedInt(hours)) h \(rest) min"
}

func unrankedText(_ metricId: String, nobodyYet: Bool, oneGame: Bool = false) -> String {
    if metricId == LeaderboardMetric.achievements && nobodyYet { return "Nobody has one yet" }
    if metricId == LeaderboardMetric.achievements { return "Unlock one to join this ranking" }
    if nobodyYet { return "Nobody is here yet" }
    if oneGame { return "Play this game to join its ranking" }
    return "Play a game to join this ranking"
}

/// "Jan 5 – 11", or "Jan 29 – Feb 4" across a month: the week's days in UTC, as Android shows them.
func weekDates(_ range: WeekRange, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let last = range.end.addingTimeInterval(-0.001)
    let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()
    let end = calendar.component(.month, from: range.start) == calendar.component(.month, from: last)
        ? String(calendar.component(.day, from: last))
        : last.formatted(style)
    return "\(range.start.formatted(style)) – \(end)"
}

func countdown(until end: Date, from now: Date) -> String {
    let left = max(Int(end.timeIntervalSince(now)), 0)
    let days = left / 86_400
    let hours = left / 3_600 % 24
    let minutes = left / 60 % 60
    if days > 0 { return "\(days) d \(hours) h" }
    if hours > 0 { return "\(groupedInt(hours)) h \(minutes) min" }
    return "\(minutes) min"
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

/// A rank in its medal's gold, silver or bronze on the podium, plain `color` after.
struct RankText: View {
    let text: String
    let rank: Int?
    let font: Font
    let color: Color

    var body: some View {
        if let rank, let medal = RankMedal.of(rank) {
            Text(text).font(font.weight(.bold)).foregroundStyle(medal.brush).lineLimit(1)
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
            BoardEmpty(title: "Rankings aren't available", message: "They're not turned on for your account right now.")
        } else {
            BoardEmpty(
                title: "Couldn't load this ranking",
                message: "Check your connection and try again.",
                action: "Try again",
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
    let notifications: any NotificationsRepository
    @Environment(\.navigate) private var navigate
    @State private var unread = 0

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Search", systemImage: "magnifyingglass") { navigate(.search) }
                }
                if signedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(unread > 0 ? "Notifications, \(unread) unread" : "Notifications", systemImage: "bell") { navigate(.notifications) }
                            .badgeOverlay(unread)
                    }
                }
            }
            .task(id: signedIn) {
                guard signedIn else { unread = 0; return }
                for await count in notifications.unreadCount { unread = count }
            }
    }
}

private extension View {
    @ViewBuilder func badgeOverlay(_ count: Int) -> some View {
        if count > 0 {
            overlay(alignment: .topTrailing) {
                CountBadge(min(count, CountBadge.max)).offset(x: 6, y: -6).allowsHitTesting(false).accessibilityHidden(true)
            }
        } else {
            self
        }
    }
}

extension View {
    func rankingToolbar(signedIn: Bool, notifications: any NotificationsRepository) -> some View {
        modifier(RankingToolbar(signedIn: signedIn, notifications: notifications))
    }
}
