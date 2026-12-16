import Foundation
import Testing
import HydraModel
@testable import FriendsFeature

/// Port of Android's `ChatTextTest`.
@Suite struct ChatTextTests {
    @Test func linksLeaveTrailingPunctuationOut() {
        let parts = textParts("guide: https://eldenring.wiki.fextralife.com/Builds, then (https://example.com/a_(b)).")

        #expect(parts == [
            TextPart("guide: "),
            TextPart("https://eldenring.wiki.fextralife.com/Builds", "https://eldenring.wiki.fextralife.com/Builds"),
            TextPart(", then ("),
            TextPart("https://example.com/a_(b)", "https://example.com/a_(b)"),
            TextPart(")."),
        ])
    }

    @Test func onlyHttpLinksCount() {
        #expect(textParts("ftp://x.y and www.x.y") == [TextPart("ftp://x.y and www.x.y")])
        #expect(linkHost("https://EldenRing.wiki.fextralife.com/Builds?x=1") == "eldenring.wiki.fextralife.com")
    }

    @Test func emojiOnlyMessagesAreCountedByEmoji() {
        #expect(emojiOnlyCount("🙏🙏") == 2)
        #expect(emojiOnlyCount("❤️") == 1)
        #expect(emojiOnlyCount("👍🏽") == 1)
        #expect(emojiOnlyCount("👨‍👩‍👧") == 1)
        #expect(emojiOnlyCount("🔥 🔥 🔥 🔥") == 4)
        #expect(emojiOnlyCount("gg 🔥") == 0)
        #expect(emojiOnlyCount("   ") == 0)
    }

    private func message(_ id: String, fromMe: Bool, minute: Int, seq: Int, text: String? = nil, replyToSeq: Int? = nil) -> ChatMessage {
        ChatMessage(id: id, seq: seq, fromMe: fromMe, text: text ?? id, createdAt: Int64(minute) * 60_000, replyToSeq: replyToSeq)
    }

    private func messageRows(_ rows: [ChatRow]) -> [ChatMessageRow] {
        rows.compactMap { row in
            if case let .message(message) = row { message } else { nil }
        }
    }

    private let utc = TimeZone(identifier: "UTC")!

    @Test func messagesGroupBySenderAndFiveMinutes() {
        let rows = chatRows(
            [
                message("a", fromMe: false, minute: 0, seq: 1),
                message("b", fromMe: false, minute: 4, seq: 2),
                message("c", fromMe: false, minute: 10, seq: 3),
                message("d", fromMe: true, minute: 11, seq: 4, text: "🔥", replyToSeq: 3),
                message("e", fromMe: true, minute: 12, seq: 5, text: "🔥"),
            ],
            newMessagesFromSeq: nil,
            timeZone: utc
        )

        guard case .day = rows.first else {
            Issue.record("The first row should be the day")
            return
        }
        let groups = messageRows(rows).map { "\($0.message.id) \($0.first) \($0.last)" }
        #expect(groups == ["a true false", "b false true", "c true true", "d true false", "e false true"])
        // A reply keeps its bubble even when it's only emoji.
        #expect(messageRows(rows).map(\.emojiCount) == [0, 0, 0, 0, 1])
    }

    @Test func theNewMessagesLineStartsAGroup() {
        let rows = chatRows(
            [message("a", fromMe: false, minute: 0, seq: 1), message("b", fromMe: false, minute: 1, seq: 2)],
            newMessagesFromSeq: 2,
            timeZone: utc
        )

        #expect(rows.map(\.key) == ["day-1970-01-01-a", "a", "new-messages", "b"])
        #expect(messageRows(rows).last?.first == true)
    }

    @Test func aNewDayStartsAGroup() {
        let rows = chatRows(
            [message("a", fromMe: false, minute: 0, seq: 1), message("b", fromMe: false, minute: 24 * 60 + 1, seq: 2)],
            newMessagesFromSeq: nil,
            timeZone: utc
        )

        #expect(rows.map(\.key) == ["day-1970-01-01-a", "a", "day-1970-01-02-b", "b"])
        #expect(messageRows(rows).map(\.first) == [true, true])
    }

    @Test func daysReadAsTodayYesterdayOrADate() {
        let today = ChatDay(epochMillis: 1_765_800_000_000, timeZone: utc)
        #expect(dayLabel(today, today: today, timeZone: utc) == "Today")
        #expect(dayLabel(today.previous(in: utc), today: today, timeZone: utc) == "Yesterday")
        #expect(dayLabel(ChatDay(epochMillis: 1_765_800_000_000 - 5 * 86_400_000, timeZone: utc), today: today, timeZone: utc, locale: Locale(identifier: "en_US")) == "Dec 10")
        #expect(dayLabel(ChatDay(epochMillis: 0, timeZone: utc), today: today, timeZone: utc, locale: Locale(identifier: "en_US")) == "Jan 1, 1970")
        // The month in the device's language, as Android's formatter takes the default locale.
        #expect(dayLabel(ChatDay(epochMillis: 0, timeZone: utc), today: today, timeZone: utc, locale: Locale(identifier: "fr_FR")) == "janv. 1, 1970")
    }

    @Test func quotesSayWhatTheyQuote() {
        #expect(quotedText(ChatReply(fromMe: false, text: "gg")) == "gg")
        #expect(quotedText(ChatReply(fromMe: false, text: "gg", hidden: true)) == "Message removed for breaking chat rules")
        #expect(quotedText(ChatReply(fromMe: true, text: "", imageCount: 1)) == "Image")
        #expect(quotedText(ChatReply(fromMe: true, text: "", imageCount: 3)) == "3 images")
    }

    @Test func linksBecomeURLs() {
        #expect(chatLinkURL("https://example.com/a_(b)")?.host() == "example.com")
        #expect(chatLinkURL("https://example.com/a b") != nil)
    }

    /// Android caps report details with `take(500)`, in UTF-16 units; the counter counts the same.
    @Test func reportDetailsAreCappedInUTF16Units() {
        #expect(cappedUTF16("short", to: 500) == "short")
        let emoji = String(repeating: "🔥", count: 300) // 600 units
        let capped = cappedUTF16(emoji, to: reportDetailsMaxLength)
        #expect(capped.utf16.count == 500)
        #expect(capped == String(repeating: "🔥", count: 250))
        // An emoji that doesn't fit whole is left out, never split.
        #expect(cappedUTF16("ab🔥", to: 3) == "ab")
    }

    @Test func bubblesReadAsSenderMessageAndTime() {
        let time = formatTime(0)
        let mine = ChatMessage(id: "a", seq: 1, fromMe: true, text: "on my way", createdAt: 0)
        #expect(messageAccessibilityLabel(mine, friendName: "Ana") == "You: on my way, \(time)")
        let theirs = ChatMessage(id: "b", seq: 2, fromMe: false, text: "gg", createdAt: 0)
        #expect(messageAccessibilityLabel(theirs, friendName: "Ana") == "Ana: gg, \(time)")
        let removed = ChatMessage(id: "c", seq: 3, fromMe: false, text: "bad", createdAt: 0, hidden: true)
        #expect(messageAccessibilityLabel(removed, friendName: "Ana") == "Ana: Message removed for breaking chat rules, \(time)")
    }
}
