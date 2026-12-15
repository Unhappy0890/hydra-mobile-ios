import SwiftUI

/// Android's `BannerBackground`: a profile banner behind a row or card, with `scrim` over it for
/// legible text. Both fade in once the banner loads, so rows without one stay plain. Nothing
/// draws for a nil URL. Use it as `.background { BannerBackground(url, scrim: …) }`.
public struct BannerBackground<Scrim: ShapeStyle>: View {
    private let url: String?
    private let scrim: Scrim
    private let imageOpacity: Double

    @State private var loaded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ url: String?, scrim: Scrim, imageOpacity: Double = 1) {
        self.url = url
        self.scrim = scrim
        self.imageOpacity = imageOpacity
    }

    public var body: some View {
        if let url {
            ZStack {
                RemoteImage(url, placeholderColor: .clear, fadeIn: false) {
                    withAnimation(HydraMotion.animation(HydraMotion.fade, reduceMotion: reduceMotion)) { loaded = true }
                }
                .opacity(loaded ? imageOpacity : 0)
                Rectangle().fill(scrim).opacity(loaded ? 1 : 0)
            }
            .accessibilityHidden(true)
            .onChange(of: url) { loaded = false }
        }
    }
}

#Preview("Banner") {
    Text("A row over a banner")
        .foregroundStyle(HydraColors.muted)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { PreviewArt(top: Color(hex: 0x5A2F4A), bottom: Color(hex: 0x2A1A3A)) }
        .clipShape(.hydraRounded(HydraRadius.card))
        .hydraPreviewBackground()
}
