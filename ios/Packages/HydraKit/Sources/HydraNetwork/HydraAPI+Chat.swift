import Foundation

// Chat endpoints of Android's `HydraApi`.

extension HydraAPI {
    /// A token for the realtime socket, which pushes messages, reactions and typing.
    public func realtimeToken() async throws -> RealtimeTokenDTO {
        try await client.decode(HTTPRequest(.post, "auth/realtime"))
    }

    public func chatUnread() async throws -> ChatUnreadSummaryDTO {
        try await client.decode(HTTPRequest(.get, "profile/chats/unread"))
    }

    public func officialMessages(
        language: String,
        beforeSeq: Int? = nil,
        limit: Int? = nil
    ) async throws -> OfficialMessagesDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/official-messages",
                query: .query(.q("language", language), .q("beforeSeq", beforeSeq), .q("limit", limit))
            )
        )
    }

    public func markOfficialMessagesRead(request: OfficialMarkReadRequestDTO) async throws {
        try await client.send(HTTPRequest.json(.post, "profile/official-messages/read", body: request))
    }

    /// Every conversation, newest first; `take` is 1–50 and `cursor` the previous page's `nextCursor`.
    public func chatConversations(take: Int = 50, cursor: String? = nil) async throws -> ChatConversationsPageDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/chats",
                query: .query(.q("take", take), .q("cursor", cursor))
            )
        )
    }

    /// The latest page without a cursor; `before` and `after` can't be combined. `take` is 1–100.
    public func chatMessages(
        friendId: String,
        before: Int? = nil,
        after: Int? = nil,
        take: Int = 50
    ) async throws -> ChatMessagesPageDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/chats/\(friendId.pathSegment)/messages",
                query: .query(.q("before", before), .q("after", after), .q("take", take))
            )
        )
    }

    /// Idempotent per `clientNonce`. 403 `chat/not-friends`, 429 `chat/rate-limited`.
    public func sendChatMessage(friendId: String, request: SendChatMessageRequestDTO) async throws -> ChatMessageDTO {
        try await client.decode(
            HTTPRequest.json(.post, "profile/chats/\(friendId.pathSegment)/messages", body: request)
        )
    }

    /// A message with images: 201 with the stored message, or 202 with a `ChatPendingMessageDTO`
    /// while the API checks the images. Retrofit's `Response<JsonObject>`: the 2xx `status` says
    /// which of the two `body` is (decode it with `JSONValue.decoded`). Errors throw `APIError`.
    public func sendChatImages(
        friendId: String,
        request: SendChatMessageRequestDTO
    ) async throws -> (status: Int, body: JSONObject) {
        let request = try HTTPRequest.json(.post, "profile/chats/\(friendId.pathSegment)/messages", body: request)
        let (data, status) = try await client.exchange(request)
        do {
            return (status, try HydraJSON.decoder().decode(JSONObject.self, from: data))
        } catch {
            throw APIError.decoding("\(request.method.rawValue) \(request.path): \(error)")
        }
    }

    /// Reserves an image upload. 503 `chat/attachments-unavailable` while images can't be checked.
    public func reserveChatAttachment(
        friendId: String,
        request: ChatAttachmentRequestDTO
    ) async throws -> ChatAttachmentReservationDTO {
        try await client.decode(
            HTTPRequest.json(.post, "profile/chats/\(friendId.pathSegment)/attachments", body: request)
        )
    }

    /// Drops a blocked or failed message with images. 409 `chat/pending-message-checking` while it's checked.
    public func dismissChatPending(friendId: String, clientNonce: String) async throws {
        try await client.send(
            HTTPRequest(.delete, "profile/chats/\(friendId.pathSegment)/pending/\(clientNonce.pathSegment)")
        )
    }

    /// Reports a friend's message; reporting it again changes nothing. 429 `chat/rate-limited`.
    public func reportChatMessage(friendId: String, seq: Int, request: ChatReportRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.post, "profile/chats/\(friendId.pathSegment)/messages/\(seq)/report", body: request)
        )
    }

    /// Sets your one reaction on the message, replacing any other.
    public func setChatReaction(
        friendId: String,
        seq: Int,
        request: ChatReactionRequestDTO
    ) async throws -> ChatReactionsDTO {
        try await client.decode(
            HTTPRequest.json(.put, "profile/chats/\(friendId.pathSegment)/messages/\(seq)/reaction", body: request)
        )
    }

    public func removeChatReaction(friendId: String, seq: Int) async throws -> ChatReactionsDTO {
        try await client.decode(
            HTTPRequest(.delete, "profile/chats/\(friendId.pathSegment)/messages/\(seq)/reaction")
        )
    }

    /// Moves your read pointer forward; the friend isn't told.
    public func markChatRead(friendId: String, request: MarkChatReadRequestDTO) async throws -> ChatUnreadCountDTO {
        try await client.decode(
            HTTPRequest.json(.post, "profile/chats/\(friendId.pathSegment)/read", body: request)
        )
    }

    public func chatTyping(friendId: String) async throws {
        try await client.send(HTTPRequest(.post, "profile/chats/\(friendId.pathSegment)/typing"))
    }
}
