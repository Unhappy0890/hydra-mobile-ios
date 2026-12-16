import SwiftUI
import UIKit
import HydraDesign
import HydraModel

// Port of Android's `chat/ChatSheets.kt`: a message's actions, the report sheet, the emoji
// picker (sheet and keyboard panel) and "You're leaving Hydra".

// MARK: - Message actions

/// Long press on a message: quick reactions, then Reply and Copy text, and Report for the friend's
/// messages, which works after an unfriend too. Android's `MessageActionsSheet`; on iOS it's the
/// system context menu, with the message lifted as its preview.
struct MessageActionsMenu: ViewModifier {
    let message: ChatMessage
    let actions: MessageActions?

    func body(content: Content) -> some View {
        if let actions {
            content
                .contextMenu { MessageActionsMenuItems(message: message, actions: actions) }
                // The same actions in VoiceOver's Actions rotor (Android's "Message actions" long-click label).
                .accessibilityActions {
                    if actions.canSend {
                        Button("Reply") { actions.onReply() }
                        Button("More reactions") { actions.onMoreReactions() }
                    }
                    if !message.text.isEmpty { Button("Copy text") { actions.onCopy() } }
                    if !message.fromMe { Button("Report message") { actions.onReport() } }
                }
        } else {
            content
        }
    }
}

private struct MessageActionsMenuItems: View {
    let message: ChatMessage
    let actions: MessageActions
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let mine = message.reactions.first { $0.fromMe }?.emoji
        if actions.canSend {
            ControlGroup {
                ForEach(quickReactions, id: \.self) { emoji in
                    // Android closes the sheet on a reaction (`actionsFor = null`), but a
                    // palette's items keep the menu open, toggles and buttons alike, so the
                    // reaction closes it. The one that's yours keeps a selected look: drawn on a
                    // filled circle.
                    Button {
                        actions.onReact(emoji)
                        dismissContextMenus()
                    } label: {
                        if emoji == mine, let selected = selectedReaction(emoji) {
                            Label { Text(emoji) } icon: { selected }
                        } else {
                            Text(emoji)
                        }
                    }
                    .accessibilityLabel("React with \(emoji)")
                    .accessibilityAddTraits(emoji == mine ? .isSelected : [])
                }
                Button("More reactions", systemImage: symbol(.smilePlus)) { actions.onMoreReactions() }
            }
            .controlGroupStyle(.palette)
            .accessibilityLabel("Quick reactions")
            Button("Reply", systemImage: symbol(.reply)) { actions.onReply() }
        }
        if !message.text.isEmpty {
            Button("Copy text", systemImage: symbol(.copy)) { actions.onCopy() }
        }
        if !message.fromMe {
            Button("Report message", systemImage: symbol(.flag)) { actions.onReport() }
        }
    }
}

extension MessageActionsMenuItems {
    /// The reaction that's yours as a picture, the emoji on a filled circle, since a menu draws
    /// a button's label in its own style.
    fileprivate func selectedReaction(_ emoji: String) -> Image? {
        let renderer = ImageRenderer(content:
            Text(emoji)
                .font(.title2)
                .frame(width: 36, height: 36)
                .background(HydraColors.surfaceHighest, in: Circle())
        )
        renderer.scale = displayScale
        return renderer.uiImage.map { Image(uiImage: $0).renderingMode(.original) }
    }
}

/// Closes the open context menu: a palette item doesn't, and SwiftUI has no call for it.
@MainActor
private func dismissContextMenus() {
    func dismiss(in view: UIView) {
        for case let interaction as UIContextMenuInteraction in view.interactions { interaction.dismissMenu() }
        view.subviews.forEach(dismiss(in:))
    }
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
        scene.windows.forEach(dismiss(in:))
    }
}

/// The SF Symbol for a Hydra icon that has one, for system menus.
func symbol(_ icon: HydraIcon) -> String {
    icon.systemName ?? "circle"
}

// MARK: - Report

let reportDetailsMaxLength = 500

/// `text` cut to `limit` UTF-16 units, as Kotlin's `take` counts, without splitting a character.
func cappedUTF16(_ text: String, to limit: Int) -> String {
    guard text.utf16.count > limit else { return text }
    var result = text
    while result.utf16.count > limit { result.removeLast() }
    return result
}

/// Asks why a friend's message is being reported, then sends the report.
struct ReportMessageSheet: View {
    let sending: Bool
    let error: ChatReportResult?
    let onSend: @MainActor (ChatReportReason, String) -> Void
    let onEdit: @MainActor () -> Void
    let onDismiss: @MainActor () -> Void

    @State private var reason: ChatReportReason?
    @State private var details = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Why are you reporting this?")
                        .font(HydraFont.bodySmall.weight(.semibold))
                        .foregroundStyle(HydraColors.secondary)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 8)
                    VStack(spacing: 0) {
                        ForEach(Array(ChatReportReason.allCases.enumerated()), id: \.element) { index, option in
                            if index > 0 { HydraDivider().padding(.leading, 16) }
                            ReasonRow(label: reasonLabel(option), selected: option == reason) {
                                reason = option
                                onEdit()
                            }
                        }
                    }
                    .background(HydraColors.divider, in: .rect(cornerRadius: 22, style: .continuous))
                    .disabled(sending)

                    HStack {
                        Text("Details (optional)")
                            .font(HydraFont.bodySmall.weight(.semibold))
                            .foregroundStyle(HydraColors.secondary)
                        Spacer()
                        Text(verbatim: "\(details.utf16.count) / \(reportDetailsMaxLength)")
                            .font(.caption)
                            .foregroundStyle(HydraColors.secondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                    TextField("Anything that helps moderators understand", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                        .textInputAutocapitalization(.sentences)
                        .font(HydraFont.body)
                        .foregroundStyle(HydraColors.muted)
                        .tint(HydraColors.muted)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(HydraColors.divider, in: .rect(cornerRadius: 22, style: .continuous))
                        .disabled(sending)
                        .onChange(of: details) { _, text in
                            let capped = cappedUTF16(text, to: reportDetailsMaxLength)
                            if capped != text { details = capped }
                            onEdit()
                        }

                    if let error {
                        Label(
                            error == .rateLimited
                                ? "You've reached the report limit. Try again in a little while."
                                : "Couldn't send the report. Try again.",
                            hydraIcon: .alertCircle
                        )
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.errorText)
                        .padding(.horizontal, 4)
                        .padding(.top, 12)
                        .accessibilityAddTraits(.updatesFrequently)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Report message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: symbol(.close)) { onDismiss() }
                        .disabled(sending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if sending {
                        ProgressView().tint(HydraColors.muted)
                    } else {
                        Button("Send report", systemImage: symbol(.flag)) {
                            if let reason { onSend(reason, details) }
                        }
                        .tint(HydraColors.muted)
                        .disabled(reason == nil || error == .rateLimited)
                    }
                }
            }
        }
        // Typed details would be lost to a stray swipe while it sends.
        .interactiveDismissDisabled(sending)
        .presentationDetents([.large])
    }
}

private struct ReasonRow: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(label)
                    .font(HydraFont.bodyLarge)
                    .foregroundStyle(HydraColors.body)
                Spacer()
                if selected {
                    Image(systemName: symbol(.check))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(HydraColors.muted)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private func reasonLabel(_ reason: ChatReportReason) -> String {
    switch reason {
    case .harassment: "Harassment"
    case .scam: "Scam or phishing"
    case .sexualContent: "Sexual content"
    case .hate: "Hate speech"
    case .selfHarm: "Self-harm"
    case .personalInformation: "Personal information"
    case .other: "Other"
    }
}

// MARK: - Emoji

/// The full emoji picker, for a reaction or for the message being written.
struct EmojiPickerSheet: View {
    let title: String
    let recent: [String]
    let selected: String?
    let onPick: @MainActor (String) -> Void
    let onDismiss: @MainActor () -> Void

    var body: some View {
        NavigationStack {
            EmojiPicker(recent: recent, selected: selected, onPick: onPick, searchable: true)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Go back", systemImage: symbol(.close)) { onDismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// The emoji picker in the keyboard's place, below the composer.
struct EmojiPanel: View {
    let recent: [String]
    let onPick: @MainActor (String) -> Void

    var body: some View {
        EmojiPicker(recent: recent, selected: nil, onPick: onPick, searchable: false)
            .background(HydraColors.surfaceLow.ignoresSafeArea(edges: .bottom))
    }
}

private struct EmojiPicker: View {
    let recent: [String]
    let selected: String?
    let onPick: @MainActor (String) -> Void
    let searchable: Bool

    @State private var query = ""
    @State private var category = EmojiCategory.recent
    @ScaledMetric(relativeTo: .title) private var emojiSize: CGFloat = 26

    private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    private var shown: [EmojiEntry] {
        if !search.isEmpty { return allEmoji.filter { $0.name.contains(search) } }
        if category == .recent { return recent.map(emojiEntry) }
        return emojiCatalog[category] ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            if searchable {
                HydraSearchField(text: $query, prompt: "Search emoji", clearLabel: "Clear search")
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            if search.isEmpty {
                HStack(spacing: 0) {
                    ForEach(EmojiCategory.allCases, id: \.self) { entry in
                        CategoryTab(category: entry, active: entry == category) {
                            if entry != category { HydraHaptics.tap() }
                            category = entry
                        }
                    }
                }
                .padding(.horizontal, 8)
                HydraDivider(color: HydraColors.border)
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 8), spacing: 0) {
                    Section {
                        ForEach(shown, id: \.char) { entry in
                            Button { onPick(entry.char) } label: {
                                Text(entry.char)
                                    .font(.system(size: emojiSize))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(entry.char == selected ? HydraColors.indicator : .clear, in: .rect(cornerRadius: 8, style: .continuous))
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(entry.name)
                            .accessibilityAddTraits(entry.char == selected ? .isSelected : [])
                        }
                    } header: {
                        Text(search.isEmpty ? categoryLabel(category) : "Search results")
                            .textCase(.uppercase)
                            .font(HydraFont.overline)
                            .tracking(HydraFont.Tracking.overline)
                            .foregroundStyle(HydraColors.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 6)
                            .padding(.top, 12)
                            .padding(.bottom, 8)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                .padding(.horizontal, 12)
                if shown.isEmpty {
                    VStack(spacing: 4) {
                        Text("No emoji found")
                            .font(HydraFont.titleSmall)
                            .foregroundStyle(HydraColors.muted)
                        Text("Nothing matches “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”. Try a shorter word.")
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 48)
                    .padding(.horizontal, 24)
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
    }
}

private struct CategoryTab: View {
    let category: EmojiCategory
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HydraIconImage(categoryIcon(category))
                .font(.body)
                .foregroundStyle(active ? HydraColors.muted : HydraColors.placeholder)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(alignment: .bottom) {
                    if active { HydraColors.muted.frame(height: 2) }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(categoryLabel(category))
        .accessibilityAddTraits(active ? [.isSelected, .isButton] : .isButton)
    }
}

private func categoryLabel(_ category: EmojiCategory) -> String {
    switch category {
    case .recent: "Recent"
    case .people: "Smileys & people"
    case .nature: "Animals, nature & food"
    case .activity: "Activities & games"
    case .travel: "Travel & places"
    case .objects: "Objects"
    case .symbols: "Symbols"
    }
}

private func categoryIcon(_ category: EmojiCategory) -> HydraIcon {
    switch category {
    case .recent: .clock
    case .people: .smile
    case .nature: .globe
    case .activity: .gamepad
    case .travel: .pin
    case .objects: .image
    case .symbols: .heart
    }
}

// MARK: - Leaving Hydra

/// "You're leaving Hydra" before a friend's link opens in the browser, as on desktop.
struct LeavingHydraSheet: View {
    let url: String
    let onOpen: @MainActor (_ trustHost: Bool) -> Void
    let onDismiss: @MainActor () -> Void

    @State private var trust = false
    @State private var height: CGFloat = 480

    var body: some View {
        let host = linkHost(url)
        let secure = url.lowercased().hasPrefix("https://")
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    let tile = RoundedRectangle(cornerRadius: 14, style: .continuous)
                    HydraIconImage(.hydraLogo, size: 32)
                        .foregroundStyle(HydraColors.muted)
                        .frame(width: 56, height: 56)
                        .background(HydraColors.surfaceHigh, in: tile)
                        .overlay(tile.strokeBorder(HydraColors.border, lineWidth: 1))
                        .padding([.trailing, .bottom], 6)
                    Image(systemName: symbol(.alertTriangle))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(HydraColors.background)
                        .frame(width: 20, height: 20)
                        .background(secure ? HydraColors.muted : HydraColors.warning, in: Circle())
                        .padding(2)
                        .background(HydraColors.surfaceLow, in: Circle())
                }
                .accessibilityHidden(true)
                Text("You're leaving Hydra")
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .padding(.top, 16)
                    .padding(.bottom, 4)
                Text("This link opens in your web browser.")
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 4) {
                Label(secure ? "Secure connection" : "Not secure", hydraIcon: secure ? .lock : .unlock)
                    .font(HydraFont.labelMedium)
                    .foregroundStyle(secure ? HydraColors.successText : HydraColors.warning)
                Text(host)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                Text(url)
                    .font(.caption)
                    .foregroundStyle(HydraColors.placeholder)
                    .lineLimit(3)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(HydraColors.divider, in: .rect(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 16)
            .padding(.top, 20)

            Text(secure
                ? "Links from friends can lead anywhere. Only continue if you trust this site."
                : "This site doesn't use a secure connection. Anything you enter there can be seen by others on your network.")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 12)

            if secure {
                Toggle(isOn: $trust) {
                    Text("Don't ask again for \(Text(host).bold().foregroundStyle(HydraColors.muted))")
                }
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.body)
                .hydraToggleStyle()
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .frame(minHeight: 48)
            }

            HStack(spacing: 12) {
                Button("Go back") { onDismiss() }
                    .hydraButton(.outline)
                    .frame(maxWidth: .infinity)
                Button(secure ? "Open link" : "Open anyway", systemImage: symbol(.externalLink)) { onOpen(secure && trust) }
                    .hydraButton(.primary)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)
        }
        .padding(.top, 28)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}
