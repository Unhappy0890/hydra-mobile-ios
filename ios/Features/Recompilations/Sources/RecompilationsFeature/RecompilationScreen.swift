import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct RecompilationScreen: View {
    let objectId: String
    let slug: String
    let dependencies: HydraDependencies

    public init(objectId: String, slug: String, dependencies: HydraDependencies) {
        self.objectId = objectId
        self.slug = slug
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Recompilation")
    }
}
