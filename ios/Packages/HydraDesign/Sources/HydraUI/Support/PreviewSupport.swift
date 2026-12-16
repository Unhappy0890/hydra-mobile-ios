import SwiftUI
import HydraDesign

extension View {
    /// Previews on Hydra's dark background, padded. HydraDesign's own helper is internal to it.
    func hydraUIPreview(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background)
            .foregroundStyle(HydraColors.muted)
            .tint(HydraColors.muted)
            .preferredColorScheme(.dark)
    }
}

/// Artwork stand-in for previews: a flat two-tone tile, no network.
struct PreviewArt: View {
    var top = Color(hex: 0x1B4B52)
    var bottom = Color(hex: 0x0B1F24)

    var body: some View {
        VStack(spacing: 0) {
            top
            bottom.frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
