import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// Requests and Add friend, side by side under the search field.
struct RequestsBar: View {
    let pending: Int
    let onRequestsClick: () -> Void
    let onAddFriendClick: () -> Void
    /// Android's 52 dp, grown with Dynamic Type.
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 52

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        HStack(spacing: 0) {
            Button(action: onRequestsClick) {
                HStack(spacing: 10) {
                    HydraIconImage(.userPlus, size: 20)
                        .foregroundStyle(HydraColors.body)
                    Text("Requests")
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                    if pending > 0 {
                        CountBadge(min(pending, CountBadge.max), fill: HydraColors.muted, ink: HydraColors.background)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14)
                .padding(.trailing, 8)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(pending > 0 ? "Requests, \(pending)" : "Requests")
            HydraVerticalDivider().frame(height: 24)
            Button(action: onAddFriendClick) {
                HStack(spacing: 6) {
                    HydraIconImage(.plus, size: 16)
                        .foregroundStyle(HydraColors.body)
                    Text("Add friend")
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.body)
                }
                .padding(.leading, 14)
                .padding(.trailing, 18)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .frame(height: height)
        .background(HydraColors.surfaceLow, in: shape)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}

/// Pending requests, received first. Port of Android's `RequestsSheet`.
struct RequestsSheet: View {
    let state: FriendsSuccess
    let onProfileClick: (UserSummary) -> Void
    let onAccept: (String) -> Void
    let onRefuse: (String) -> Void
    let onCancel: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Requests")
                .font(HydraFont.titleLarge)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 8)
            if !state.hasRequests {
                Text("No pending requests")
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(state.received, id: \.id) { request in
                        ReceivedRequestRow(
                            request: request,
                            onProfileClick: { onProfileClick(request.user) },
                            onAccept: { onAccept(request.id) },
                            onRefuse: { onRefuse(request.id) }
                        )
                    }
                    ForEach(state.sent, id: \.id) { request in
                        SentRequestRow(
                            request: request,
                            onProfileClick: { onProfileClick(request.user) },
                            onCancel: { onCancel(request.id) }
                        )
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// Who to start a conversation with. Port of Android's `FriendPickerSheet`.
struct FriendPickerSheet: View {
    let friends: [Friend]
    let onPick: (Friend) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("New conversation")
                .font(HydraFont.titleLarge)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 8)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(friends, id: \.user.id) { friend in
                        Button { onPick(friend) } label: {
                            HStack(spacing: 16) {
                                UserAvatar(user: friend.user, size: 40, presence: friend.presence)
                                VStack(alignment: .leading, spacing: 2) {
                                    FriendName(name: friend.user.displayName)
                                    FriendStatus(friend: friend)
                                }
                                Spacer(minLength: 0)
                                HydraIconImage(.message, size: 20)
                                    .foregroundStyle(HydraColors.secondary)
                            }
                            .padding(.horizontal, 24)
                            .frame(minHeight: 64)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Message \(friend.user.displayName)")
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
