import Foundation
import HydraModel
import HydraNetwork

// The Messages list, unread counts and features of `NetworkChatRepository`, and their offline copy.

extension NetworkChatRepository {
    /// The first page of conversations, which also brings the ones on it up to date.
    func refreshConversations() async throws {
        let page = try await attempt { [api] in try await api.chatConversations(take: Self.conversationsPageSize) }
        guard let page else {
            paging.update { paging in
                if !paging.firstPageLoaded { paging.firstPageFailed = true }
            }
            return
        }
        jobs.withLock { $0.conversationsCursor = page.nextCursor }
        try await addConversations(page.conversations ?? [])
        paging.update { paging in
            paging.firstPageLoaded = true
            paging.firstPageFailed = false
            paging.hasOlder = page.nextCursor != nil
        }
    }

    func loadMoreConversations() {
        enum Plan { case none, first, older(cursor: String) }
        let token = UUID()
        let firstPageLoaded = paging.value.firstPageLoaded
        // Kotlin's `conversationsJob?.isActive` check and launch, as one step.
        let plan = jobs.withLock { jobs -> Plan in
            if jobs.conversationsJob != nil { return .none }
            if !firstPageLoaded {
                jobs.conversationsJob = token
                return .first
            }
            guard let cursor = jobs.conversationsCursor else { return .none }
            jobs.conversationsJob = token
            return .older(cursor: cursor)
        }
        let finished: @Sendable () -> Void = { [self] in
            self.jobs.withLock { jobs in
                if jobs.conversationsJob == token { jobs.conversationsJob = nil }
            }
        }
        switch plan {
        case .none:
            return
        case .first:
            paging.update { $0.firstPageFailed = false }
            tasks.launch { [self] in
                try? await refreshConversations()
                finished()
            }
        case let .older(cursor):
            tasks.launch { [self] in
                defer { finished() }
                paging.update { paging in
                    paging.loadingOlder = true
                    paging.olderFailed = false
                }
                let page: ChatConversationsPageDTO?
                do {
                    page = try await attempt { [api] in
                        try await api.chatConversations(take: Self.conversationsPageSize, cursor: cursor)
                    }
                } catch {
                    return
                }
                if let page, jobs.withLock({ $0.conversationsCursor }) == cursor {
                    jobs.withLock { $0.conversationsCursor = page.nextCursor }
                    do {
                        try await addConversations(page.conversations ?? [])
                    } catch {
                        return
                    }
                }
                let hasOlder = jobs.withLock { $0.conversationsCursor } != nil
                paging.update { paging in
                    paging.loadingOlder = false
                    paging.olderFailed = page == nil
                    paging.hasOlder = hasOlder
                }
            }
        }
    }

    /// Puts listed conversations in the index, unless this device saw something newer.
    private func addConversations(_ listed: [ChatConversationDTO]) async throws {
        if listed.isEmpty { return }
        guard let me = try await myId() else { return }
        index.update { entries in
            let known = entries
            for conversation in listed {
                let last = conversation.lastMessage
                let at = parseInstant(last.createdAt)
                let saved = known[conversation.friendId]
                if let saved, saved.at > at { continue }
                entries[conversation.friendId] = ChatIndexEntry(
                    friendId: conversation.friendId,
                    displayName: conversation.friend.displayName,
                    avatarUrl: conversation.friend.profileImageUrl,
                    isCloudSubscriber: saved?.isCloudSubscriber ?? false,
                    text: last.body,
                    fromMe: last.senderId == me,
                    at: at,
                    imageCount: last.attachmentCount ?? 0,
                    hidden: last.hidden ?? false
                )
            }
        }
        await saveIndex()
    }

    func refreshFeatures() async throws {
        guard let features = try await attempt({ [api] in try await api.features() }) else { return }
        imagesFlag.send(features.contains(Self.chatImages))
    }

    func refreshUnread() async throws {
        guard let summary = try await attempt({ [api] in try await api.chatUnread() }) else { return }
        let counts = (summary.conversations ?? []).map { ($0.friendId, Unread(count: $0.unreadCount, lastAt: parseInstant($0.lastMessageAt))) }
        unread.send(Dictionary(counts, uniquingKeysWith: { _, last in last }))
    }

    func setUnread(_ friendId: String, _ count: Int) {
        unread.update { counts in
            if count <= 0 {
                counts.removeValue(forKey: friendId)
            } else {
                counts[friendId] = Unread(count: count, lastAt: counts[friendId]?.lastAt ?? currentTimeMillis())
            }
        }
    }

    func addUnread(_ friendId: String, _ at: Int64) {
        unread.update { counts in
            counts[friendId] = Unread(count: (counts[friendId]?.count ?? 0) + 1, lastAt: at)
        }
    }

    /// Records the conversation's last message for the Messages list; `user` names a new one.
    func rememberLast(_ friendId: String, user: UserSummary? = nil, latest: ChatMessage? = nil) {
        let last = latest ?? existingHolder(friendId)?.value.messages.last
        let friends = friendList.value
        index.update { entries in
            let known = entries[friendId]
            guard let last else {
                // Nothing to show (yet); still keep the name current.
                if var known, let user {
                    known.displayName = user.displayName
                    known.avatarUrl = user.avatarUrl
                    entries[friendId] = known
                }
                return
            }
            if latest == nil, let known, known.at > last.createdAt { return }
            let who = user
                ?? friends.first(where: { $0.user.id == friendId })?.user
                ?? known.map { UserSummary(id: friendId, displayName: $0.displayName, avatarUrl: $0.avatarUrl, isCloudSubscriber: $0.isCloudSubscriber) }
            guard let who else { return }
            entries[friendId] = ChatIndexEntry(
                friendId: friendId,
                displayName: who.displayName,
                avatarUrl: who.avatarUrl,
                isCloudSubscriber: who.isCloudSubscriber,
                text: last.text,
                fromMe: last.fromMe,
                at: last.createdAt,
                imageCount: last.images.count,
                hidden: last.hidden
            )
        }
        tasks.launch { [self] in await saveIndex() }
    }

    private func saveIndex() async {
        let newest = Array(index.value.values.sorted { $0.at > $1.at }.prefix(Self.indexSize))
        await offline.write(.account, key: Self.indexKey, value: newest)
    }

    /// Kotlin replaces the index and hosts with the saved copies. Restoring runs a moment after
    /// sign-in here, so what this session already recorded wins over the saved copy.
    func restoreIndex() async {
        if let saved = await offline.read(.account, key: Self.indexKey, as: [ChatIndexEntry].self) {
            let restored = Dictionary(saved.map { ($0.friendId, $0) }, uniquingKeysWith: { _, last in last })
            index.update { entries in entries.merge(restored) { current, _ in current } }
        }
        if let saved = await offline.read(.account, key: Self.trustedHostsKey, as: [String].self) {
            trustedHosts.update { $0.formUnion(saved) }
        }
    }
}
