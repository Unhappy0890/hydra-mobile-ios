import Foundation
import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// Everyone on someone's friend list, searchable by name, with a friend request to whoever you
/// don't know yet.
public struct ProfileFriendsScreen: View {
    @State private var model: ProfileFriendsViewModel

    public init(userId: String, displayName: String, total: Int, dependencies: HydraDependencies) {
        #if DEBUG
        let dependencies = ProfileDebug.scenario(userId: userId, dependencies: dependencies).dependencies
        #endif
        _model = State(initialValue: ProfileFriendsViewModel(
            userId: userId, displayName: displayName, total: total, profile: dependencies.profile, friends: dependencies.friends
        ))
    }

    public var body: some View {
        ProfileFriendsContent(model: model)
            .task { await model.start() }
    }
}

struct ProfileFriendsContent: View {
    let model: ProfileFriendsViewModel
    @State private var query = ""
    @Environment(\.navigate) private var navigate
    @Environment(\.account) private var account
    @Environment(\.toast) private var toast

    var body: some View {
        let state = model.state
        let shown = state.friends.matching(query)
        let unaddable = model.unaddable
        List {
            ForEach(shown, id: \.user.id) { (friend: Friend) in
                ProfileFriendRow(
                    friend: friend,
                    onClick: { open(friend.user) },
                    onAdd: addAction(friend, unaddable: unaddable)
                )
                .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            footer(state: state, empty: shown.isEmpty)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 16, for: .scrollContent)
        .background(HydraColors.background)
        .animation(nil, value: query)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: String(localized: "Search \(state.total) friends", bundle: #bundle)
        )
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle(String(localized: "Friends", bundle: #bundle))
        .navigationSubtitle("\(model.ownerName) · \(state.total)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onChange(of: model.events.count, initial: true) {
            for event in model.takeEvents() {
                toast(Toast(event.message, style: event == .requestSent ? .success : .failure))
            }
        }
    }

    @ViewBuilder
    private func footer(state: ProfileFriendsUiState, empty: Bool) -> some View {
        if state.loading {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity)
                .padding(24)
        } else if state.failed {
            Button { model.load() } label: { Label(String(localized: "Retry", bundle: #bundle), hydraIcon: .sync) }
                .hydraButton(.outline, size: .regular)
                .frame(maxWidth: .infinity)
                .padding(16)
        } else if empty {
            EmptyState(icon: .friends, title: query.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "No friends to show", bundle: #bundle) : String(localized: "No friends match your search", bundle: #bundle), message: "")
        }
    }

    /// Adding shows once your lists are in, for anyone you can still send a request to.
    private func addAction(_ friend: Friend, unaddable: Set<String>?) -> (@MainActor () -> Void)? {
        guard account.signedIn, unaddable?.contains(friend.user.id) == false else { return nil }
        let model = model
        return { model.sendRequest(friend) }
    }

    private func open(_ user: UserSummary) {
        navigate(.profile(
            userId: user.id,
            displayName: user.displayName,
            avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
            isCloudSubscriber: user.isCloudSubscriber
        ))
    }
}

/// A friend: their banner behind the row when they have one, their avatar, name and game.
private struct ProfileFriendRow: View {
    let friend: Friend
    let onClick: @MainActor () -> Void
    let onAdd: (@MainActor () -> Void)?

    var body: some View {
        let onBanner = friend.bannerUrl != nil
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        HStack(spacing: 0) {
            Button(action: onClick) {
                HStack(spacing: 16) {
                    UserAvatar(user: friend.user, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(friend.user.displayName)
                            .font(HydraFont.bodyLarge.weight(.semibold))
                            .foregroundStyle(onBanner ? Color.white : HydraColors.muted)
                            .lineLimit(1)
                        if let current = friend.currentGame {
                            HStack(spacing: 6) {
                                RemoteImage(current.iconUrl ?? current.game.coverUrl, alignment: .top)
                                    .frame(width: 16, height: 16)
                                    .clipShape(.rect(cornerRadius: 3))
                                Text(current.game.title)
                                    .font(HydraFont.bodySmall.weight(.medium))
                                    .foregroundStyle(HydraColors.body)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 8)
                .padding(.trailing, onAdd == nil ? 16 : 0)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if let onAdd {
                Button(action: onAdd) { Label(String(localized: "Add \(friend.user.displayName) as a friend", bundle: #bundle), hydraIcon: .userPlus) }
                    .labelStyle(.iconOnly)
                    .hydraIconButton(.plain, tint: onBanner ? Color.white.opacity(0.88) : HydraColors.secondary)
                    .frame(width: 48, height: 48)
            }
        }
        .frame(height: 72)
        .background {
            if let banner = friend.bannerUrl {
                RemoteImage(banner)
                    .overlay(
                        LinearGradient(
                            stops: [
                                .init(color: HydraColors.surfaceLowest.opacity(0.78), location: 0),
                                .init(color: HydraColors.surfaceLowest.opacity(0.45), location: 0.55),
                                .init(color: HydraColors.surfaceLowest.opacity(0.4), location: 1),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            }
        }
        .clipShape(shape)
        .contentShape(shape)
    }
}

#Preview("Friends of Ana") {
    let dependencies = HydraDependencies.fake()
    NavigationStack {
        ProfileFriendsScreen(userId: FakeData.ana.id, displayName: "Ana", total: 3, dependencies: dependencies)
    }
    .preferredColorScheme(.dark)
}
