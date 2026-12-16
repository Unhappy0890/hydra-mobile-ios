import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct NotificationsScreen: View {
    @State private var model: NotificationsViewModel

    public init(dependencies: HydraDependencies) {
        _model = State(initialValue: NotificationsViewModel(
            notifications: dependencies.notifications,
            friends: dependencies.friends
        ))
    }

    public var body: some View {
        NotificationsContent(model: model)
            .task { await model.start() }
    }
}

struct NotificationsContent: View {
    let model: NotificationsViewModel
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @State private var confirmClear = false

    var body: some View {
        let state = model.uiState
        content(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background)
            .safeAreaInset(edge: .top, spacing: 0) {
                HydraTabRow(
                    tabs: [
                        HydraTab("All"),
                        HydraTab("Unread", count: state.unreadCount > 0 ? state.unreadCount : nil),
                    ],
                    selectedIndex: state.unreadOnly ? 1 : 0,
                    onSelect: { model.setUnreadOnly($0 == 1) }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if state.hasUnread || state.unreadCount > 0 {
                        Button { model.markAllRead() } label: {
                            Label { Text("Mark all as read") } icon: { HydraIconImage(.checkCircle, size: 22) }
                        }
                        .labelStyle(.iconOnly)
                    }
                    if !state.notifications.isEmpty {
                        Menu {
                            Button(role: .destructive) { confirmClear = true } label: {
                                Label("Clear all", systemImage: HydraIcon.trash.systemName ?? "trash")
                            }
                        } label: {
                            Label { Text("More options") } icon: { HydraIconImage(.moreVertical, size: 22) }
                        }
                        .labelStyle(.iconOnly)
                    }
                }
            }
            .alert("Clear all notifications?", isPresented: $confirmClear) {
                Button("Cancel", role: .cancel) {}
                Button("Clear all", role: .destructive) { model.clearAll() }
            } message: {
                Text("Every notification will be removed. This can't be undone.")
            }
            .onAppear { model.onEvent = show }
    }

    @ViewBuilder
    private func content(_ state: NotificationsUiState) -> some View {
        if state.notifications.isEmpty && state.loading {
            ProgressView().tint(HydraColors.muted)
        } else if state.notifications.isEmpty && state.failed {
            EmptyState(
                icon: .info,
                title: "Couldn't load notifications",
                message: "Check your connection and try again."
            ) {
                Button("Retry", systemImage: HydraIcon.sync.systemName ?? "arrow.clockwise") { model.reload() }
                    .hydraButton(.outline, size: .regular)
            }
        } else if state.notifications.isEmpty {
            EmptyState(
                icon: .bell,
                title: "You're all caught up",
                message: state.unreadOnly
                    ? "No notifications match this filter."
                    : "Friend requests, badges, review replies and likes show up here."
            )
        } else {
            list(state)
        }
    }

    private func list(_ state: NotificationsUiState) -> some View {
        List {
            ForEach(state.notifications, id: \.id) { notification in
                NotificationRow(
                    notification: notification,
                    requestStatus: state.requestStatus(for: notification),
                    onAnswer: { model.answerRequest(notification, accept: $0) }
                )
                .contentShape(.rect)
                .onTapGesture { openTarget(notification) }
                .accessibilityAddTraits(.isButton)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) { model.delete(notification) } label: {
                        Label("Dismiss", systemImage: HydraIcon.trash.systemName ?? "trash")
                    }
                }
                .contextMenu {
                    Button(role: .destructive) { model.delete(notification) } label: {
                        Label("Dismiss", systemImage: HydraIcon.trash.systemName ?? "trash")
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(notification.isRead ? HydraColors.background : HydraColors.surfaceLow)
            }
            if state.nextSkip != nil {
                footer(state)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(HydraColors.background)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable { await model.pullToRefresh() }
    }

    @ViewBuilder
    private func footer(_ state: NotificationsUiState) -> some View {
        if state.failed {
            HStack {
                Text("Couldn't load more notifications")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Retry") { model.loadMore() }.hydraButton(.text)
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
        } else {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .task(id: state.notifications.count) { model.loadMore() }
        }
    }

    /// Android's `openTarget`: mark it read, then go where it points, if anywhere.
    private func openTarget(_ notification: HydraNotification) {
        model.open(notification)
        if let route = notificationRoute(for: notification) { navigate(route) }
    }

    private func show(_ event: NotificationsEvent) {
        switch event {
        case .actionFailed: toast(Toast("Couldn't do that. Try again.", style: .failure))
        case .refreshFailed: toast(Toast("Couldn't refresh notifications", style: .failure))
        case .allRead: toast(Toast("All notifications marked as read"))
        case .cleared: toast(Toast("Notifications cleared"))
        case .requestAccepted: toast(Toast("Friend request accepted"))
        case .requestRefused: toast(Toast("Friend request refused"))
        }
    }
}

private struct NotificationRow: View {
    let notification: HydraNotification
    let requestStatus: FriendRequestStatus?
    let onAnswer: (_ accept: Bool) -> Void

    var body: some View {
        let unread = !notification.isRead
        HStack(alignment: .top, spacing: 12) {
            NotificationPicture(notification: notification)
            VStack(alignment: .leading, spacing: 4) {
                Text(notificationText(for: notification.kind))
                    .font(unread ? HydraFont.body.weight(.semibold) : HydraFont.body)
                    .foregroundStyle(unread ? HydraColors.muted : HydraColors.body)
                    .lineLimit(3)
                if notification.createdAt > 0 {
                    Text(formatRelativeTime(notification.createdAt))
                        .font(HydraFont.labelSmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                switch requestStatus {
                case nil:
                    EmptyView()
                case .pending:
                    HStack(spacing: 8) {
                        Button("Accept") { onAnswer(true) }.hydraButton(.primary, size: .small)
                        Button("Refuse") { onAnswer(false) }.hydraButton(.outline, size: .small)
                    }
                    .padding(.top, 4)
                case .accepted: requestStatusText("Friend request accepted")
                case .refused: requestStatusText("Friend request refused")
                case .answered: requestStatusText("Friend request already answered")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            if unread { HydraColors.brandTeal.frame(width: 3) }
        }
        .accessibilityElement(children: .contain)
    }

    private func requestStatusText(_ text: String) -> some View {
        Text(text).font(HydraFont.labelMedium).foregroundStyle(HydraColors.secondary)
    }
}

private struct NotificationPicture: View {
    let notification: HydraNotification

    var body: some View {
        if let user = notification.kind.requester {
            UserAvatar(user: user, size: 40)
        } else if let url = notification.pictureUrl {
            RemoteImage(url)
                .frame(width: 40, height: 40)
                .clipShape(.hydraRounded(HydraRadius.medium))
        } else {
            HydraIconImage(notification.kind.icon, size: 20)
                .foregroundStyle(HydraColors.body)
                .frame(width: 40, height: 40)
                .background(HydraColors.surfaceHigh, in: .hydraRounded(HydraRadius.medium))
        }
    }
}

extension NotificationKind {
    /// The person a friend-request notification is about; their avatar is its picture.
    var requester: UserSummary? {
        switch self {
        case let .friendRequestReceived(user), let .friendRequestAccepted(user): user
        default: nil
        }
    }

    var icon: HydraIcon {
        switch self {
        case .friendRequestReceived, .friendRequestAccepted: .userPlus
        case .badgeReceived: .trophy
        case .reviewUpvoted, .replyUpvoted, .screenshotCommentUpvoted: .thumbsUp
        case .reviewReplied, .screenshotCommented: .message
        case .souvenirLiked, .screenshotLiked: .heart
        case .cloudGiftReceived: .hydraLogo
        case .retroAchievementsSyncFailed, .retroAchievementsCredentialsInvalid: .alertTriangle
        case .retroAchievementsCredentialsRestored: .checkCircle
        case .other: .bell
        }
    }
}

#Preview("Inbox") {
    NavigationStack { NotificationsScreen(dependencies: .fake()) }
        .preferredColorScheme(.dark)
}

#Preview("Empty") {
    NavigationStack {
        NotificationsContent(model: NotificationsViewModel(
            notifications: FakeNotificationsRepository(notifications: []),
            friends: FakeFriendsRepository()
        ))
        .task { }
    }
    .preferredColorScheme(.dark)
}
