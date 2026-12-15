import SwiftUI
import HydraData
import HydraDesign
import HydraUI
import OnboardingFeature

/// Android's `HydraApp`: onboarding until it's done, then the tabs.
struct RootView: View {
    let dependencies: HydraDependencies
    @State private var model: AppModel

    init(dependencies: HydraDependencies) {
        self.dependencies = dependencies
        _model = State(initialValue: AppModel(dependencies: dependencies))
    }

    var body: some View {
        ZStack {
            switch model.launch {
            case .loading:
                HydraColors.surfaceLowest.ignoresSafeArea()
            case .onboarding:
                OnboardingScreen(onFinished: { model.finishOnboarding() }, dependencies: dependencies)
                    .transition(.opacity)
            case .main:
                TabShell(dependencies: dependencies, model: model)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: model.launch)
        // Onboarding and Settings present the hosted sign-in and account pages through this.
        .environment(\.signInPresenter, model.signInPresenter)
        .alert("Couldn't finish signing in. Try again.", isPresented: $model.signInFailed) {
            Button("Sign in") { model.requestSignIn() }
            Button("Cancel", role: .cancel) {}
        }
        .task { await model.start() }
    }
}
