import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// Look a friend code up, send a request, or share yours. Port of Android's `AddFriendSheet`.
struct AddFriendSheet: View {
    let state: AddFriendUiState
    let myFriendCode: String
    let onCodeChange: (String) -> Void
    let onLookUp: () -> Void
    let onPaste: () -> Void
    let onSendRequest: () -> Void
    let onSeeProfile: (UserSummary) -> Void
    let onCopyCode: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Add friend")
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                Text("Ask your friend for their 8-character friend code.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.top, 4)

                Text("Friend code")
                    .font(HydraFont.bodySmall.weight(.semibold))
                    .foregroundStyle(HydraColors.body)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                FriendCodeField(code: state.code, onChange: onCodeChange, onSearch: onLookUp, onPaste: onPaste)

                LookupResult(lookup: state.lookup, onSeeProfile: onSeeProfile)

                if case let .found(_, relation) = state.lookup {
                    foundAction(relation)
                        .padding(.top, 16)
                }

                HStack(spacing: 12) {
                    HydraDivider()
                    Text("or share yours")
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                        .fixedSize()
                    HydraDivider()
                }
                .padding(.top, 24)

                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Your friend code")
                            .font(HydraFont.labelMedium.weight(.regular))
                            .foregroundStyle(HydraColors.secondary)
                        Text(myFriendCode)
                            .font(.system(.title3, design: .monospaced).weight(.semibold))
                            .tracking(2)
                            .foregroundStyle(HydraColors.muted)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 0)
                    Button(action: onCopyCode) {
                        Label("Copy friend code", hydraIcon: .copy)
                    }
                    .labelStyle(.iconOnly)
                    .hydraIconButton(.glass)
                    ShareLink(item: "Add me on Hydra! My friend code is \(myFriendCode)") {
                        Label("Share friend code", hydraIcon: .share)
                    }
                    .labelStyle(.iconOnly)
                    .hydraIconButton(.glass)
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private func foundAction(_ relation: FoundRelation) -> some View {
        if state.requestSent {
            doneButton("Request sent", icon: .check, iconTint: HydraColors.successText)
        } else {
            switch relation {
            case .friends: doneButton("Already friends", icon: .check, iconTint: HydraColors.successText)
            case .pending: doneButton("Request pending", icon: .clock, iconTint: nil)
            case .unrelated:
                Button(action: onSendRequest) {
                    Label("Send request", hydraIcon: .userPlus).frame(maxWidth: .infinity)
                }
                .hydraButton(.primary)
            }
        }
    }

    private func doneButton(_ title: String, icon: HydraIcon, iconTint: Color?) -> some View {
        Button {} label: {
            Label {
                Text(title)
            } icon: {
                HydraIconImage(icon).foregroundStyle(iconTint ?? HydraColors.muted)
            }
            .frame(maxWidth: .infinity)
        }
        .hydraButton(.outline)
        .allowsHitTesting(false)
    }
}

/// Code input: monospace, case-sensitive, 8 characters, paste action.
private struct FriendCodeField: View {
    let code: String
    let onChange: (String) -> Void
    let onSearch: () -> Void
    let onPaste: () -> Void

    @State private var text: String
    @FocusState private var focused: Bool

    init(code: String, onChange: @escaping (String) -> Void, onSearch: @escaping () -> Void, onPaste: @escaping () -> Void) {
        self.code = code
        self.onChange = onChange
        self.onSearch = onSearch
        self.onPaste = onPaste
        _text = State(initialValue: code)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        HStack(spacing: 0) {
            TextField("", text: $text, prompt: Text(verbatim: "XXXXXXXX").foregroundStyle(HydraColors.disabled))
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .tracking(2)
                .foregroundStyle(HydraColors.muted)
                .tint(HydraColors.muted)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.search)
                .focused($focused)
                .onSubmit(onSearch)
                .accessibilityLabel("Friend code")
                .padding(.leading, 14)
            Button(action: onPaste) {
                Label("Paste from clipboard", hydraIcon: .clipboard)
            }
            .labelStyle(.iconOnly)
            .hydraIconButton(.plain, tint: HydraColors.secondary)
        }
        .frame(minHeight: 48)
        .background(HydraColors.background, in: shape)
        .overlay(shape.strokeBorder(focused ? HydraColors.muted : HydraColors.borderStrong, lineWidth: 1))
        .onChange(of: text) { _, new in
            let sanitized = FriendsViewModel.sanitizeFriendCode(new)
            if sanitized != new {
                text = sanitized
            } else {
                onChange(sanitized)
            }
        }
        // Pasting (or a reset) changes the code from outside.
        .onChange(of: code) { _, new in
            if new != text { text = new }
        }
    }
}

private struct LookupResult: View {
    let lookup: FriendLookup
    let onSeeProfile: (UserSummary) -> Void

    var body: some View {
        switch lookup {
        case .idle:
            EmptyView()
        case .searching:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(HydraColors.secondary)
                Text("Searching…")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
            .frame(minHeight: 24)
            .padding(.top, 12)
        case .notFound:
            Text("User not found")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.errorText)
                .padding(.top, 12)
        case .myself:
            Text("That's your own friend code")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .padding(.top, 12)
        case let .found(user, _):
            FoundUserCard(user: user) { onSeeProfile(user) }
        }
    }
}

private struct FoundUserCard: View {
    let user: UserSummary
    let onClick: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        Button(action: onClick) {
            HStack(spacing: 12) {
                UserAvatar(user: user, size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(user.displayName)
                        .font(HydraFont.bodyLarge.weight(.semibold))
                        .foregroundStyle(HydraColors.muted)
                    Text("See profile")
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                Spacer(minLength: 0)
                HydraIconImage(.chevronRight, size: 18)
                    .foregroundStyle(HydraColors.secondary)
            }
            .padding(12)
            .background(HydraColors.background, in: shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
    }
}
