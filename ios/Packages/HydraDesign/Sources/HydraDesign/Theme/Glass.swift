import SwiftUI

/// Liquid Glass, Hydra's way. The design canvas (https://claude.ai/artifact/AjaSwVYqLeqZBvjsUF6hso)
/// is the reference for every glass surface.
///
/// Rules:
/// - Glass is for the navigation layer only: toolbars, the tab bar, floating buttons, sheets,
///   menus, toasts, the chat composer. Content (cards, cells, chips, covers) is never glass.
/// - Prefer system styles first: `.buttonStyle(.glass)`, `.buttonStyle(.glassProminent)`, toolbar
///   items (which are glass automatically), `Menu`, `.sheet`, `.alert`. Reach for `hydraGlass`
///   only for custom floating shapes the system doesn't draw (toast, composer, reply preview).
/// - Group neighbouring glass shapes in a `GlassEffectContainer` so they blend and morph.
/// - Hydra tints by role only: `HydraColors.muted` for primary, the artwork accent on game pages,
///   `HydraColors.brandTeal` for "in library" and toggles. Never the system blue.
extension View {
    /// Interactive regular glass in `shape`, optionally tinted.
    public func hydraGlass(
        in shape: some Shape = Capsule(),
        tint: Color? = nil,
        interactive: Bool = true
    ) -> some View {
        glassEffect(Glass.hydra(tint: tint, interactive: interactive), in: shape)
    }
}

extension Glass {
    /// `.regular`, tinted and interactive as asked.
    public static func hydra(tint: Color? = nil, interactive: Bool = true) -> Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        return glass.interactive(interactive)
    }
}
