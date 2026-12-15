import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct CloudGiftScreen: View {
    let giftId: String
    let dependencies: HydraDependencies

    public init(giftId: String, dependencies: HydraDependencies) {
        self.giftId = giftId
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("CloudGift")
    }
}
