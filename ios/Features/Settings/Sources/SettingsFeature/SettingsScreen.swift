import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// The Settings tab root. Keep this initializer's signature: `ios/App` calls it.
public struct SettingsScreen: View {
    @State private var model: SettingsViewModel

    public init(dependencies: HydraDependencies) {
        _model = State(initialValue: SettingsViewModel(dependencies: dependencies))
    }

    public var body: some View {
        SettingsContent(state: model.state, onSignOut: { await model.signOut() })
            .task { await model.start() }
    }
}

struct SettingsContent: View {
    let state: SettingsUiState
    let onSignOut: () async -> Void

    @Environment(\.navigate) private var navigate
    @State private var showSignOutDialog = false

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .success(success):
                list(success)
            }
        }
        .background(HydraColors.background)
        .navigationTitle("Settings")
        .alert("Are you sure?", isPresented: $showSignOutDialog) {
            Button("Cancel", role: .cancel) {}
            Button("Sign out", role: .destructive) { Task { await onSignOut() } }
        } message: {
            Text("Your library is linked with your current account. When signing out, your library will not be visible anymore, and no progress will be saved. Continue with sign out?")
        }
    }

    private func list(_ state: SettingsSuccess) -> some View {
        List {
            if state.signedIn {
                Section {
                    AccountCard(state: state)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(accountBackground(state))
                    CloudCard(settings: state.settings)
                        .settingsRowBackground()
                }
            }
            Section {
                ForEach(SettingsSection.allCases.filter { state.signedIn || !$0.needsAccount }, id: \.self) { section in
                    SettingsLinkRow(icon: section.icon, title: section.title, value: AppRoute.settingsSection(section))
                }
                .settingsRowBackground()
            }
            Section {
                Button(role: .destructive) {
                    showSignOutDialog = true
                } label: {
                    Label("Sign out", hydraIcon: .logOut)
                        .font(HydraFont.labelLarge)
                        .foregroundStyle(HydraColors.errorText)
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .settingsRowBackground()
            }
        }
        .settingsListStyle()
        .scrollToTopOnTabReselect()
    }

    /// The profile banner behind the account card, under a scrim so the name stays readable.
    @ViewBuilder
    private func accountBackground(_ state: SettingsSuccess) -> some View {
        if let banner = state.bannerUrl {
            ZStack {
                RemoteImage(banner).clipped()
                LinearGradient(
                    stops: [
                        .init(color: HydraColors.surfaceLow, location: 0),
                        .init(color: HydraColors.surfaceLow.opacity(0.85), location: 0.45),
                        .init(color: HydraColors.surfaceLow.opacity(0.35), location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing
                )
            }
        } else {
            HydraColors.surfaceLow
        }
    }
}

/// Android's `AccountCard`: avatar, name, handle, and a way into your profile.
private struct AccountCard: View {
    let state: SettingsSuccess
    @Environment(\.navigate) private var navigate

    var body: some View {
        let me = state.me
        Button {
            navigate(.profile(
                userId: me.id, displayName: me.displayName, avatarURL: me.avatarUrl.flatMap(URL.init(string:)),
                isCloudSubscriber: me.isCloudSubscriber
            ))
        } label: {
            HStack(spacing: 16) {
                UserAvatar(user: me, size: 48, shared: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(me.displayName).font(HydraFont.titleMedium).foregroundStyle(HydraColors.muted).lineLimit(1)
                    Text(state.settings.username.map { "@\($0)" } ?? "View profile")
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(state.bannerUrl != nil ? HydraColors.body : HydraColors.secondary)
                }
                Spacer(minLength: 8)
                HydraIconImage(.chevronRight, size: 14, relativeTo: .footnote)
                    .foregroundStyle(HydraColors.body)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Android's `CloudCard`: where Hydra Cloud stands, and a way into Cloud saves.
private struct CloudCard: View {
    let settings: UserSettings
    @Environment(\.navigate) private var navigate

    var body: some View {
        Button { navigate(.cloudSaves) } label: {
            HStack(spacing: 16) {
                HydraIconImage(.hydraLogo, size: 20)
                    .foregroundStyle(HydraColors.body)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hydra Cloud").font(HydraFont.bodyLarge.weight(.semibold)).foregroundStyle(HydraColors.muted)
                    Text(CloudSummary.subtitle(settings.cloud)).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
                Spacer(minLength: 8)
                HydraIconImage(.chevronRight, size: 14, relativeTo: .footnote)
                    .foregroundStyle(HydraColors.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

#Preview("Signed in") {
    NavigationStack {
        SettingsContent(state: .success(.preview), onSignOut: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Signed out") {
    var state = SettingsSuccess.preview
    state.signedIn = false
    return NavigationStack {
        SettingsContent(state: .success(state), onSignOut: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Loading") {
    NavigationStack { SettingsContent(state: .loading, onSignOut: {}) }.preferredColorScheme(.dark)
}

extension SettingsSuccess {
    static var preview: SettingsSuccess {
        SettingsSuccess(
            me: UserSummary(id: "me", displayName: "Player One", avatarUrl: nil, isCloudSubscriber: true),
            settings: UserSettings(
                profileVisibility: .public, appVersion: "1.0.0",
                cloud: CloudSubscription(expiresAt: 1_800_000_000_000, active: true, renewing: true),
                souvenirsVisibility: .friendsOnly, screenshotsVisibility: .public, screenshotCommentsPolicy: .everyone,
                username: "player.one", email: "player@example.com"
            ),
            signedIn: true, screenshotsEnabled: true
        )
    }
}
