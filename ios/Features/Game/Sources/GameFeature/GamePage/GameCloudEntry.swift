import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// The way into this game's Hydra Cloud saves, for subscribers.
struct GameCloudEntry: View {
    let onClick: @MainActor () -> Void

    var body: some View {
        HydraCard(padding: 16, action: onClick) {
            HStack(spacing: 14) {
                CloudLogoTile(subscribed: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cloud saves")
                        .font(HydraFont.bodyLarge.weight(.semibold))
                        .foregroundStyle(HydraColors.muted)
                    Text("This game's saves and backups in Hydra Cloud")
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(HydraColors.secondary)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 16)
        .padding(.top, GameLayout.sectionGap)
    }
}
