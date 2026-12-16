import SwiftUI
import HydraDesign

/// Stand-in body for screens not ported yet. Delete each use when its screen lands.
public struct FeaturePlaceholder: View {
    let title: String
    let detail: String?

    public init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    public var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "hammer")
        } description: {
            if let detail { Text(detail) }
        }
        .foregroundStyle(HydraColors.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .navigationTitle(title)
    }
}
