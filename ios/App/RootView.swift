import SwiftUI
import HydraData
import HydraDesign
import HydraUI
import OnboardingFeature

/// Android's `HydraApp`: onboarding until it's done, then the tabs.
struct RootView: View {
    let dependencies: HydraDependencies
    @State private var model: AppShellModel

    init(dependencies: HydraDependencies, analytics: Analytics = AppServices.shared.analytics) {
        self.dependencies = dependencies
        _model = State(initialValue: AppShellModel(dependencies: dependencies) { launch in
            // Android's `launchState.collect { … }`: the first screen counts as the app's start.
            if launch != .loading { analytics.started() }
            if launch == .onboarding { analytics.screen(Self.onboardingScreen) }
        })
    }

    private static let onboardingScreen = "onboarding"

    var body: some View {
        ZStack {
            switch model.launch {
            case .loading:
                // The launch screen has the same colour, so this frame doesn't show.
                HydraColors.surfaceLowest.ignoresSafeArea()
            case .onboarding:
                OnboardingScreen(onFinished: { model.finishOnboarding() }, dependencies: dependencies)
                    .transition(Self.launchTransition)
            case .main:
                TabShell(dependencies: dependencies, model: model)
                    .transition(Self.launchTransition)
            }
        }
        .animation(.default, value: model.launch)
        // Onboarding and Settings present the hosted sign-in and account pages through this.
        .environment(\.signInPresenter, model.signInPresenter)
        .task { await model.start() }
    }

    /// Android's `fadeIn(tween(400)) togetherWith fadeOut(tween(300))`; tween's default easing is
    /// FastOutSlowIn, cubic-bezier(0.4, 0, 0.2, 1).
    private static let launchTransition = AnyTransition.asymmetric(
        insertion: .opacity.animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.4)),
        removal: .opacity.animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.3))
    )
}
