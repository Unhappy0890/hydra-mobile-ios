import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct OnboardingScreen: View {
    let onFinished: @MainActor () -> Void
    let dependencies: HydraDependencies

    public init(onFinished: @escaping @MainActor () -> Void, dependencies: HydraDependencies) {
        self.onFinished = onFinished
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Onboarding")
    }
}
