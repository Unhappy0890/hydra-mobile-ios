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
    /// Bumped on each copy: the button shows a check for a moment. The list's toast would sit
    /// under this sheet, and iOS, unlike Android 13+, shows nothing of its own on copy.
    @State private var copies = 0
    @State private var showCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add friend", bundle: #bundle)
                .font(HydraFont.sheetTitle)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
            Text("Ask your friend for their 8-character friend code.", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .padding(.top, 4)

            Text("Friend code", bundle: #bundle)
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
                Text("or share yours", bundle: #bundle)
                    .font(HydraFont.labelMedium.weight(.regular))
                    .foregroundStyle(HydraColors.secondary)
                    .fixedSize()
                HydraDivider()
            }
            .padding(.top, 24)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your friend code", bundle: #bundle)
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                    Text(myFriendCode)
                        .font(.system(.title3, design: .monospaced).weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(HydraColors.muted)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 0)
                Button {
                    onCopyCode()
                    HydraHaptics.success()
                    copies += 1
                } label: {
                    Label(showCopied ? String(localized: "Friend code copied", bundle: #bundle) : String(localized: "Copy friend code", bundle: #bundle), hydraIcon: showCopied ? .check : .copy)
                        .contentTransition(.symbolEffect(.replace))
                }
                .labelStyle(.iconOnly)
                .hydraIconButton(.glass)
                .task(id: copies) {
                    guard copies > 0 else { return }
                    showCopied = true
                    AccessibilityNotification.Announcement(String(localized: "Friend code copied", bundle: #bundle)).post()
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { showCopied = false }
                }
                ShareLink(item: String(localized: "Add me on Hydra! My friend code is \(myFriendCode)", bundle: #bundle)) {
                    Label(String(localized: "Share friend code", bundle: #bundle), hydraIcon: .share)
                }
                .labelStyle(.iconOnly)
                .hydraIconButton(.glass)
            }
            .padding(.top, 16)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .fittedSheet()
        // A full code that matches nobody answers no, like a wrong answer; a sent request answers
        // yes. Only changes count, so coming back to a sheet that already shows a result stays quiet.
        .onChange(of: state.lookup == .notFound) { _, notFound in
            if notFound { HydraHaptics.error() }
        }
        .onChange(of: state.requestSent) { _, sent in
            if sent { HydraHaptics.success() }
        }
    }

    /// The button under a found user, by Android's precedence: a request just sent, then the relation.
    static func actionTitle(requestSent: Bool, relation: FoundRelation) -> String {
        if requestSent { return String(localized: "Friend request sent", bundle: #bundle) }
        switch relation {
        case .friends: return String(localized: "Already friends", bundle: #bundle)
        case .pending: return String(localized: "Request pending", bundle: #bundle)
        case .unrelated: return String(localized: "Send request", bundle: #bundle)
        }
    }

    @ViewBuilder
    private func foundAction(_ relation: FoundRelation) -> some View {
        let title = Self.actionTitle(requestSent: state.requestSent, relation: relation)
        if state.requestSent || relation == .friends {
            doneButton(title, icon: .check, iconTint: HydraColors.successText)
        } else if relation == .pending {
            doneButton(title, icon: .clock, iconTint: nil)
        } else {
            Button(action: onSendRequest) {
                Label(title, hydraIcon: .userPlus).frame(maxWidth: .infinity)
            }
            .hydraButton(.primary)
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
                .font(HydraFont.mono)
                .tracking(2)
                .foregroundStyle(HydraColors.muted)
                .tint(HydraColors.muted)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.search)
                .focused($focused)
                .onSubmit(onSearch)
                .accessibilityLabel(String(localized: "Friend code", bundle: #bundle))
                .padding(.leading, 14)
            Button(action: onPaste) {
                Label(String(localized: "Paste from clipboard", bundle: #bundle), hydraIcon: .clipboard)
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
        #if DEBUG
        .task { if DebugOpen.contains("friends.addFriend.keyboard") { focused = true } }
        #endif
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
                Text("Searching…", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
            .frame(minHeight: 24)
            .padding(.top, 12)
        case .notFound:
            Text("User not found", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.errorText)
                .padding(.top, 12)
        case .myself:
            Text("That's your own friend code", bundle: #bundle)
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
                    Text("See profile", bundle: #bundle)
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
