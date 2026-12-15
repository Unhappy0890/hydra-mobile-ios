import SwiftUI

/// Android's `HydraButtonStyle` (+ the cloud button) as system glass buttons. 8 pt corners become
/// capsules. Apply with `.hydraButton(.primary)`; see the "Buttons & controls" artboard.
public enum HydraButtonRole: Equatable, Sendable {
    /// Light fill, dark label. `accent` overrides the tint, e.g. the artwork accent on the game page.
    case primary(accent: Color? = nil)
    /// Bordered outline on Android: plain glass here.
    case outline
    /// Destructive: glass with `HydraColors.errorText` label.
    case danger
    /// Hydra Cloud upsell.
    case cloud

    public static let primary = HydraButtonRole.primary()
}

extension View {
    /// Styles a `Button` as one of Hydra's roles. `size` maps Android's 48 dp default to `.large`.
    @ViewBuilder
    public func hydraButton(_ role: HydraButtonRole, size: ControlSize = .large) -> some View {
        let base = self.controlSize(size).buttonBorderShape(.capsule)
        switch role {
        case let .primary(accent):
            base.buttonStyle(.glassProminent)
                .tint(accent ?? HydraColors.muted)
                .foregroundStyle(accent == nil ? HydraColors.background : Color.white)
        case .outline:
            base.buttonStyle(.glass).foregroundStyle(HydraColors.muted)
        case .danger:
            base.buttonStyle(.glass).foregroundStyle(HydraColors.errorText)
        case .cloud:
            base.buttonStyle(.glassProminent)
                .tint(HydraColors.cloudEnd)
                .foregroundStyle(HydraColors.cloudHighlight)
        }
    }

    /// Android's `HydraIconButton` (Outline, Scrim, Plain): one glass circle, on art or on the
    /// background alike. Give the button an accessibility label.
    public func hydraIconButton(size: ControlSize = .large) -> some View {
        controlSize(size)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .foregroundStyle(HydraColors.muted)
    }
}

#Preview("Buttons") {
    VStack(spacing: 16) {
        Button("Retry") {}.hydraButton(.primary)
        Button("Back") {}.hydraButton(.outline)
        Button("Delete", role: .destructive) {}.hydraButton(.danger)
        Button("Get Hydra Cloud") {}.hydraButton(.cloud)
        Button("Add to library", systemImage: "plus") {}.hydraButton(.primary(accent: Color(hex: 0xB0527A)))
        Button("Search", systemImage: "magnifyingglass") {}.labelStyle(.iconOnly).hydraIconButton()
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
