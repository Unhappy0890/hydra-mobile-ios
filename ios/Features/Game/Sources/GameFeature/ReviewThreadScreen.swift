import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct ReviewThreadScreen: View {
    let gameId: String
    let reviewId: String
    let recompilationSlug: String?
    let dependencies: HydraDependencies

    public init(gameId: String, reviewId: String, recompilationSlug: String?, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.reviewId = reviewId
        self.recompilationSlug = recompilationSlug
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("ReviewThread")
    }
}
