import SwiftUI

public struct CloudNote: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous)
        HStack(alignment: .top, spacing: 10) {
            HydraIconImage(.info, size: 18)
                .foregroundStyle(HydraColors.muted)
                .accessibilityHidden(true)
            Text(text)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HydraColors.surfaceLow, in: shape)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
    }
}

#Preview("Cloud note") {
    CloudNote("Syncing achievements from your PC needs Hydra Cloud.")
        .padding()
        .hydraPreviewBackground()
}
