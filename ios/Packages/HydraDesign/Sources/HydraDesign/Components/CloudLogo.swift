import SwiftUI

/// Android's `CloudLogoTile`: the Hydra mark on a rounded tile, painted with the Hydra Cloud
/// gradient (teal → light cyan) when subscribed, flat cloud text colour otherwise.
public struct CloudLogoTile: View {
    private let subscribed: Bool
    private let size: CGFloat

    public init(subscribed: Bool, size: CGFloat = 40) {
        self.subscribed = subscribed
        self.size = size
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        ZStack {
            shape.fill(subscribed ? HydraColors.cloudTile : HydraColors.background)
            shape.strokeBorder(subscribed ? HydraColors.cloudBorder.opacity(0.35) : HydraColors.border, lineWidth: 1)
            logo.frame(width: size * 0.65, height: size * 0.575)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var logo: some View {
        if subscribed {
            HydraLogoShape().fill(
                LinearGradient(colors: [HydraColors.cloudStart, HydraColors.cloudGlow], startPoint: .bottomLeading, endPoint: .topTrailing)
            )
        } else {
            HydraLogoShape().fill(HydraColors.cloudText)
        }
    }
}

#Preview("Cloud logo") {
    HStack(spacing: 16) {
        CloudLogoTile(subscribed: true)
        CloudLogoTile(subscribed: false)
        CloudLogoTile(subscribed: true, size: 96)
    }
    .hydraPreviewBackground()
}
