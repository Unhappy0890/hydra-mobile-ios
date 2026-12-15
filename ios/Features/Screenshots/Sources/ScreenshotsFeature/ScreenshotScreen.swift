import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct ScreenshotScreen: View {
    let ownerId: String
    let screenshotId: String
    let browse: [String]
    let dependencies: HydraDependencies

    public init(ownerId: String, screenshotId: String, browse: [String], dependencies: HydraDependencies) {
        self.ownerId = ownerId
        self.screenshotId = screenshotId
        self.browse = browse
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("shot")
    }
}
