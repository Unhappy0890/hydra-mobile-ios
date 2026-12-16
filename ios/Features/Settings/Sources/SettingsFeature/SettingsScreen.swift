import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// `-HydraOpen` states (Debug, with `-HydraFakes YES`):
// - `settings.signOut`: the sign-out confirmation on the tab root (`-HydraRoute tab.settings`).
// - `settings.accountPage`: Account page asks for the "Update email" page; the fake session has
//   no URL, so this shows the failure toast (`-HydraRoute settings.account`).
// - `settings.loading`: the settings never arrive, so the root and pages keep their spinner.
// - `settings.blockedLoading`, `settings.blockedFailed`, `settings.blockedEmpty`: the blocked
//   list (`-HydraRoute blockedUsers`) loading, failed, or empty.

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

    @State private var showSignOutDialog = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        #if DEBUG
        .task {
            guard DebugOpen.take("settings.signOut") else { return }
            // Once the tab is on screen: an alert asked for during the launch tab switch is dropped.
            try? await Task.sleep(for: .milliseconds(600))
            showSignOutDialog = true
        }
        #endif
    }

    private func list(_ state: SettingsSuccess) -> some View {
        let sections = SettingsSection.allCases.filter { state.signedIn || !$0.needsAccount }
        // The first row, for the tab reselect to scroll back to.
        let top: AnyHashable = state.signedIn ? AnyHashable(Self.accountRowId) : AnyHashable(sections[0])
        return ScrollViewReader { proxy in
            List {
                if state.signedIn {
                    Section {
                        AccountRow(state: state)
                            .id(Self.accountRowId)
                            .listRowBackground(accountBackground(state))
                        CloudRow(settings: state.settings)
                            .settingsRowBackground()
                    }
                }
                Section {
                    ForEach(sections, id: \.self) { section in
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
            // `scrollToTopOnTabReselect()` moves a ScrollView's position, which a List ignores.
            .onTabReselect {
                withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                    proxy.scrollTo(top, anchor: .top)
                }
            }
        }
    }

    private static let accountRowId = "settings.account"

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

/// Android's `AccountCard`: avatar, name, handle, and a way into your profile. The system draws
/// the chevron, as on the section rows below it.
private struct AccountRow: View {
    let state: SettingsSuccess
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let me = state.me
        NavigationLink(value: AppRoute.profile(
            userId: me.id, displayName: me.displayName, avatarURL: me.avatarUrl.flatMap(URL.init(string:)),
            isCloudSubscriber: me.isCloudSubscriber
        )) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 16))
            layout {
                UserAvatar(user: me, size: 48, shared: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(me.displayName)
                        .font(HydraFont.titleMedium)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    Text(state.settings.username.map { "@\($0)" } ?? "View profile")
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(state.bannerUrl != nil ? HydraColors.body : HydraColors.secondary)
                }
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Android's `CloudCard`: where Hydra Cloud stands, and a way into Cloud saves.
private struct CloudRow: View {
    let settings: UserSettings

    var body: some View {
        NavigationLink(value: AppRoute.cloudSaves) {
            HStack(spacing: 16) {
                HydraIconImage(.hydraLogo, size: 20)
                    .foregroundStyle(HydraColors.body)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hydra Cloud").font(HydraFont.bodyLarge.weight(.semibold)).foregroundStyle(HydraColors.muted)
                    Text(CloudSummary.subtitle(settings.cloud)).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
        }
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
