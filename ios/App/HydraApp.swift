import SwiftUI
import HydraData
import HydraNetwork

@main
struct HydraApp: App {
    /// `-HydraFakes YES` (Debug only) runs on in-memory fakes, to see every screen without a server.
    @State private var dependencies: HydraDependencies = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "HydraFakes") { return .fake() }
        #endif
        return .live(environment: .current)
    }()

    var body: some Scene {
        WindowGroup {
            RootView(dependencies: dependencies)
                .preferredColorScheme(.dark)
        }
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
