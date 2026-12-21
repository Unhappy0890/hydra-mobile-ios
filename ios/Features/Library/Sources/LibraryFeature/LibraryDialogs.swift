import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let retroAchievementsResetURL = URL(string: "https://retroachievements.org/settings#resettable-game-select")!
private let maxHours = 10_000

/// Hydra's dialog frame, shown as a sheet where Android shows a dialog: these ask for input or
/// carry extra controls, which a system alert can't hold. Icon, title, content, then Cancel and
/// the action.
struct LibraryFormSheet<Content: View>: View {
    let title: String
    let confirmLabel: String
    var confirmEnabled = true
    var destructive = false
    /// Android's dialog icon, red when the action is destructive.
    var icon: HydraIcon?
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let icon {
                    HydraIconImage(icon, size: 24)
                        .foregroundStyle(destructive ? HydraColors.errorText : HydraColors.body)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                content
                // Side by side in equal halves while both labels fit on one line; stacked
                // otherwise ("Reset achievements", or any label at the largest text sizes).
                ViewThatFits(in: .horizontal) {
                    EqualWidthRow(spacing: 12) { cancelButton; confirmButton }
                    // Stacked, the action goes on top and Cancel last, as in an iOS alert.
                    VStack(spacing: 10) { confirmButton; cancelButton }
                }
                .padding(.top, 6)
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var cancelButton: some View {
        Button(action: onDismiss) { Text("Cancel", bundle: #bundle).lineLimit(1).frame(maxWidth: .infinity) }
            .hydraButton(.outline)
    }

    private var confirmButton: some View {
        Button(action: onConfirm) { Text(confirmLabel).lineLimit(1).frame(maxWidth: .infinity) }
            .hydraButton(destructive ? .danger : .primary)
            .disabled(!confirmEnabled)
    }
}

/// Children side by side in equal widths. Its ideal width is the widest child's times the count,
/// so `ViewThatFits` moves on to a stack as soon as any label would be cut in its half.
struct EqualWidthRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let gaps = spacing * CGFloat(subviews.count - 1)
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? (ideal.map(\.width).max() ?? 0) * CGFloat(subviews.count) + gaps
        let cell = ProposedViewSize(width: (width - gaps) / CGFloat(subviews.count), height: nil)
        let height = subviews.map { $0.sizeThatFits(cell).height }.max() ?? 0
        if proposal.width != nil, let widest = ideal.map(\.width).max(), widest * CGFloat(subviews.count) + gaps > width {
            // Too narrow for every label on one line: report the ideal so ViewThatFits skips it.
            return CGSize(width: widest * CGFloat(subviews.count) + gaps, height: height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let cellWidth = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        for (index, subview) in subviews.enumerated() {
            let x = bounds.minX + CGFloat(index) * (cellWidth + spacing)
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: cellWidth, height: bounds.height))
        }
    }
}

private struct FieldLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(HydraFont.labelMedium).foregroundStyle(HydraColors.secondary) }
}

/// Hydra text field (desktop components/text-field) sized for dialogs.
private struct DialogFieldBackground: ViewModifier {
    var isError = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        content
            .font(HydraFont.body)
            .foregroundStyle(HydraColors.muted)
            .tint(HydraColors.muted)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(HydraColors.background, in: shape)
            .overlay(shape.strokeBorder(isError ? HydraColors.errorText : HydraColors.borderStrong, lineWidth: 1))
    }
}

/// Create or rename a collection, like the desktop's modal: 60 characters at most, "required"
/// and "already in use" shown under the field. `initialName` set means renaming, where an
/// unchanged name just closes.
struct CollectionNameDialog: View {
    let title: String
    let description: String
    let confirmLabel: String
    let busyLabel: String
    let takenNames: [String]
    let onSubmit: (String) async -> CollectionResult
    let onDismiss: () -> Void
    var initialName = ""

    @State private var text: String
    @State private var error: String?
    @State private var busy = false
    @FocusState private var focused: Bool

    init(
        title: String, description: String, confirmLabel: String, busyLabel: String, takenNames: [String],
        onSubmit: @escaping (String) async -> CollectionResult, onDismiss: @escaping () -> Void, initialName: String = ""
    ) {
        self.title = title
        self.description = description
        self.confirmLabel = confirmLabel
        self.busyLabel = busyLabel
        self.takenNames = takenNames
        self.onSubmit = onSubmit
        self.onDismiss = onDismiss
        self.initialName = initialName
        _text = State(initialValue: initialName)
    }

    var body: some View {
        LibraryFormSheet(
            title: title,
            confirmLabel: busy ? busyLabel : confirmLabel,
            confirmEnabled: !text.isEmpty && !busy,
            onConfirm: submit,
            onDismiss: onDismiss
        ) {
            Text(description).font(HydraFont.body).foregroundStyle(HydraColors.secondary)
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(String(localized: "Collection name", bundle: #bundle))
                TextField(String(localized: "Enter collection name", bundle: #bundle), text: $text, prompt: Text("Enter collection name", bundle: #bundle).foregroundStyle(HydraColors.placeholder))
                    .modifier(DialogFieldBackground(isError: error != nil))
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .focused($focused)
                    .onSubmit(submit)
                    .onChange(of: text) {
                        if text.count > collectionNameMaxLength { text = String(text.prefix(collectionNameMaxLength)) }
                        error = nil
                    }
                HStack(spacing: 8) {
                    Text(error ?? "")
                        .font(HydraFont.labelMedium.weight(.medium))
                        .foregroundStyle(HydraColors.errorText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: "\(text.count)/\(collectionNameMaxLength)")
                        .font(HydraFont.labelMedium)
                        .foregroundStyle(HydraColors.placeholder)
                }
            }
        }
        .task { focused = true }
    }

    private func submit() {
        if busy { return }
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            error = String(localized: "Collection name is required", bundle: #bundle)
        } else if !initialName.isEmpty && name == initialName.trimmingCharacters(in: .whitespacesAndNewlines) {
            onDismiss()
        } else if takenNames.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            error = String(localized: "Collection name already in use", bundle: #bundle)
        } else {
            busy = true
            Task {
                let result = await onSubmit(name)
                busy = false
                if result == .nameInUse { error = String(localized: "Collection name already in use", bundle: #bundle) } else { onDismiss() }
            }
        }
    }
}

/// A checkbox row, tappable across its width.
struct CheckRow: View {
    let label: String
    let checked: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(checked ? HydraColors.muted : HydraColors.disabled)
                Text(label).font(HydraFont.body).foregroundStyle(HydraColors.body).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? [.isSelected, .isToggle] : [.isToggle])
    }
}

private struct NoteBox: View {
    let icon: HydraIcon
    let text: String
    var tint = HydraColors.secondary

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        HStack(alignment: .top, spacing: 10) {
            HydraIconImage(icon, size: 18).foregroundStyle(tint)
            Text(text).font(HydraFont.bodySmall).foregroundStyle(HydraColors.body)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: shape)
        .overlay(shape.strokeBorder(tint.opacity(0.3), lineWidth: 1))
    }
}

/// The desktop's reset-achievements modal: classics need a RetroAchievements reset first, and
/// Steam's and Epic's own achievements stay.
struct ResetAchievementsDialog: View {
    let game: LibraryGame
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    @State private var resetOnRetroAchievements = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        let isSteam = game.memberIds.contains { $0.hasPrefix("steam:") }
        let isEpic = game.memberIds.contains { $0.hasPrefix("\(LibraryGame.epicShop):") }
        let title = game.game.title
        LibraryFormSheet(
            title: String(localized: "Are you sure?", bundle: #bundle),
            confirmLabel: String(localized: "Reset achievements", bundle: #bundle),
            confirmEnabled: !game.usesRetroAchievements || resetOnRetroAchievements,
            destructive: true,
            icon: .trophy,
            onConfirm: onConfirm,
            onDismiss: onDismiss
        ) {
            Text(isSteam || isEpic
                ? String(localized: "Only Hydra achievements for \(title) will be reset. Their associated souvenirs will also be permanently deleted.", bundle: #bundle)
                : String(localized: "Resetting all achievements for \(title) will also permanently delete all associated souvenirs.", bundle: #bundle))
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
            if game.usesRetroAchievements {
                Text("Reset the achievements on RetroAchievements first, otherwise they will sync back to Hydra.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.body)
                Button { openURL(retroAchievementsResetURL) } label: {
                    Label(String(localized: "Open RetroAchievements Website", bundle: #bundle), hydraIcon: .externalLink)
                }
                .hydraButton(.text)
                CheckRow(
                    label: String(localized: "I have already reset the achievements for this game on RetroAchievements", bundle: #bundle),
                    checked: resetOnRetroAchievements,
                    onToggle: { resetOnRetroAchievements.toggle() }
                )
            }
            if isSteam {
                NoteBox(icon: .info, text: String(localized: "Steam achievements are managed by Steam and cannot be deleted in Hydra. They will not be affected by this reset.", bundle: #bundle))
            }
            if isEpic {
                NoteBox(icon: .info, text: String(localized: "Epic achievements are managed by Epic Games and cannot be deleted in Hydra. They will not be affected by this reset.", bundle: #bundle))
            }
        }
    }
}

struct ResetPlaytimeDialog: View {
    let game: LibraryGame
    let onConfirm: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        LibraryFormSheet(title: String(localized: "Reset playtime", bundle: #bundle), confirmLabel: String(localized: "Reset playtime", bundle: #bundle), destructive: true, icon: .history, onConfirm: onConfirm, onDismiss: onDismiss) {
            Text("Are you sure you want to reset the playtime for \(game.game.title)? This will set your playtime to zero and remove the manually updated tag. This action cannot be undone.", bundle: #bundle)
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
            if game.importedPlaytimeMinutes > 0 {
                Text("This resets Hydra playtime only (\(hoursAndMinutes(game.hydraPlaytimeMinutes))). Steam and Epic keep the time they report.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.placeholder)
                PlaytimeBreakdown(game: game, hydraMinutes: 0)
            }
        }
    }
}

/// Hours and minutes of Hydra's share; Steam's and Epic's shares stay as the stores report them.
struct UpdatePlaytimeDialog: View {
    let game: LibraryGame
    let onSubmit: (Int) -> Void
    let onDismiss: () -> Void
    @State private var hours: String
    @State private var minutes: String

    init(game: LibraryGame, onSubmit: @escaping (Int) -> Void, onDismiss: @escaping () -> Void) {
        self.game = game
        self.onSubmit = onSubmit
        self.onDismiss = onDismiss
        let start = game.hydraPlaytimeMinutes
        _hours = State(initialValue: start > 0 ? String(start / 60) : "")
        _minutes = State(initialValue: start > 0 ? String(start % 60) : "")
    }

    private var total: Int { (Int(hours) ?? 0) * 60 + (Int(minutes) ?? 0) }

    var body: some View {
        LibraryFormSheet(
            title: String(localized: "Update playtime", bundle: #bundle),
            confirmLabel: String(localized: "Update playtime", bundle: #bundle),
            confirmEnabled: !hours.isEmpty || !minutes.isEmpty,
            onConfirm: { onSubmit(total) },
            onDismiss: onDismiss
        ) {
            Text("Manually update the playtime for \(game.game.title)", bundle: #bundle).font(HydraFont.body).foregroundStyle(HydraColors.secondary)
            HStack(spacing: 12) {
                numberField(String(localized: "hours", bundle: #bundle), $hours, digits: 5, limit: maxHours)
                numberField(String(localized: "minutes", bundle: #bundle), $minutes, digits: 2, limit: 59)
            }
            if game.importedPlaytimeMinutes > 0 {
                Text("This changes Hydra playtime only. Steam and Epic keep the time they report.", bundle: #bundle)
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                PlaytimeBreakdown(game: game, hydraMinutes: total)
            }
            NoteBox(
                icon: .alertTriangle,
                text: String(localized: "Your hours will be marked as manually updated. You can only remove this tag by resetting the game's playtime.", bundle: #bundle),
                tint: HydraColors.warning
            )
        }
    }

    /// The desktop caps the total at 10,000 hours.
    private func numberField(_ label: String, _ value: Binding<String>, digits: Int, limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(label)
            TextField("", text: value)
                .keyboardType(.numberPad)
                .modifier(DialogFieldBackground())
                .onChange(of: value.wrappedValue) {
                    let digitsOnly = String(value.wrappedValue.filter(\.isNumber).prefix(digits))
                    let clamped = (Int(digitsOnly) ?? 0) > limit ? String(limit) : digitsOnly
                    if clamped != value.wrappedValue { value.wrappedValue = clamped }
                }
                .accessibilityLabel(label)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The desktop's playtime breakdown: Hydra's time as it will be (`hydraMinutes`), each store's
/// time, which Hydra never changes, and the total they add up to.
private struct PlaytimeBreakdown: View {
    let game: LibraryGame
    let hydraMinutes: Int

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous)
        VStack(spacing: 0) {
            row(.hydraLogo, String(localized: "Hydra", bundle: #bundle), hydraMinutes)
            if game.steamPlaytimeMinutes > 0 { row(.steamLibrary, String(localized: "Steam", bundle: #bundle), game.steamPlaytimeMinutes) }
            if game.epicPlaytimeMinutes > 0 { row(.epicLogo, String(localized: "Epic", bundle: #bundle), game.epicPlaytimeMinutes) }
            HydraDivider(color: HydraColors.borderStrong)
            row(.clock, String(localized: "Total", bundle: #bundle), hydraMinutes + game.importedPlaytimeMinutes, total: true)
        }
        .background(HydraColors.surfaceLow, in: shape)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
    }

    private func row(_ icon: HydraIcon, _ label: String, _ minutes: Int, total: Bool = false) -> some View {
        HStack(spacing: 10) {
            HydraIconImage(icon, size: 16).foregroundStyle(total ? HydraColors.muted : HydraColors.secondary)
            Text(label)
                .font(total ? HydraFont.body.weight(.semibold) : HydraFont.body)
                .foregroundStyle(total ? HydraColors.muted : HydraColors.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(String(localized: "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m", bundle: #bundle))
                .font(HydraFont.body.weight(total ? .bold : .semibold))
                .foregroundStyle(HydraColors.muted)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

func hoursAndMinutes(_ totalMinutes: Int) -> String {
    String(localized: "\(totalMinutes / 60) hours \(totalMinutes % 60) minutes", bundle: #bundle)
}

// MARK: - Previews

private var storeGame: LibraryGame {
    var game = FakeData.libraryGames[0]
    game.steamPlaytimeMinutes = 1_200
    game.epicPlaytimeMinutes = 300
    game.playtimeMinutes = 1_800
    game.hasManuallyUpdatedPlaytime = true
    return game
}

#Preview("Create collection") {
    CollectionNameDialog(
        title: "Create collection", description: "Create a new collection to organize your games", confirmLabel: "Create",
        busyLabel: "Creating…", takenNames: ["RPGs"], onSubmit: { _ in .saved(collection: FakeData.collections[0]) }, onDismiss: {}
    )
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}

#Preview("Update playtime") {
    UpdatePlaytimeDialog(game: storeGame, onSubmit: { _ in }, onDismiss: {})
        .background(HydraColors.background)
        .preferredColorScheme(.dark)
}

#Preview("Reset playtime") {
    ResetPlaytimeDialog(game: storeGame, onConfirm: {}, onDismiss: {})
        .background(HydraColors.background)
        .preferredColorScheme(.dark)
}

#Preview("Reset achievements, classic") {
    ResetAchievementsDialog(game: FakeData.libraryGames[3], onConfirm: {}, onDismiss: {})
        .background(HydraColors.background)
        .preferredColorScheme(.dark)
}
