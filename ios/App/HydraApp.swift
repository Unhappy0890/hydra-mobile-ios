import SwiftUI
import HydraData
import HydraNetwork
import HydraUI

@main
struct HydraApp: App {
    /// Push and launch hooks (APNs token, notification taps). It starts `AppServices`.
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private let services = AppServices.shared

    var body: some Scene {
        WindowGroup {
            RootView(dependencies: services.dependencies)
                .preferredColorScheme(.dark)
                .environment(services.pushCenter)
                .environment(\.screen, services.analytics.screenAction)
        }
    }
}

/// The app-lifetime graph: the data layer plus push, analytics and diagnostics. Android's
/// `HydraApplication` with its Hilt singletons. Built on first use, by the app or its delegate,
/// whichever iOS starts first.
final class AppServices {
    static let shared = AppServices()

    let dependencies: HydraDependencies
    let appForeground = AppForeground()
    let analytics: Analytics
    let pushNotifier = PushNotifier()
    let pushRegistrar: PushRegistrar
    let pushCenter: PushCenter
    let diagnostics = Diagnostics()
    private var started = false

    private init() {
        let preferences = UserDefaultsKeyValueStore()
        let (dependencies, push) = Self.graph(preferences: preferences)
        self.dependencies = dependencies
        analytics = Analytics(dependencies: dependencies, appForeground: appForeground, store: preferences)
        let pushPreferences = PushPreferences(store: preferences)
        pushRegistrar = PushRegistrar(push: push, preferences: pushPreferences, notifier: pushNotifier)
        pushCenter = PushCenter(push: push, preferences: pushPreferences, dependencies: dependencies, analytics: analytics)
    }

    /// Android's `HydraApplication.onCreate`.
    func start() {
        guard !started else { return }
        started = true
        appForeground.start()
        diagnostics.start()
        pushRegistrar.start()
        analytics.start()
    }

    private static func graph(preferences: any KeyValueStore) -> (HydraDependencies, any PushRepository) {
        #if DEBUG
        // `-HydraFakes YES` (Debug only) runs on in-memory fakes, to see every screen without a server.
        if UserDefaults.standard.bool(forKey: "HydraFakes") {
            let fake = HydraDependencies.fake()
            return (fake, FakePushRepository(session: fake.session))
        }
        #endif
        let live = HydraDependencies.live(environment: .current)
        return (live, livePush(live, preferences: preferences))
    }

    /// `NetworkPushRepository` on the live graph. `HydraDependencies` doesn't carry push, nor
    /// the `AccountRepository` and `FeatureFlags` it follows, so push builds its own pair on the
    /// same signed API and session (see the port report's requests).
    private static func livePush(_ dependencies: HydraDependencies, preferences: any KeyValueStore) -> any PushRepository {
        let account = AccountRepository(
            api: dependencies.api,
            session: dependencies.session,
            offline: .live(),
            network: dependencies.networkMonitor
        )
        let featureFlags = FeatureFlags(
            api: dependencies.api,
            session: dependencies.session,
            network: dependencies.networkMonitor,
            store: preferences
        )
        return NetworkPushRepository(
            api: dependencies.api,
            session: dependencies.session,
            account: account,
            featureFlags: featureFlags,
            store: preferences,
            environment: .current
        )
    }
}

extension HydraEnvironment {
    /// Staging unless built with `HYDRA_ENVIRONMENT=production` (see the project's build settings).
    static var current: HydraEnvironment {
        #if HYDRA_ENV_production
        .production
        #else
        .staging
        #endif
    }
}
