import Foundation
import HydraModel

// Port of Android's `chat/ChatRows.kt`.

/// A calendar day in a time zone, Kotlin's `LocalDate`.
struct ChatDay: Hashable, Sendable, Comparable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(epochMillis: Int64, timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: TimeInterval(epochMillis) / 1000))
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// `LocalDate.toString()`: "2025-12-15".
    var iso: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func < (lhs: ChatDay, rhs: ChatDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// Noon of this day in `timeZone`, for formatting.
    func date(in timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date(timeIntervalSince1970: 0)
    }

    /// The day before, Kotlin's `minusDays(1)`.
    func previous(in timeZone: TimeZone) -> ChatDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let yesterday = calendar.date(byAdding: .day, value: -1, to: date(in: timeZone)) ?? date(in: timeZone)
        let parts = calendar.dateComponents([.year, .month, .day], from: yesterday)
        return ChatDay(year: parts.year ?? year, month: parts.month ?? month, day: parts.day ?? day)
    }
}

/// What the message list shows, oldest first.
enum ChatRow: Hashable, Sendable, Identifiable {
    case day(ChatDay, firstMessageId: String)
    case newMessages
    /// `first` and `last` place it in its group: one sender's messages, each within 5 minutes of the
    /// last, on one day. The group's last message shows the time. `emojiCount` is how many emoji the
    /// text is made of; 0 when it isn't only emoji. Replies and captions keep the bubble.
    case message(ChatMessageRow)

    var key: String {
        switch self {
        case let .day(day, firstMessageId): "day-\(day.iso)-\(firstMessageId)"
        case .newMessages: "new-messages"
        case let .message(row): row.message.id
        }
    }

    var id: String { key }
}

struct ChatMessageRow: Hashable, Sendable {
    let message: ChatMessage
    let first: Bool
    let last: Bool
    let emojiCount: Int
}

/// Groups `messages` like desktop: a new group per sender, day, 5-minute gap and "New messages" line.
func chatRows(_ messages: [ChatMessage], newMessagesFromSeq: Int?, timeZone: TimeZone = .current) -> [ChatRow] {
    var rows: [ChatRow] = []
    rows.reserveCapacity(messages.count + 4)
    let days = messages.map { ChatDay(epochMillis: $0.createdAt, timeZone: timeZone) }
    let starts = messages.indices.map { index -> Bool in
        let message = messages[index]
        guard index > 0 else { return true }
        let previous = messages[index - 1]
        return previous.fromMe != message.fromMe
            || days[index - 1] != days[index]
            || message.createdAt - previous.createdAt > groupGapMillis
            || (message.seq != nil && message.seq == newMessagesFromSeq)
    }
    for (index, message) in messages.enumerated() {
        if index == 0 || days[index - 1] != days[index] { rows.append(.day(days[index], firstMessageId: message.id)) }
        if message.seq != nil && message.seq == newMessagesFromSeq { rows.append(.newMessages) }
        rows.append(.message(ChatMessageRow(
            message: message,
            first: starts[index],
            last: index == messages.count - 1 || starts[index + 1],
            emojiCount: message.isReply || message.hasImages || message.hidden ? 0 : emojiOnlyCount(message.text)
        )))
    }
    return rows
}

private let groupGapMillis: Int64 = 5 * 60_000
