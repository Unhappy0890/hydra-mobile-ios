import SwiftUI
import UIKit

// MARK: - Search

/// Android's `HydraSearchField` as a glass capsule ("Inputs" artboard): magnifier, field, and a
/// clear button once there's text. It floats on the navigation layer, so use it over content, not
/// inside a card.
///
/// **Prefer `.searchable(text:prompt:)`** for a field that's always visible on a screen in a
/// navigation stack (a profile's friends, achievements): the system draws the same glass field in
/// the toolbar and handles focus, Cancel and keyboard avoidance. For a search that folds into a
/// toolbar button (library, friends) use `HydraToolbarSearch`: iOS 27.0 to 27.2 reopen a
/// `.searchToolbarBehavior(.minimize)` field after it's closed. Reach for `HydraSearchField` itself
/// where `.searchable` can't go: inside a sheet's custom header, beside other controls in one row
/// (the catalogue's search screen, next to its back button), or on a screen without a navigation bar.
public struct HydraSearchField: View {
    @Binding private var text: String
    private let prompt: String
    private let clearLabel: String
    private let autoFocus: Bool
    private let toolbarFocus: Binding<Bool>?
    private let showsClearButton: Bool
    private let onSubmit: (String) -> Void

    @FocusState private var focused: Bool
    @ScaledMetric private var height: CGFloat = 48

    private static let widerThanAnyToolbar: CGFloat = 2_000

    /// `onSubmit` runs on the keyboard's Search key, with the current text.
    public init(
        text: Binding<String>,
        prompt: String,
        clearLabel: String? = nil,
        autoFocus: Bool = false,
        toolbarFocus: Binding<Bool>? = nil,
        showsClearButton: Bool = true,
        onSubmit: @escaping (String) -> Void = { _ in }
    ) {
        _text = text
        self.prompt = prompt
        self.clearLabel = clearLabel ?? String(localized: "Clear search", bundle: #bundle)
        self.autoFocus = autoFocus
        self.toolbarFocus = toolbarFocus
        self.showsClearButton = showsClearButton
        self.onSubmit = onSubmit
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(HydraColors.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(HydraColors.placeholder))
                .textFieldStyle(.plain)
                .font(.body)
                .foregroundStyle(HydraColors.muted)
                .tint(HydraColors.muted)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($focused)
                .accessibilityAddTraits(toolbarFocus == nil ? [] : .isSearchField)
                .background { if let toolbarFocus { FirstResponderFocus(isFocused: toolbarFocus) } }
                .onSubmit { onSubmit(text) }
                // The whole capsule's height is the field, so a tap anywhere in it focuses.
                .frame(minHeight: height)
            if clearable {
                Button(clearLabel, systemImage: "xmark.circle.fill") {
                    text = ""
                    focus()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(HydraPlainIconButtonStyle())
                .foregroundStyle(HydraColors.disabled)
                .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, clearable ? 2 : 16)
        .hydraGlass(in: Capsule())
        .frame(idealWidth: toolbarFocus == nil ? nil : Self.widerThanAnyToolbar, maxWidth: .infinity)
        .hydraAnimation(HydraMotion.quick, value: text.isEmpty)
        .onAppear { if autoFocus { focus() } }
    }

    private var clearable: Bool { showsClearButton && !text.isEmpty }

    private func focus() {
        if let toolbarFocus {
            toolbarFocus.wrappedValue = true
        } else {
            focused = true
        }
    }
}

public struct HydraToolbarSearch: ToolbarContent {
    @Binding private var text: String
    @Binding private var isFocused: Bool
    private let prompt: String
    private let onSubmit: (String) -> Void
    private let onClose: () -> Void

    public init(
        text: Binding<String>,
        isFocused: Binding<Bool>,
        prompt: String,
        onSubmit: @escaping (String) -> Void = { _ in },
        onClose: @escaping () -> Void
    ) {
        _text = text
        _isFocused = isFocused
        self.prompt = prompt
        self.onSubmit = onSubmit
        self.onClose = onClose
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            HydraSearchField(
                text: $text,
                prompt: prompt,
                toolbarFocus: $isFocused,
                showsClearButton: false,
                onSubmit: onSubmit
            )
        }
        ToolbarItem(placement: .topBarTrailing) {
            HydraTopBarButton(String(localized: "Close search", bundle: #bundle), systemImage: "xmark", action: onClose)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

private struct FirstResponderFocus: UIViewRepresentable {
    @Binding var isFocused: Bool

    func makeUIView(context: Context) -> Anchor { Anchor() }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.focus = $isFocused
        if anchor.wanted != isFocused {
            anchor.wanted = isFocused
            anchor.applyAfterUpdate()
        }
    }

    final class Anchor: UIView {
        var focus = Binding.constant(false)
        var wanted = false
        private weak var field: UITextField?
        private static let lookupAttempts = 10
        private static let lookupPause = Duration.milliseconds(50)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            applyAfterUpdate()
        }

        func applyAfterUpdate() {
            Task {
                for _ in 1...Self.lookupAttempts where window != nil {
                    if let field = field ?? fieldBesideAnchor() { return apply(to: field) }
                    try? await Task.sleep(for: Self.lookupPause)
                }
            }
        }

        private func apply(to field: UITextField) {
            if wanted, !field.isFirstResponder {
                field.becomeFirstResponder()
            } else if !wanted, field.isFirstResponder {
                field.resignFirstResponder()
            }
        }

        private func fieldBesideAnchor() -> UITextField? {
            let host = superview
            guard let container = host?.superview, let found = Self.firstField(in: container) else { return nil }
            found.addTarget(self, action: #selector(editingChanged), for: [.editingDidBegin, .editingDidEnd])
            field = found
            return found
        }

        private static func firstField(in view: UIView) -> UITextField? {
            if let field = view as? UITextField { return field }
            for child in view.subviews {
                if let field = firstField(in: child) { return field }
            }
            return nil
        }

        @objc private func editingChanged(_ field: UITextField) {
            wanted = field.isEditing
            focus.wrappedValue = field.isEditing
        }
    }
}

/// Looks like `HydraSearchField` but opens a dedicated search screen (Home's "Search games").
public struct HydraSearchLauncher: View {
    private let prompt: String
    private let systemImage: String
    private let action: () -> Void
    @ScaledMetric private var height: CGFloat = 48

    public init(prompt: String, systemImage: String = "magnifyingglass", action: @escaping () -> Void) {
        self.prompt = prompt
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .foregroundStyle(HydraColors.secondary)
                Text(prompt)
                    .font(.body)
                    .foregroundStyle(HydraColors.placeholder)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .hydraGlass(in: Capsule())
        .accessibilityLabel(prompt)
        .accessibilityAddTraits(.isSearchField)
    }
}

// MARK: - Switch

/// Android's `HydraSwitch`. Android's white "on" track would hide iOS's white thumb, so toggles
/// take brand teal ("Buttons & controls" artboard). The title is the row's label; pass the same
/// words you show next to it.
public struct HydraSwitch: View {
    private let title: String
    @Binding private var isOn: Bool
    private let labelsHidden: Bool

    /// A full-width row: title on the leading edge, switch on the trailing edge.
    public init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
        labelsHidden = false
    }

    /// The bare switch for a row that lays out its own label; `accessibilityLabel` names it for VoiceOver.
    public init(isOn: Binding<Bool>, accessibilityLabel: String) {
        title = accessibilityLabel
        _isOn = isOn
        labelsHidden = true
    }

    public var body: some View {
        if labelsHidden {
            Toggle(title, isOn: $isOn).labelsHidden().hydraToggleStyle()
        } else {
            Toggle(isOn: $isOn) {
                Text(title).font(HydraFont.bodyLarge).foregroundStyle(HydraColors.muted)
            }
            .hydraToggleStyle()
        }
    }
}

extension View {
    /// Hydra's switch look for any `Toggle`: the system switch tinted brand teal.
    public func hydraToggleStyle() -> some View {
        toggleStyle(.switch).tint(HydraColors.brandTeal)
    }
}

#Preview("Inputs") {
    @Previewable @State var query = ""
    @Previewable @State var filled = "hades"
    @Previewable @State var privateProfile = true
    @Previewable @State var mature = false
    VStack(spacing: 20) {
        HydraSearchField(text: $query, prompt: "Search library")
        HydraSearchField(text: $filled, prompt: "Search library")
        HydraSearchLauncher(prompt: "Search games") {}
        VStack(spacing: 0) {
            HydraSwitch("Private profile", isOn: $privateProfile).padding(.horizontal, 16).frame(minHeight: 52)
            HydraDivider()
            HydraSwitch("Show mature content", isOn: $mature).padding(.horizontal, 16).frame(minHeight: 52)
            HydraDivider()
            HydraSwitch("Disabled", isOn: .constant(true)).padding(.horizontal, 16).frame(minHeight: 52).disabled(true)
        }
        .background(HydraColors.surfaceLow, in: .hydraRounded(HydraRadius.large))
    }
    .hydraPreviewBackground()
}
