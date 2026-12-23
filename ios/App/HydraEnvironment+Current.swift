import HydraShared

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
