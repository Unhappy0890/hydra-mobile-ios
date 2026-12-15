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
        .task { await model.start() }
    }
}
