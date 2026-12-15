import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct ReviewsScreen: View {
    let gameId: String
    let recompilationSlug: String?
    let recompilationName: String?
    let dependencies: HydraDependencies

    public init(gameId: String, recompilationSlug: String?, recompilationName: String?, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.recompilationSlug = recompilationSlug
        self.recompilationName = recompilationName
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Reviews")
    }
}
