import Foundation
import Observation
import HydraData
import HydraUI

/// App-wide state the shell shows: launch phase, sign-in, tab badges, offline. Android's
/// `HydraAppViewModel`. Fills in as the session, friends, notifications and network monitor land.
@MainActor @Observable
final class AppModel {
    enum Launch: Equatable { case loading, onboarding, main }

    private(set) var launch: Launch = .loading
    private(set) var signedIn = false
    /// Friend requests plus unread messages.
    private(set) var friendsBadge = 0
    private(set) var notificationsBadge = 0
    private(set) var offline = false

    private let dependencies: HydraDependencies

    init(dependencies: HydraDependencies) {
        self.dependencies = dependencies
    }

    func start() async {
        // TODO(onboarding): read OnboardingRepository; TODO(session): observe SessionRepository,
        // friends/chat badges, notifications badge and NetworkMonitor, as Android's view model does.
        launch = .main
    }

    func finishOnboarding() {
        launch = .main
    }

    func requestSignIn() {
        // TODO(session): start the hosted sign-in (ASWebAuthenticationSession).
    }
}
