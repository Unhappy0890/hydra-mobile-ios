import SwiftUI

/// Android's `HydraButtonStyle` (+ the cloud, success and text buttons) as system buttons. 8 pt
/// corners become capsules. Apply with `.hydraButton(.primary)`; see the "Buttons & controls" artboard.
///
/// - Leading icon: `Button("Add to library", systemImage: "plus") { … }`.
/// - Trailing icon: add `.labelStyle(.trailingIcon)` ("See all ›", "Newest ▾").
/// - Disabled: `.disabled(true)`; primary turns `surfaceHighest` with a `disabled` label, like Android.
public enum HydraButtonRole: Equatable, Sendable {
    /// Light fill, dark label. `accent` overrides the fill, e.g. the artwork accent on the game
    /// page; the label then picks dark or white ink for contrast.
    case primary(accent: Color? = nil)
    /// Bordered outline on Android: plain glass here. `accent` colours the label and tints the
    /// glass faintly (Android's warning-toned outline buttons).
    case outline(accent: Color? = nil)
    /// Destructive: glass with `HydraColors.errorText` label.
    case danger
    /// Hydra Cloud upsell.
    case cloud
    /// "In library" and other done states: teal-tinted glass, teal label.
    case success
    /// Android's `HydraTextButton`: low-emphasis text action ("See all", "Manage", "Cancel").
    /// Borderless, `color` defaults to `HydraColors.body`.
    case text(color: Color? = nil)

    public static let primary = HydraButtonRole.primary()
    public static let outline = HydraButtonRole.outline()
    public static let text = HydraButtonRole.text()
}

extension View {
    /// Styles a `Button` (or a `Menu` with `.menuStyle(.button)`) as one of Hydra's roles.
    /// `size` maps Android's 48 dp default to `.large`.
    public func hydraButton(_ role: HydraButtonRole, size: ControlSize = .large) -> some View {
        modifier(HydraButtonModifier(role: role, size: size))
    }
}

private struct HydraButtonModifier: ViewModifier {
    let role: HydraButtonRole
    let size: ControlSize
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let base = content.controlSize(size).buttonBorderShape(.capsule).font(HydraFont.labelLarge)
        switch role {
        case let .primary(accent):
            if isEnabled {
                base.buttonStyle(.glassProminent)
                    // Main actions tap back; outlined and destructive ones stay quiet. The button
                    // keeps its own action: this only listens for the same tap.
                    .simultaneousGesture(TapGesture().onEnded { HydraHaptics.tap() })
                    .tint(accent ?? HydraColors.muted)
                    .foregroundStyle(accent.map(ColorMath.content(on:)) ?? HydraColors.background)
            } else {
                base.buttonStyle(.glassProminent)
                    .tint(HydraColors.surfaceHighest)
                    .foregroundStyle(HydraColors.disabled)
            }
        case let .outline(accent):
            base.buttonStyle(.glass(accent.map { Glass.hydra(tint: $0.opacity(0.18)) } ?? Glass.hydra()))
                .foregroundStyle(isEnabled ? accent ?? HydraColors.muted : HydraColors.disabled)
        case .danger:
            base.buttonStyle(.glass).foregroundStyle(isEnabled ? HydraColors.errorText : HydraColors.disabled)
        case .cloud:
            base.buttonStyle(.glassProminent)
                .tint(isEnabled ? HydraColors.cloudEnd : HydraColors.surfaceHighest)
                .foregroundStyle(isEnabled ? HydraColors.cloudHighlight : HydraColors.disabled)
        case .success:
            base.buttonStyle(.glass(Glass.hydra(tint: HydraColors.brandTeal.opacity(0.3))))
                .foregroundStyle(isEnabled ? HydraColors.brandTealText : HydraColors.disabled)
        case let .text(color):
            content.buttonStyle(HydraTextButtonStyle())
                .font(HydraFont.body.weight(.medium))
                .foregroundStyle(isEnabled ? color ?? HydraColors.body : HydraColors.disabled)
        }
    }
}

/// The borderless look of iOS text buttons (no chrome, dims while pressed) with a 44 pt tall hit
/// area, which `.borderless` doesn't give a short label.
public struct HydraTextButtonStyle: ButtonStyle {
    @ScaledMetric private var minHeight: CGFloat = 44

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 4)
            .frame(minHeight: minHeight)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.45 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Icon buttons

/// Android's `HydraIconButtonStyle`. Outline, Scrim and Glass merge into one glass circle that
/// works on artwork and on the background alike ("Buttons & controls" artboard).
public enum HydraIconButtonStyle: Sendable {
    /// Glass circle (Android Outline, Scrim, Glass).
    case glass
    /// No chrome, `HydraColors.body` glyph (Android Plain), with a 44 pt hit area.
    case plain
    /// Teal-tinted glass circle, teal glyph (Android Success, "in library").
    case success
}

extension View {
    /// Android's `HydraIconButton`: a round icon-only button. Give the button an accessibility
    /// label (`Button("Search", systemImage: "magnifyingglass") {}.labelStyle(.iconOnly)` does).
    /// `tint` overrides the glyph colour.
    public func hydraIconButton(
        _ style: HydraIconButtonStyle = .glass,
        size: ControlSize = .large,
        tint: Color? = nil
    ) -> some View {
        modifier(HydraIconButtonModifier(style: style, size: size, tint: tint))
    }
}

private struct HydraIconButtonModifier: ViewModifier {
    let style: HydraIconButtonStyle
    let size: ControlSize
    let tint: Color?
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        switch style {
        case .glass:
            content.buttonStyle(HydraGlassIconButtonStyle(size: size, tint: nil))
                .foregroundStyle(isEnabled ? tint ?? HydraColors.muted : HydraColors.disabled)
        case .success:
            content.buttonStyle(HydraGlassIconButtonStyle(size: size, tint: HydraColors.brandTeal.opacity(0.3)))
                .foregroundStyle(isEnabled ? tint ?? HydraColors.brandTeal : HydraColors.disabled)
        case .plain:
            content.buttonStyle(HydraPlainIconButtonStyle())
                .foregroundStyle(isEnabled ? tint ?? HydraColors.body : HydraColors.disabled)
        }
    }
}

/// A glyph centred in an interactive Liquid Glass circle of a fixed side.
///
/// `.buttonStyle(.glass)` with a circle border shape sizes the circle to its glyph, so a short
/// symbol (ellipsis) gets a smaller circle than a tall one (magnifier) and a row of icon buttons
/// goes uneven. This draws the same system glass (`glassEffect`, interactive) at a fixed side.
struct HydraGlassIconButtonStyle: ButtonStyle {
    let size: ControlSize
    let tint: Color?
    @Environment(\.isEnabled) private var isEnabled
    /// The regular circle; the other sizes scale from it, so all of them follow Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var regularSide: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        let side = regularSide * HydraIconButtonMetrics.scale(for: size)
        configuration.label
            .labelStyle(.iconOnly)
            .font(HydraFont.bodyLarge)
            .imageScale(HydraIconButtonMetrics.imageScale(for: size))
            .frame(width: side, height: side)
            .contentShape(.circle)
            .glassEffect(Glass.hydra(tint: tint, interactive: isEnabled), in: .circle)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// Icon button sides relative to the regular 44 pt circle. Never smaller than 44 pt: that's the
/// touch target, so `.small` and `.mini` only shrink the glyph.
enum HydraIconButtonMetrics {
    static func scale(for size: ControlSize) -> CGFloat {
        switch size {
        case .large: 48 / 44
        case .extraLarge: 56 / 44
        default: 1
        }
    }

    static func imageScale(for size: ControlSize) -> Image.Scale {
        switch size {
        case .mini, .small: .small
        case .large, .extraLarge: .large
        default: .medium
        }
    }
}

/// A bare glyph with a 44 × 44 pt hit area that dims while pressed.
public struct HydraPlainIconButtonStyle: ButtonStyle {
    @ScaledMetric private var side: CGFloat = 44

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .frame(minWidth: side, minHeight: side)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.45 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Labels

/// Title first, icon after it: "See all ›", "Newest ▾". The icon drops to the small scale so a
/// chevron sits like a glyph of the text.
public struct TrailingIconLabelStyle: LabelStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon.imageScale(.small)
        }
    }
}

extension LabelStyle where Self == TrailingIconLabelStyle {
    public static var trailingIcon: TrailingIconLabelStyle { TrailingIconLabelStyle() }
}

#Preview("Buttons") {
    ScrollView {
        VStack(spacing: 16) {
            Button("Retry") {}.hydraButton(.primary)
            Button("Retry") {}.hydraButton(.primary).disabled(true)
            Button("Add to library", systemImage: "plus") {}.hydraButton(.primary(accent: Color(hex: 0xB0527A)))
            Button("Back") {}.hydraButton(.outline)
            Button("Choose folder", systemImage: "folder") {}.hydraButton(.outline(accent: HydraColors.warning))
            Button("Delete", role: .destructive) {}.hydraButton(.danger)
            Button("Get Hydra Cloud") {}.hydraButton(.cloud)
            Button("In your library", systemImage: "checkmark") {}.hydraButton(.success)
            Button("See all", systemImage: "chevron.right") {}.labelStyle(.trailingIcon).hydraButton(.text)
            HStack(spacing: 12) {
                Button("Search", systemImage: "magnifyingglass") {}.labelStyle(.iconOnly).hydraIconButton()
                Button("In library", systemImage: "checkmark") {}.labelStyle(.iconOnly).hydraIconButton(.success)
                Button("Back", systemImage: "chevron.left") {}.labelStyle(.iconOnly).hydraIconButton(.plain)
                Button("More options", systemImage: "ellipsis") {}.labelStyle(.iconOnly).hydraIconButton().disabled(true)
            }
        }
    }
    .hydraPreviewBackground()
}
