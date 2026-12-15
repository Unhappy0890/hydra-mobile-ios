import Foundation
import SwiftUI
import HydraData
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct SettingsSectionScreen: View {
    let section: SettingsSection
    let dependencies: HydraDependencies

    public init(section: SettingsSection, dependencies: HydraDependencies) {
        self.section = section
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Settings section")
    }
}
