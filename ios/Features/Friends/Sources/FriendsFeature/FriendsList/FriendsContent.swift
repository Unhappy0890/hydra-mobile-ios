import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private enum FriendsSheet: Identifiable, Equatable {
    case requests, addFriend, picker
    case actions(friendId: String)

    var id: String {
        switch self {
        case .requests: "requests"
        case .addFriend: "addFriend"
        case .picker: "picker"
        case let .actions(friendId): "actions-\(friendId)"
        }
    }
}

/// The Friends tab: requests and add friend up top, then Recent conversations, then friends by
/// presence. Debug states (`-HydraOpen`): friends.requests, addFriend, picker, actions, undo, block.
/// Port of Android's `FriendsContent` and `FriendsList`.
struct FriendsContent: View {
    let model: FriendsViewModel
    let recent: FriendsRecentModel

    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast

    @State private var sheet: FriendsSheet?
    /// Runs once the sheet is gone, so a push or an alert doesn't compete with its dismissal.
    @State private var afterSheet: (@MainActor () -> Void)?
    @State private var confirmation: FriendConfirmation?
    @State private var recentExpanded = true
    @State private var onlineExpanded = true
    @State private var offlineExpanded = true

    var body: some View {
        let success = account.signedIn ? model.state.success : nil
        let allFriends = success.map { $0.online + $0.offline } ?? []
        Group {
            if !account.signedIn {
                // Friends, requests and friend codes all need a Hydra account.
                SignInPrompt(
                    icon: .friends,
                    title: "Sign in to add friends",
                    message: "See what your friends are playing and share your friend code."
                )
            } else if let success {
                FriendsList(
                    model: model,
                    recent: recent,
                    state: success,
                    expansion: ListExpansion(recent: $recentExpanded, online: $onlineExpanded, offline: $offlineExpanded),
                    onProfileClick: openProfile,
                    onMoreClick: { sheet = .actions(friendId: $0) },
                    onMessageClick: openConversation,
                    onRequestsClick: { sheet = .requests },
                    onAddFriendClick: { sheet = .addFriend }
                )
                .searchable(text: query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search friends")
                .refreshable { await model.refresh() }
            } else {
                ProgressView()
                    .tint(HydraColors.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(HydraColors.background)
        .navigationTitle("Friends")
        .toolbar {
            if let success {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sheet = .picker } label: {
                        Label("New conversation", hydraIcon: .pencil)
                    }
                    .disabled(allFriends.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { openProfile(success.me) } label: {
                        UserAvatar(user: success.me, size: 30, cornerRadius: 15, shared: true)
                    }
                    .accessibilityLabel("Your profile")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .sheet(item: $sheet, onDismiss: runAfterSheet) { sheet in
            sheetContent(sheet, success: success, allFriends: allFriends)
        }
        .alert(
            confirmation?.title ?? "",
            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
            presenting: confirmation
        ) { confirmation in
            Button(confirmation.confirmLabel, role: .destructive) {
                switch confirmation.type {
                case .undoFriendship: model.undoFriendship(confirmation.user.id)
                case .block: model.blockUser(confirmation.user.id)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { confirmation in
            Text(confirmation.message)
        }
        .onChange(of: account.signedIn) { _, signedIn in
            if !signedIn { sheet = nil }
        }
        .task {
            for await event in model.events { toast(event.toast) }
        }
        #if DEBUG
        .task { await openDebugState() }
        #endif
    }

    #if DEBUG
    /// `-HydraOpen friends.<requests|addFriend|picker|actions|undo|block>`, once the list has loaded.
    private func openDebugState() async {
        guard let name = UserDefaults.standard.string(forKey: "HydraOpen"), name.hasPrefix("friends.") else { return }
        for _ in 0..<100 where model.state.success == nil { try? await Task.sleep(for: .milliseconds(50)) }
        guard let success = model.state.success, let friend = (success.online + success.offline).first else { return }
        switch name {
        case "friends.requests": sheet = .requests
        case "friends.addFriend": sheet = .addFriend
        case "friends.picker": sheet = .picker
        case "friends.actions": sheet = .actions(friendId: friend.user.id)
        case "friends.undo": confirmation = FriendConfirmation(type: .undoFriendship, user: friend.user)
        case "friends.block": confirmation = FriendConfirmation(type: .block, user: friend.user)
        default: break
        }
    }
    #endif

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: FriendsSheet, success: FriendsSuccess?, allFriends: [Friend]) -> some View {
        switch sheet {
        case .requests:
            if let success {
                RequestsSheet(
                    state: success,
                    onProfileClick: { user in later { openProfile(user) } },
                    onAccept: model.acceptRequest,
                    onRefuse: model.refuseRequest,
                    onCancel: model.cancelRequest
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        case .picker:
            FriendPickerSheet(friends: allFriends) { friend in later { openConversation(friend.user) } }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        case let .actions(friendId):
            if let friend = allFriends.first(where: { $0.user.id == friendId }) {
                FriendActionsSheet(
                    friend: friend,
                    onViewProfile: { later { openProfile(friend.user) } },
                    onSendMessage: { later { openConversation(friend.user) } },
                    onOpenGame: { gameId in later { navigate(.game(gameId: gameId)) } },
                    onUndoFriendship: { later { confirmation = FriendConfirmation(type: .undoFriendship, user: friend.user) } },
                    onBlock: { later { confirmation = FriendConfirmation(type: .block, user: friend.user) } }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            } else {
                // The friend is gone (removed elsewhere): close.
                Color.clear.onAppear { self.sheet = nil }
            }
        case .addFriend:
            if let success {
                AddFriendSheet(
                    state: model.addFriendState,
                    myFriendCode: success.myFriendCode,
                    onCodeChange: model.onFriendCodeChange,
                    onLookUp: model.lookUpFriendCode,
                    onPaste: {
                        if let text = UIPasteboard.general.string,
                           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            model.onFriendCodeChange(text)
                        }
                    },
                    onSendRequest: model.sendFriendRequest,
                    onSeeProfile: { user in later { openProfile(user) } },
                    onCopyCode: {
                        UIPasteboard.general.string = success.myFriendCode
                        toast(Toast("Friend code copied"))
                    }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .onDisappear { model.resetAddFriend() }
            }
        }
    }

    /// Closes the sheet, then runs `action`.
    private func later(_ action: @escaping @MainActor () -> Void) {
        afterSheet = action
        sheet = nil
    }

    private func runAfterSheet() {
        let action = afterSheet
        afterSheet = nil
        action?()
    }

    // MARK: Navigation

    private var query: Binding<String> {
        Binding(get: { model.query }, set: { model.onQueryChange($0) })
    }

    private func openProfile(_ user: UserSummary) {
        navigate(.profile(
            userId: user.id,
            displayName: user.displayName,
            avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
            isCloudSubscriber: user.isCloudSubscriber
        ))
    }

    private func openConversation(_ user: UserSummary) {
        navigate(.conversation(
            friendId: user.id,
            displayName: user.displayName,
            avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
            isCloudSubscriber: user.isCloudSubscriber
        ))
    }
}

extension FriendsEvent {
    /// The toast Android's snackbar shows for each.
    var toast: Toast {
        switch self {
        case .accepted: Toast("Friend request accepted", style: .success)
        case .refused: Toast("Friend request refused", style: .success)
        case .cancelled: Toast("Request cancelled", style: .success)
        case .removed: Toast("Friend removed", style: .success)
        case .blocked: Toast("User blocked successfully", style: .success)
        case .failed: Toast("That didn't go through. Try again.", style: .failure)
        case .offline: Toast("You're offline. Try again once you're connected.", style: .failure)
        }
    }
}

private struct ListExpansion {
    var recent: Binding<Bool>
    var online: Binding<Bool>
    var offline: Binding<Bool>
}

private struct FriendsList: View {
    let model: FriendsViewModel
    let recent: FriendsRecentModel
    let state: FriendsSuccess
    let expansion: ListExpansion
    let onProfileClick: (UserSummary) -> Void
    let onMoreClick: (String) -> Void
    let onMessageClick: (UserSummary) -> Void
    let onRequestsClick: () -> Void
    let onAddFriendClick: () -> Void

    @Environment(\.navigate) private var navigate

    var body: some View {
        let needle = model.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let conversations = recent.conversations ?? []
        let shownRecent = needle.isEmpty
            ? conversations
            : conversations.filter { $0.conversation.friend.displayName.localizedCaseInsensitiveContains(needle) }
        let shownOfficial = recent.official.flatMap { needle.isEmpty || "Hydra".localizedCaseInsensitiveContains(needle) ? $0 : nil }
        let chatting = Set(conversations.map(\.conversation.friend.id))
        let online = state.online.filter { !chatting.contains($0.user.id) }
        let offline = state.offline.filter { !chatting.contains($0.user.id) }
        let hasRecent = !shownRecent.isEmpty || shownOfficial != nil
        let paging = recent.paging
        let stillLoading = paging.loadingOlder
            || (!paging.firstPageLoaded && !paging.firstPageFailed)
            || (!needle.isEmpty && paging.hasOlder && !paging.olderFailed)
        let autoLoad = expansion.recent.wrappedValue && paging.firstPageLoaded && !paging.olderFailed

        ScrollView {
            LazyVStack(spacing: 0) {
                if !state.isFiltering {
                    RequestsBar(pending: state.received.count, onRequestsClick: onRequestsClick, onAddFriendClick: onAddFriendClick)
                }

                if !hasRecent && online.isEmpty && offline.isEmpty && !stillLoading {
                    emptyState
                }

                if hasRecent {
                    ExpandableSectionHeader(
                        "Recent",
                        isExpanded: expansion.recent.wrappedValue,
                        onToggle: { toggle(expansion.recent) }
                    )
                    if expansion.recent.wrappedValue {
                        if let shownOfficial {
                            RecentOfficialRow(
                                official: shownOfficial,
                                time: recentListTime(shownOfficial.last.createdAt),
                                onClick: { navigate(.officialChat) }
                            )
                        }
                        ForEach(shownRecent) { item in
                            RecentConversationRow(item: item) { onMessageClick(item.conversation.friend) }
                        }
                    }
                }
                recentEnd(paging: paging, autoLoad: autoLoad, rowCount: conversations.count)

                if !online.isEmpty {
                    ExpandableSectionHeader(
                        "Online",
                        isExpanded: expansion.online.wrappedValue,
                        onToggle: { toggle(expansion.online) },
                        leading: { StatusDot(HydraColors.success) },
                        badge: { SectionCount(count: online.count) }
                    )
                    if expansion.online.wrappedValue { friendRows(online) }
                }

                if !offline.isEmpty {
                    ExpandableSectionHeader(
                        "Offline",
                        isExpanded: expansion.offline.wrappedValue,
                        onToggle: { toggle(expansion.offline) },
                        leading: { StatusDot(HydraColors.offline) },
                        badge: { SectionCount(count: offline.count) }
                    )
                    if expansion.offline.wrappedValue { friendRows(offline) }
                }
            }
            .padding(.bottom, 16)
        }
        .scrollToTopOnTabReselect()
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    private func toggle(_ binding: Binding<Bool>) {
        withAnimation(HydraMotion.standard) { binding.wrappedValue.toggle() }
    }

    private func friendRows(_ friends: [Friend]) -> some View {
        ForEach(friends, id: \.user.id) { friend in
            FriendRow(
                friend: friend,
                onClick: { onProfileClick(friend.user) },
                onMoreClick: { onMoreClick(friend.user.id) },
                onMessageClick: { onMessageClick(friend.user) }
            )
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if state.isFiltering {
            EmptyState(icon: .search, title: "No friends found", message: "Try a different name.")
        } else if !state.hasRequests {
            EmptyState(
                icon: .friends,
                title: "No friends yet",
                message: "You haven't added any friends yet. Share your friend code to get started."
            ) {
                Button(action: onAddFriendClick) {
                    Label("Add friend", hydraIcon: .userPlus)
                }
                .hydraButton(.primary)
            }
        }
    }

    /// The end of Recent: loads the next page when it scrolls into view, and says when that fails.
    @ViewBuilder
    private func recentEnd(paging: ConversationPaging, autoLoad: Bool, rowCount: Int) -> some View {
        Group {
            if paging.loadingOlder {
                RecentOlderLoading()
            } else if paging.olderFailed {
                RecentOlderFailed(onRetry: recent.loadMore)
            } else if paging.firstPageFailed {
                RecentOlderFailed(message: "Couldn't load conversations", onRetry: recent.loadMore)
            } else {
                Color.clear.frame(height: 1)
            }
        }
        // Runs when the end appears and again for each page that arrives while it's still on screen.
        .task(id: LoadMoreTrigger(rowCount: rowCount, autoLoad: autoLoad)) {
            if autoLoad && rowCount > 0 { recent.loadMore() }
        }
    }
}

private struct LoadMoreTrigger: Hashable {
    var rowCount: Int
    var autoLoad: Bool
}
