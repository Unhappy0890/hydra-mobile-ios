import SwiftUI
import HydraData
import HydraNetwork

@main
struct HydraApp: App {
    @State private var dependencies = HydraDependencies.live(environment: .current)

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
