import Foundation
import Observation
import HydraData
import HydraModel
import HydraUI

/// App-wide state the shell shows: launch phase, sign-in, tab badges, offline. Android's
/// `HydraAppViewModel`.
@MainActor @Observable
final class AppModel {
    enum Launch: Equatable { case loading, onboarding, main }

    /// What the app shows at the top level. The launch background stays up while `.loading`.
    private(set) var launch: Launch = .loading
    /// Guests get sign-in prompts in place of account-only screens and actions.
    private(set) var signedIn = false
    // TODO(friends): FriendsRepository.requests (received) + ChatRepository.totalUnread +
    // OfficialChatRepository.unreadCount, as Android's `friendsBadge`. Also from the friends port:
    // the incoming-message sound and `setForeground` for live chat while the app is on screen.
    /// Received friend requests plus unread messages.
    private(set) var friendsBadge = 0
    // TODO(notifications): NotificationsRepository.unreadCount, and `refreshCount()` on foreground.
    private(set) var notificationsBadge = 0
    /// Drives the offline banner; a blip while switching networks doesn't show it.
    private(set) var offline = false
    /// Android provides these app-wide (`LocalDisplayPreferences`).
    private(set) var displayPreferences: DisplayPreferences
    /// A sign-in started from the tabs didn't finish: "Couldn't finish signing in. Try again."
    var signInFailed = false

    let signInPresenter: SignInPresenter

    @ObservationIgnored private let dependencies: HydraDependencies
    @ObservationIgnored private let analytics: Analytics
    @ObservationIgnored private var onboardingCompleted: Bool?
    @ObservationIgnored private var restored = false

    /// A blip shorter than this while switching networks doesn't show the offline banner.
    private static let offlineGrace: Duration = .milliseconds(1_500)

    // TODO(leaderboards): hide the Ranking tab unless LeaderboardsRepository.features is enabled.
    // Push (`pushAvailable`, `openPush`, the permission prompt) lives in `PushCenter`, which the
    // tabs use; analytics follows the session itself and only needs the launch phase from here.

    init(dependencies: HydraDependencies, analytics: Analytics = AppServices.shared.analytics) {
        self.dependencies = dependencies
        self.analytics = analytics
        signInPresenter = SignInPresenter(session: dependencies.session)
        displayPreferences = dependencies.displayPreferences.currentPreferences
    }

    func start() async {
        await withDiscardingTaskGroup { group in
            group.addTask { await self.observeOnboarding() }
            group.addTask { await self.observeRestored() }
            group.addTask { await self.observeSignedIn() }
            group.addTask { await self.observeOffline() }
            group.addTask { await self.observeDisplayPreferences() }
        }
    }

    /// The onboarding feature calls this once its intro is done, signed in or as a guest.
    func finishOnboarding() {
        Task { await dependencies.onboarding.complete() }
    }

    /// Shows the hosted sign-in over the tabs. Android sends a guest back to onboarding, where its
    /// sign-in lives; on iOS the sign-in sheet opens where they are.
    func requestSignIn() {
        Task {
            switch await signInPresenter.signIn() {
            case .signedIn: await dependencies.onboarding.complete()
            case .failed: signInFailed = true
            case .cancelled: break
            }
        }
    }

    // MARK: Observation

    private func observeOnboarding() async {
        for await completed in dependencies.onboarding.completed {
            onboardingCompleted = completed
            updateLaunch()
        }
    }

    private func observeRestored() async {
        for await restored in dependencies.session.restored {
            self.restored = restored
            updateLaunch()
        }
    }

    /// Onboarding (with the first-entrance splash) until it's finished once, then the tabs. Signing
    /// out resets onboarding, so it shows again.
    private func updateLaunch() {
        let next: Launch
        if restored, let onboardingCompleted {
            next = onboardingCompleted ? .main : .onboarding
        } else {
            next = .loading
        }
        guard next != launch else { return }
        launch = next
        // Android's `launchState.collect { … }`: the first screen counts as the app's start.
        if next != .loading { analytics.started() }
        if next == .onboarding { analytics.screen(Self.onboardingScreen) }
    }

    private static let onboardingScreen = "onboarding"

    private func observeSignedIn() async {
        for await signedIn in dependencies.session.signedIn {
            self.signedIn = signedIn
        }
    }

    /// Going offline shows after a grace period; coming back hides it at once.
    private func observeOffline() async {
        var pending: Task<Void, Never>?
        for await online in dependencies.networkMonitor.isOnline {
            pending?.cancel()
            if online {
                offline = false
            } else {
                pending = Task {
                    try? await Task.sleep(for: Self.offlineGrace)
                    if !Task.isCancelled { offline = true }
                }
            }
        }
        pending?.cancel()
    }

    private func observeDisplayPreferences() async {
        for await preferences in dependencies.displayPreferences.preferences {
            displayPreferences = preferences
        }
    }
}
