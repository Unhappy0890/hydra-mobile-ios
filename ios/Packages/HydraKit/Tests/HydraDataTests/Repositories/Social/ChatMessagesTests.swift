import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

/// Port of Android's `ChatMessagesTest`, plus the chat mappers, hiding and error codes.
@Suite struct ChatMessagesTests {
    private func message(_ id: String, _ seq: Int?, reactions: [ChatReaction] = []) -> ChatMessage {
        ChatMessage(id: id, seq: seq, fromMe: true, text: id, createdAt: 0, reactions: reactions)
    }

    @Test func deliveredMessagesSortBySeqAndUnsentOnesStayLast() {
        let loaded = [message("b", 2), message("pending", nil)]

        let merged = loaded.mergedWith([message("a", 1), message("c", 3)])

        #expect(merged.map(\.id) == ["a", "b", "c", "pending"])
    }

    @Test func aDeliveryReplacesItsOptimisticCopy() {
        var mine = message("mine", nil)
        mine.status = .pending
        let loaded = [message("a", 1), mine]

        let merged = loaded.mergedWith([message("mine", 2)])

        #expect(merged.map(\.seq) == [1, 2])
        #expect(merged.last?.status == .sent)
    }

    @Test func socketCopiesKeepTheReactionsAlreadyKnown() {
        let thumbs = [ChatReaction(emoji: "👍", fromMe: false)]
        let loaded = [message("a", 1, reactions: thumbs)]

        #expect(loaded.mergedWith([message("a", 1)], keepReactions: true).map(\.reactions) == [thumbs])
        #expect(loaded.mergedWith([message("a", 1)]).map(\.reactions) == [[]])
    }

    @Test func eachSideHasOneReaction() {
        let loaded = [message("a", 1, reactions: [ChatReaction(emoji: "👍", fromMe: false), ChatReaction(emoji: "😂", fromMe: true)])]

        let switched = loaded.withReaction(seq: 1, fromMe: true, emoji: "🔥")
        #expect(switched.first?.reactions == [ChatReaction(emoji: "👍", fromMe: false), ChatReaction(emoji: "🔥", fromMe: true)])

        let removed = switched.withReaction(seq: 1, fromMe: false, emoji: nil)
        #expect(removed.first?.reactions == [ChatReaction(emoji: "🔥", fromMe: true)])
    }

    @Test func theSendWindowAllowsTwentyMessagesPerTenSeconds() {
        let clock = SocialLock<Int64>(1_000_000)
        let window = SendWindow { clock.withLock { $0 } }

        for _ in 0..<20 { #expect(window.tryAcquire() == nil) }
        #expect(window.tryAcquire() == 1_010_000)

        clock.withLock { $0 += 10_000 }
        #expect(window.tryAcquire() == nil)
        #expect(window.rejected() == 1_020_000)
    }

    // MARK: Beyond the Kotlin tests

    @Test func aRepeatKeepsItsPlaceAndTheLatestCopy() {
        let loaded = [message("x", nil), message("y", nil)]
        var edited = message("x", nil)
        edited.text = "again"

        let merged = loaded.mergedWith([edited])

        #expect(merged.map(\.id) == ["x", "y"])
        #expect(merged.first?.text == "again")
    }

    @Test func aHeldCopyWithoutURLsKeepsTheImagesOnTheDevice() {
        var local = message("held", nil)
        local.images = [ChatImage(id: "l1", url: "file:///tmp/l1.jpg", width: 1, height: 1, spoiler: false)]
        var fromApi = message("held", nil)
        fromApi.status = .checking
        fromApi.images = [ChatImage(id: "a1", url: nil, width: 800, height: 600, spoiler: true)]

        let merged = [local].mergedWith([fromApi])

        #expect(merged.first?.images == [ChatImage(id: "a1", url: "file:///tmp/l1.jpg", width: 800, height: 600, spoiler: true)])
        #expect(merged.first?.status == .checking)
    }

    @Test func hidingEmptiesTheMessageAndItsQuotesAndRestoringFillsThemAgain() {
        var original = message("a", 1)
        original.images = [ChatImage(id: "i", url: "https://cdn/i.jpg", width: nil, height: nil, spoiler: false)]
        var quote = message("b", 2)
        quote.replyToSeq = 1
        quote.reply = ChatReply(fromMe: true, text: "a", imageCount: 1)

        let hidden = [original, quote].withHidden(seq: 1)
        #expect(hidden[0].hidden)
        #expect(hidden[0].text == "")
        #expect(hidden[0].images.map(\.url) == [nil])
        #expect(hidden[1].reply == ChatReply(fromMe: true, text: "", hidden: true, imageCount: 1))

        var restored = original
        restored.text = "back"
        restored.images = []
        let shown = hidden.withHidden(seq: 1, restored: restored)
        #expect(shown[0] == restored)
        #expect(shown[1].reply == ChatReply(fromMe: true, text: "back", hidden: false, imageCount: 0))
    }

    @Test func wireMessagesBecomeMessages() throws {
        let dto = try HydraJSON.decoder().decode(ChatMessageDTO.self, from: Data(#"""
            {"seq":4,"senderId":"Fr000001","body":"gg","clientNonce":"n4","createdAt":"2026-10-09T14:00:00.000Z",
             "replyToSeq":3,"replyTo":{"senderId":"Me000001","body":"ok","attachmentCount":2},
             "reactions":[{"userId":"Me000001","emoji":"🔥"},{"userId":"Fr000001","emoji":null}],
             "attachments":[{"id":"a","contentType":"image/png","width":10,"height":20}]}
            """#.utf8))

        let message = dto.toMessage(myId: "Me000001")

        #expect(message.id == "n4")
        #expect(!message.fromMe)
        #expect(message.createdAt == 1_791_554_400_000)
        #expect(message.reply == ChatReply(fromMe: true, text: "ok", hidden: false, imageCount: 2))
        #expect(message.reactions == [ChatReaction(emoji: "🔥", fromMe: true)])
        #expect(message.images == [ChatImage(id: "a", url: nil, width: 10, height: 20, spoiler: false)])
        #expect(!message.hidden)
        #expect(message.status == .sent)
    }

    @Test func heldMessagesTakeTheirStatus() {
        func pending(_ status: String) -> ChatMessage {
            ChatPendingMessageDTO(clientNonce: "n", status: status, createdAt: "2026-10-09T14:00:00.000Z").toMessage()
        }
        #expect(pending("checking").status == .checking)
        #expect(pending("blocked").status == .blocked)
        #expect(pending("failed").status == .failed)
        #expect(pending("anything").status == .failed)
        #expect(pending("checking").fromMe)
        #expect(pending("checking").seq == nil)
        #expect(pending("checking").text == "")
    }

    @Test func errorCodesComeFromTheBodyOrA429() {
        func http(_ status: Int, _ body: String) -> APIError { .http(status: status, body: Data(body.utf8)) }
        #expect(chatErrorCode(http(403, #"{"message":"chat/not-friends"}"#)) == ChatErrorCode.notFriends)
        #expect(chatErrorCode(http(429, #"{"message":"chat/attachments-daily-limit"}"#)) == ChatErrorCode.attachmentsDailyLimit)
        #expect(chatErrorCode(http(429, "")) == ChatErrorCode.rateLimited)
        #expect(chatErrorCode(http(500, #"{"message":"oops"}"#)) == nil)
        #expect(chatErrorCode(APIError.offline) == nil)
        #expect(chatErrorCode(nil) == nil)
    }

    @Test func savedIndexEntriesFillInKotlinsDefaults() throws {
        let entry = try HydraJSON.decoder().decode(
            ChatIndexEntry.self,
            from: Data(#"{"friendId":"F","displayName":"Kael","text":"hi","fromMe":true,"at":5}"#.utf8)
        )
        #expect(entry == ChatIndexEntry(friendId: "F", displayName: "Kael", text: "hi", fromMe: true, at: 5))

        let roundTrip = try HydraJSON.decoder().decode(ChatIndexEntry.self, from: HydraJSON.encoder().encode(entry))
        #expect(roundTrip == entry)
    }
}
