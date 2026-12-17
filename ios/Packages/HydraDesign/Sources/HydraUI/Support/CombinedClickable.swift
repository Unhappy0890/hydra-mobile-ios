import SwiftUI
import HydraDesign

extension View {
    /// Compose's `combinedClickable`: a tap runs `onClick`; a long press, when given, runs
    /// `onLongClick` with a haptic, and VoiceOver offers it as the action `onLongClickLabel`.
    /// The view highlights in `shape`, inset by `highlightInsets` (a hit area larger than what
    /// it draws), while pressed.
    func combinedClickable<S: Shape>(
        shape: S,
        highlightInsets: EdgeInsets = EdgeInsets(),
        onClick: @escaping @MainActor () -> Void,
        onLongClick: (@MainActor () -> Void)? = nil,
        onLongClickLabel: String? = nil
    ) -> some View {
        modifier(CombinedClickable(shape: shape, highlightInsets: highlightInsets, onClick: onClick, onLongClick: onLongClick, onLongClickLabel: onLongClickLabel))
    }
}

private struct CombinedClickable<S: Shape>: ViewModifier {
    let shape: S
    let highlightInsets: EdgeInsets
    let onClick: @MainActor () -> Void
    let onLongClick: (@MainActor () -> Void)?
    let onLongClickLabel: String?
    @State private var pressed = false
    @State private var longPresses = 0

    func body(content: Content) -> some View {
        if let onLongClick {
            content
                .overlay { if pressed { shape.fill(HydraColors.indicator).padding(highlightInsets).allowsHitTesting(false) } }
                .contentShape(.rect)
                .onTapGesture { onClick() }
                .onLongPressGesture(minimumDuration: 0.45) {
                    longPresses += 1
                    onLongClick()
                } onPressingChanged: { pressing in
                    withAnimation(.easeOut(duration: 0.12)) { pressed = pressing }
                }
                .sensoryFeedback(.impact, trigger: longPresses)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onClick() }
                .accessibilityAction(named: Text(onLongClickLabel ?? "More options")) { onLongClick() }
        } else {
            Button(action: onClick) { content.contentShape(.rect) }
                .buttonStyle(PressHighlightStyle(shape: shape, insets: highlightInsets))
        }
    }
}

/// Highlights the label in `shape` while pressed, like grouped list rows.
struct PressHighlightStyle<S: Shape>: ButtonStyle {
    let shape: S
    var insets = EdgeInsets()

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { if configuration.isPressed { shape.fill(HydraColors.indicator).padding(insets).allowsHitTesting(false) } }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
