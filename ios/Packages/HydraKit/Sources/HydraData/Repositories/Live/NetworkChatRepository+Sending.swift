import Foundation
import HydraModel
import HydraNetwork
import Synchronization

// Sending, retrying and the image pipeline of `NetworkChatRepository`.

extension NetworkChatRepository {
    func send(friend: UserSummary, text: String, replyToSeq: Int?, images: [ChatDraftImage]) async throws -> ChatSendResult {
        let body = text.trimmed
        if (body.isEmpty && images.isEmpty) || !session.currentSignedIn { return .failed }
        guard let me = try await myId() else { return .failed }
        if let until = sendWindow.tryAcquire() { return .rateLimited(untilMillis: until) }
        let holder = holder(friend.id)
        let original = replyToSeq.flatMap { seq in holder.value.messages.first { $0.seq == seq } }
        let message = ChatMessage(
            id: UUID().uuidString.lowercased(),
            seq: nil,
            fromMe: true,
            text: body,
            createdAt: currentTimeMillis(),
            status: .pending,
            replyToSeq: replyToSeq,
            reply: original.map { ChatReply(fromMe: $0.fromMe, text: $0.text, hidden: $0.hidden, imageCount: $0.images.count) },
            images: images.map {
                ChatImage(id: $0.id, url: URL(fileURLWithPath: $0.path).absoluteString, width: $0.width, height: $0.height, spoiler: $0.spoiler)
            }
        )
        holder.update { $0.messages.append(message) }
        rememberLast(friend.id, user: friend)
        if !images.isEmpty {
            let held = Outgoing(friendId: friend.id, text: body, replyToSeq: replyToSeq, spoilers: images.map(\.spoiler), files: images)
            outgoing.withLock { $0[message.id] = held }
        }
        return try await tasks.outliving { [self] in
            images.isEmpty ? try await deliver(friend.id, message, me) : try await deliverImages(message.id, me)
        }
    }

    func retry(friendId: String, messageId: String) async throws -> ChatSendResult {
        guard let me = try await myId() else { return .failed }
        guard let holder = existingHolder(friendId) else { return .failed }
        guard let message = holder.value.messages.first(where: { $0.id == messageId && $0.status == .failed }) else { return .failed }
        if let until = sendWindow.tryAcquire() { return .rateLimited(untilMillis: until, kept: true) }
        holder.update { $0.messages = $0.messages.withStatus(messageId, .pending) }
        if !message.hasImages {
            return try await tasks.outliving { [self] in try await deliver(friendId, message, me) }
        }
        // One the API kept from before a restart has its images up already.
        outgoing.withLock { outgoing in
            guard outgoing[messageId] == nil else { return }
            let held = Outgoing(
                friendId: friendId,
                text: message.text,
                replyToSeq: message.replyToSeq,
                spoilers: message.images.map(\.spoiler),
                files: []
            )
            for (index, image) in message.images.enumerated() { held.setId(index, image.id) }
            outgoing[messageId] = held
        }
        return try await tasks.outliving { [self] in try await deliverImages(messageId, me) }
    }

    /// Sends `message`, or retries it under the same nonce, which the API treats as one message.
    func deliver(_ friendId: String, _ message: ChatMessage, _ me: String) async throws -> ChatSendResult {
        let holder = holder(friendId)
        let result = try await attemptResult { [api] in
            try await api.sendChatMessage(
                friendId: friendId,
                request: SendChatMessageRequestDTO(body: message.text, clientNonce: message.id, replyToSeq: message.replyToSeq)
            )
        }
        if case let .success(delivered) = result {
            holder.update { $0.messages = $0.messages.mergedWith([delivered.toMessage(myId: me)], keepReactions: true) }
            // Sending moves your read pointer past everything before it.
            setUnread(friendId, 0)
            jobs.withLock { _ = $0.lastTypingPing.removeValue(forKey: friendId) }
            rememberLast(friendId)
            return .sent
        }
        switch chatErrorCode(result) {
        case ChatErrorCode.rateLimited:
            holder.update { $0.messages.removeAll { $0.id == message.id } }
            rememberLast(friendId)
            return .rateLimited(untilMillis: sendWindow.rejected())
        case ChatErrorCode.notFriends:
            holder.update { thread in
                thread.messages.removeAll { $0.id == message.id }
                thread.canSend = false
            }
            rememberLast(friendId)
            return .notFriends
        default:
            holder.update { $0.messages = $0.messages.withStatus(message.id, .failed) }
            return .failed
        }
    }

    /// Uploads whatever images of the message aren't up yet, then posts it. Every upload settles
    /// before the message can fail, so a retry never uploads an image that's still on its way.
    func deliverImages(_ messageId: String, _ me: String) async throws -> ChatSendResult {
        guard let held = outgoing.withLock({ $0[messageId] }) else { return .failed }
        let friendId = held.friendId
        let holder = holder(friendId)
        let result = try await attemptResult { [self] in
            try await uploadMissing(held, messageId)
            let ids = try held.ids.map { id in
                guard let id else { throw ChatUploadFailure.missingAttachment }
                return id
            }
            holder.update { thread in
                thread.messages = thread.messages.map { message in
                    guard message.id == messageId else { return message }
                    var uploaded = message
                    uploaded.uploadProgress = 1
                    uploaded.images = message.images.enumerated().map { index, image in
                        var image = image
                        image.id = ids[index]
                        return image
                    }
                    return uploaded
                }
            }
            let attachments = ids.enumerated().map { index, id in
                SendChatAttachmentDTO(id: id, spoiler: index < held.spoilers.count ? held.spoilers[index] : false)
            }
            return try await sendChatImages(
                friendId,
                SendChatMessageRequestDTO(body: held.text, clientNonce: messageId, replyToSeq: held.replyToSeq, attachments: attachments)
            )
        }
        if case let .success((status, body)) = result {
            if status == 201 {
                let delivered = try HydraJSON.decoder().decode(ChatMessageDTO.self, from: body).toMessage(myId: me)
                holder.update { $0.messages = $0.messages.mergedWith([delivered], keepReactions: true) }
                settled(messageId)
                // Sending moves your read pointer past everything before it.
                setUnread(friendId, 0)
                jobs.withLock { _ = $0.lastTypingPing.removeValue(forKey: friendId) }
            } else {
                let pending = try HydraJSON.decoder().decode(ChatPendingMessageDTO.self, from: body).toMessage()
                holder.update { thread in
                    thread.messages = thread.messages.map { message in
                        guard message.id == messageId else { return message }
                        var held = message
                        held.status = pending.status
                        held.uploadProgress = 1
                        return held
                    }
                }
                if pending.status == .checking { watch(friendId, messageId) }
            }
            rememberLast(friendId)
            return .sent
        }
        let code = chatErrorCode(result)
        // Reserved uploads the API no longer has go up again on retry.
        if code == ChatErrorCode.attachmentNotFound, !held.files.isEmpty { held.clearIds() }
        if code == ChatErrorCode.attachmentsUnavailable { imagesFlag.send(false) }
        holder.update { thread in
            thread.canSend = thread.canSend && code != ChatErrorCode.notFriends
            thread.messages = thread.messages.map { message in
                guard message.id == messageId else { return message }
                var failed = message
                failed.status = .failed
                failed.failure = code == ChatErrorCode.attachmentsDailyLimit ? .dailyImageLimit : nil
                return failed
            }
        }
        return code == ChatErrorCode.rateLimited ? .rateLimited(untilMillis: sendWindow.rejected(), kept: true) : .failed
    }

    /// Kotlin's `api.sendChatImages` as Retrofit's `Response<JsonObject>`: the 2xx status (201
    /// stored, 202 held) and a body that is a JSON object. `HydraAPI.sendChatImages` drops the status.
    private func sendChatImages(_ friendId: String, _ request: SendChatMessageRequestDTO) async throws -> (status: Int, body: Data) {
        let (data, status) = try await api.client.exchange(
            HTTPRequest.json(.post, "profile/chats/\(Self.pathSegment(friendId))/messages", body: request)
        )
        do {
            _ = try HydraJSON.decoder().decode(JSONObject.self, from: data)
        } catch {
            throw APIError.decoding("POST profile/chats/…/messages: \(error)")
        }
        return (status, data)
    }

    /// Reserves and uploads the images of `held` that aren't up yet, side by side.
    private func uploadMissing(_ held: Outgoing, _ messageId: String) async throws {
        let missing = held.ids.indices.filter { held.ids[$0] == nil }
        if missing.isEmpty { return }
        let total = max(held.files.reduce(Int64(0)) { $0 + $1.bytes }, 1)
        let failures = await withTaskGroup(of: (Int, (any Error)?).self) { group in
            for index in missing {
                group.addTask { [self] in
                    do {
                        guard index < held.files.count else { throw ChatUploadFailure.imageGone(index: index, messageId: messageId) }
                        let image = held.files[index]
                        let id = try await upload(held.friendId, image) { [self] sent in
                            held.setSent(index, sent)
                            showProgress(held, messageId, total)
                        }
                        held.setId(index, id)
                        held.setSent(index, image.bytes)
                        return (index, nil)
                    } catch {
                        return (index, error)
                    }
                }
            }
            var failures: [Int: any Error] = [:]
            for await (index, error) in group {
                if let error { failures[index] = error }
            }
            return failures
        }
        if let first = missing.lazy.compactMap({ failures[$0] }).first { throw first }
    }

    private func upload(_ friendId: String, _ image: ChatDraftImage, onProgress: @escaping @Sendable (Int64) -> Void) async throws -> String {
        let reservation = try await api.reserveChatAttachment(
            friendId: friendId,
            request: ChatAttachmentRequestDTO(contentType: image.contentType, size: image.bytes)
        )
        guard let url = URL(string: reservation.uploadUrl), url.scheme != nil else {
            throw APIError.invalidRequest("Bad upload URL \(reservation.uploadUrl)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue(image.contentType, forHTTPHeaderField: "Content-Type")
        let response: URLResponse
        do {
            (_, response) = try await client.upload(
                for: request,
                fromFile: URL(fileURLWithPath: image.path),
                delegate: UploadProgress(onProgress)
            )
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw ChatUploadFailure.rejected(status: status) }
        return reservation.id
    }

    /// Shows upload progress in steps of 2%, so a big image doesn't redraw the list constantly.
    private func showProgress(_ held: Outgoing, _ messageId: String, _ total: Int64) {
        guard let progress = held.advanceProgress(total: total, step: Self.progressStep) else { return }
        existingHolder(held.friendId)?.update { thread in
            thread.messages = thread.messages.map { message in
                guard message.id == messageId else { return message }
                var uploading = message
                uploading.uploadProgress = Double(progress)
                return uploading
            }
        }
    }

    /// Waits for the socket to say how the check of a held message went, and looks the conversation
    /// up again whenever it's quiet for too long. Out of lookups, Retry and Remove beat "Checking"
    /// forever.
    func watch(_ friendId: String, _ messageId: String) {
        let token = UUID()
        // Launched under the lock, so the job can't end (and clear itself) before it's in.
        let replaced = checks.withLock { running -> Job? in
            let previous = running.removeValue(forKey: messageId)
            let task = tasks.launch { [self] in
                defer {
                    self.checks.withLock { running in
                        if running[messageId]?.token == token { running.removeValue(forKey: messageId) }
                    }
                }
                @Sendable func checking() -> Bool {
                    existingHolder(friendId)?.value.messages.contains { $0.id == messageId && $0.status == .checking } == true
                }
                for _ in 0..<Self.pendingLookups {
                    do {
                        try await Task.sleep(for: .milliseconds(Self.pendingLookupMillis))
                    } catch {
                        return
                    }
                    if !checking() { return }
                    try? await catchUp(friendId)
                    if Task.isCancelled { return }
                    if !checking() { return }
                }
                existingHolder(friendId)?.update { $0.messages = $0.messages.withStatus(messageId, .failed) }
            }
            running[messageId] = Job(token: token, task: task)
            return previous
        }
        replaced?.task.cancel()
    }

    /// A message with images reached the friend or is gone: its local copies can go.
    func settled(_ messageId: String) {
        checks.withLock { $0.removeValue(forKey: messageId) }?.task.cancel()
        let held = outgoing.withLock { $0.removeValue(forKey: messageId) }
        for file in held?.files ?? [] { imagePreparer.discard(image: file) }
    }

    /// Settles what a fetched latest page shows delivered, and watches what it shows still held.
    func settleHeld(_ friendId: String, _ page: ChatMessagesPageDTO) {
        for message in page.messages ?? [] where outgoing.withLock({ $0[message.clientNonce] != nil }) {
            settled(message.clientNonce)
        }
        for pending in page.pendingMessages ?? [] where pending.status == "checking" {
            if checks.withLock({ $0[pending.clientNonce] == nil }) { watch(friendId, pending.clientNonce) }
        }
    }

    static func pathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove("/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

/// A message with images on its way: what to post, and how far its uploads got.
final class Outgoing: Sendable {
    let friendId: String
    let text: String
    let replyToSeq: Int?
    let spoilers: [Bool]
    /// The prepared images; empty for one the API kept from before a restart.
    let files: [ChatDraftImage]

    private struct Progress {
        /// The API's attachment ids, filled in as uploads are reserved.
        var ids: [String?]
        var sent: [Int64]
        var shownProgress: Float = 0
    }

    private let progress: Mutex<Progress>

    init(friendId: String, text: String, replyToSeq: Int?, spoilers: [Bool], files: [ChatDraftImage]) {
        self.friendId = friendId
        self.text = text
        self.replyToSeq = replyToSeq
        self.spoilers = spoilers
        self.files = files
        progress = Mutex(Progress(ids: Array(repeating: nil, count: spoilers.count), sent: Array(repeating: 0, count: spoilers.count)))
    }

    var ids: [String?] { progress.withLock { $0.ids } }

    func setId(_ index: Int, _ id: String) {
        progress.withLock { $0.ids[index] = id }
    }

    /// Kotlin's `ids.fill(null)`.
    func clearIds() {
        progress.withLock { $0.ids = Array(repeating: nil, count: $0.ids.count) }
    }

    func setSent(_ index: Int, _ bytes: Int64) {
        progress.withLock { $0.sent[index] = bytes }
    }

    /// The share uploaded, when it moved at least `step` since last shown (or finished); else nil.
    func advanceProgress(total: Int64, step: Float) -> Float? {
        progress.withLock { state in
            let value = min(max(Float(state.sent.reduce(0, +)) / Float(total), 0), 1)
            if value - state.shownProgress < step && value < 1 { return nil }
            state.shownProgress = value
            return value
        }
    }
}

/// Kotlin's `IOException`s from the upload path: not API errors, so they carry no chat error code.
enum ChatUploadFailure: Error, Sendable {
    case rejected(status: Int)
    case imageGone(index: Int, messageId: String)
    /// Kotlin's `checkNotNull` on an attachment id.
    case missingAttachment
}

/// Reports the bytes written so far, like Kotlin's `FileBody`.
private final class UploadProgress: NSObject, URLSessionTaskDelegate, Sendable {
    private let onProgress: @Sendable (Int64) -> Void

    init(_ onProgress: @escaping @Sendable (Int64) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        onProgress(totalBytesSent)
    }
}
