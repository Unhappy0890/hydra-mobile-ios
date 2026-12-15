import SwiftUI

extension View {
    /// Previews on Hydra's dark background, padded and centred.
    func hydraPreviewBackground() -> some View {
        padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background)
            .foregroundStyle(HydraColors.muted)
            .preferredColorScheme(.dark)
    }
}

/// Artwork stand-in for previews and the catalog: a flat two-tone tile, no network.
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
