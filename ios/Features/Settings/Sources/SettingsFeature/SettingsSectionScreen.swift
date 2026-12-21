import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// One Settings page. Keep this initializer's signature: `ios/App` calls it.
public struct SettingsSectionScreen: View {
    let section: SettingsSection
    @State private var model: SettingsViewModel

    public init(section: SettingsSection, dependencies: HydraDependencies) {
        self.section = section
        _model = State(initialValue: SettingsViewModel(dependencies: dependencies))
    }

    public var body: some View {
        SettingsSectionContent(section: section, model: model)
            .task { await model.start() }
    }
}

struct SettingsSectionContent: View {
    let section: SettingsSection
    let model: SettingsViewModel

    @Environment(\.toast) private var toast
    @Environment(\.dismiss) private var dismiss
    @Environment(\.signInPresenter) private var presenter
    @Environment(\.openURL) private var openURL
    @Environment(\.openAppSettings) private var openAppSettings

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .success(state):
                if section.needsAccount && !state.signedIn {
                    // Signed out while on an account page (deleting the account, say): leave it.
                    Color.clear.onAppear { dismiss() }
                } else {
                    list(state)
                }
            }
        }
        .background(HydraColors.background)
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for await event in model.events() {
                toast(Toast(event.message, style: event == .accountPageFailed || event == .saved(false) ? .failure : .info))
            }
        }
    }

    private func list(_ state: SettingsSuccess) -> some View {
        List {
            switch section {
            case .account: accountSections(state)
            case .privacy: privacySections(state)
            case .content: contentSections(state)
            case .classics: classicsSections(state)
            case .app: appSections(state)
            }
        }
        .settingsListStyle()
    }

    // MARK: Account

    @ViewBuilder
    private func accountSections(_ state: SettingsSuccess) -> some View {
        Section {
            SettingsActionRow(icon: .mail, title: "Update email", subtitle: state.settings.email ?? "You have not set an email yet") {
                openAccountPage(.email)
            }
            SettingsActionRow(icon: .key, title: "Update password") { openAccountPage(.password) }
            SettingsActionRow(icon: .trash, title: "Delete account", subtitle: "Permanently erase your account", destructive: true) {
                openAccountPage(.delete)
            }
        }
        .settingsRowBackground()
        #if DEBUG
        .task { if DebugOpen.take("settings.accountPage") { openAccountPage(.email) } }
        #endif
    }

    private func openAccountPage(_ page: AccountPage) {
        Task { await model.openAccountPage(page, using: presenter) }
    }

    // MARK: Privacy

    @ViewBuilder
    private func privacySections(_ state: SettingsSuccess) -> some View {
        let settings = state.settings
        let visibilityOptions = ProfileVisibility.allCases.map { ($0, $0.label) }
        Section {
            SettingsChoiceRow(
                icon: .globe, title: "Profile visibility", trailingText: settings.profileVisibility.label,
                options: visibilityOptions, current: settings.profileVisibility
            ) { choice in Task { await model.setProfileVisibility(choice) } }
            SettingsChoiceRow(
                icon: .trophy, title: "Souvenirs visibility", trailingText: settings.souvenirsVisibility?.label,
                options: visibilityOptions, current: settings.souvenirsVisibility
            ) { choice in Task { await model.setSouvenirsVisibility(choice) } }
            if let visibility = settings.screenshotsVisibility {
                SettingsChoiceRow(
                    icon: .image, title: "Screenshots visibility", trailingText: visibility.label,
                    options: visibilityOptions, current: visibility
                ) { choice in Task { await model.setScreenshotsVisibility(choice) } }
            }
            if let policy = settings.screenshotCommentsPolicy {
                SettingsChoiceRow(
                    icon: .message, title: "Screenshot comments", trailingText: policy.label,
                    options: CommentsPolicy.allCases.map { ($0, $0.label) }, current: policy
                ) { choice in Task { await model.setScreenshotCommentsPolicy(choice) } }
            }
            SettingsSwitchRow(
                icon: .gift, title: "Accept Hydra Cloud gifts",
                subtitle: "Let other users gift you a Hydra Cloud subscription",
                isOn: Binding(get: { settings.allowCloudGifts }, set: { value in Task { await model.setAllowCloudGifts(value) } })
            )
            SettingsLinkRow(icon: .ban, title: "Blocked users", value: AppRoute.blockedUsers)
        }
        .settingsRowBackground()
    }

    // MARK: Content

    @ViewBuilder
    private func contentSections(_ state: SettingsSuccess) -> some View {
        let display = state.display
        Section {
            SettingsSwitchRow(
                icon: .trophy, title: "Show hidden achievements before unlocking them",
                subtitle: "Shows their names and descriptions without tapping each one",
                isOn: Binding(get: { display.showHiddenAchievementDescriptions }, set: model.setShowHiddenAchievementDescriptions)
            )
            SettingsChoiceRow(
                icon: .play, title: "Autoplay trailers", subtitle: display.autoplayTrailers.label,
                options: TrailerAutoplay.allCases.map { ($0, $0.label) }, current: display.autoplayTrailers,
                onSelect: model.setAutoplayTrailers
            )
            SettingsSwitchRow(
                icon: .eyeOff, title: "Disable mature content alert",
                subtitle: "Skip the warning on adult game pages and souvenirs",
                isOn: Binding(get: { display.disableMatureContentAlert }, set: model.setDisableMatureContentAlert)
            )
            if state.screenshotsEnabled {
                SettingsSwitchRow(
                    icon: .image, title: "Hide community screenshots on game pages",
                    subtitle: "Only your own screenshots show up on game pages",
                    isOn: Binding(get: { display.hideCommunityScreenshots }, set: model.setHideCommunityScreenshots)
                )
            }
        }
        .settingsRowBackground()
    }

    // MARK: Classics

    @ViewBuilder
    private func classicsSections(_ state: SettingsSuccess) -> some View {
        let display = state.display
        Section {
            SettingsSwitchRow(
                icon: .palette, title: "Hide the Hydra Classics bookmark",
                subtitle: "The striped ribbon in the corner of classics game pages",
                isOn: Binding(get: { display.hideClassicsBookmark }, set: model.setHideClassicsBookmark)
            )
            SettingsSwitchRow(
                icon: .image, title: "Show classics pages with Logo + Hero",
                subtitle: "Use the regular game page artwork instead of the cover layout",
                isOn: Binding(get: { display.classicsUseHeroLayout }, set: model.setClassicsUseHeroLayout)
            )
        }
        .settingsRowBackground()
    }

    // MARK: App

    @ViewBuilder
    private func appSections(_ state: SettingsSuccess) -> some View {
        Section {
            SettingsRowLabel(icon: .info, title: "About Hydra", subtitle: "Version \(state.settings.appVersion)")
                .accessibilityElement(children: .combine)
            SettingsSwitchRow(
                icon: .trendingUp, title: "Usage data", subtitle: "Send usage statistics to help improve Hydra",
                isOn: Binding(get: { state.display.usageAnalytics }, set: model.setUsageAnalytics)
            )
            SettingsActionRow(
                icon: .languages,
                title: String(localized: "Language", bundle: #bundle),
                trailingText: appLanguageName(Bundle.main.preferredLocalizations.first ?? "en"),
                trailingIcon: .externalLink
            ) { openAppSettings() }
        }
        .settingsRowBackground()
        Section {
            AppIconGrid(
                current: state.display.appIcon,
                cloudMember: state.settings.cloud?.active == true,
                badges: model.badgeNames,
                onPick: model.setAppIcon,
                onLockedTap: model.recheckAccess
            )
            .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
        } header: {
            Text("App icon")
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .textCase(nil)
                .accessibilityAddTraits(.isHeader)
        }
        .settingsRowBackground()
        Section {
            SettingsActionRow(icon: .lock, title: "Privacy policy", trailingIcon: .externalLink) {
                openURL(LegalLinks.privacyPolicy())
            }
            SettingsActionRow(icon: .clipboard, title: "Terms of use", trailingIcon: .externalLink) {
                openURL(LegalLinks.termsOfUse())
            }
        } footer: {
            Text("Hydra isn't affiliated with Valve, Epic Games or any game publisher. Game names, artwork and trademarks belong to their owners.")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
        }
        .settingsRowBackground()
    }
}

#Preview("Privacy") { sectionPreview(.privacy) }
#Preview("Content") { sectionPreview(.content) }
#Preview("Classics") { sectionPreview(.classics) }
#Preview("App") { sectionPreview(.app) }
#Preview("Account") { sectionPreview(.account) }

@MainActor
private func sectionPreview(_ section: SettingsSection) -> some View {
    NavigationStack {
        SettingsSectionScreen(section: section, dependencies: .fake())
    }
    .preferredColorScheme(.dark)
}
