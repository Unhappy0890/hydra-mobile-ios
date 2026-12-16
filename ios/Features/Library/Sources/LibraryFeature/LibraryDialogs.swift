import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let retroAchievementsResetURL = URL(string: "https://retroachievements.org/settings#resettable-game-select")!
private let maxHours = 10_000

/// Hydra's dialog frame, shown as a sheet where Android shows a dialog: these ask for input or
/// carry extra controls, which a system alert can't hold. Title, content, then Cancel and the
/// action.
struct LibraryFormSheet<Content: View>: View {
    let title: String
    let confirmLabel: String
    var confirmEnabled = true
    var destructive = false
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(title)
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                content
                HStack(spacing: 12) {
                    Button("Cancel", action: onDismiss).hydraButton(.outline).frame(maxWidth: .infinity)
                    Button(confirmLabel, action: onConfirm)
                        .hydraButton(destructive ? .danger : .primary)
                        .disabled(!confirmEnabled)
                        .frame(maxWidth: .infinity)
                }
                .padding(.top, 6)
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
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
                FieldLabel("Collection name")
                TextField("Enter collection name", text: $text, prompt: Text("Enter collection name").foregroundStyle(HydraColors.placeholder))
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
                    Text("\(text.count)/\(collectionNameMaxLength)")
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
            error = "Collection name is required"
        } else if !initialName.isEmpty && name == initialName.trimmingCharacters(in: .whitespacesAndNewlines) {
            onDismiss()
        } else if takenNames.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            error = "Collection name already in use"
        } else {
            busy = true
            Task {
                let result = await onSubmit(name)
                busy = false
                if result == .nameInUse { error = "Collection name already in use" } else { onDismiss() }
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
            title: "Are you sure?",
            confirmLabel: "Reset achievements",
            confirmEnabled: !game.usesRetroAchievements || resetOnRetroAchievements,
            destructive: true,
            onConfirm: onConfirm,
            onDismiss: onDismiss
        ) {
            Text(isSteam || isEpic
                ? "Only Hydra achievements for \(title) will be reset. Their associated souvenirs will also be permanently deleted."
                : "Resetting all achievements for \(title) will also permanently delete all associated souvenirs.")
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
            if game.usesRetroAchievements {
                Text("Reset the achievements on RetroAchievements first, otherwise they will sync back to Hydra.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.body)
                Button { openURL(retroAchievementsResetURL) } label: {
                    Label("Open RetroAchievements Website", hydraIcon: .externalLink)
                }
                .hydraButton(.text)
                CheckRow(
                    label: "I have already reset the achievements for this game on RetroAchievements",
                    checked: resetOnRetroAchievements,
                    onToggle: { resetOnRetroAchievements.toggle() }
                )
            }
            if isSteam {
                NoteBox(icon: .info, text: "Steam achievements are managed by Steam and cannot be deleted in Hydra. They will not be affected by this reset.")
            }
            if isEpic {
                NoteBox(icon: .info, text: "Epic achievements are managed by Epic Games and cannot be deleted in Hydra. They will not be affected by this reset.")
            }
        }
    }
}

struct ResetPlaytimeDialog: View {
    let game: LibraryGame
    let onConfirm: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        LibraryFormSheet(title: "Reset playtime", confirmLabel: "Reset playtime", destructive: true, onConfirm: onConfirm, onDismiss: onDismiss) {
            Text("Are you sure you want to reset the playtime for \(game.game.title)? This will set your playtime to zero and remove the manually updated tag. This action cannot be undone.")
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
            if game.importedPlaytimeMinutes > 0 {
                Text("This resets Hydra playtime only (\(hoursAndMinutes(game.hydraPlaytimeMinutes))). Steam and Epic keep the time they report.")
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
            title: "Update playtime",
            confirmLabel: "Update playtime",
            confirmEnabled: !hours.isEmpty || !minutes.isEmpty,
            onConfirm: { onSubmit(total) },
            onDismiss: onDismiss
        ) {
            Text("Manually update the playtime for \(game.game.title)").font(HydraFont.body).foregroundStyle(HydraColors.secondary)
            HStack(spacing: 12) {
                numberField("hours", $hours, digits: 5, limit: maxHours)
                numberField("minutes", $minutes, digits: 2, limit: 59)
            }
            if game.importedPlaytimeMinutes > 0 {
                Text("This changes Hydra playtime only. Steam and Epic keep the time they report.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                PlaytimeBreakdown(game: game, hydraMinutes: total)
            }
            NoteBox(
                icon: .alertTriangle,
                text: "Your hours will be marked as manually updated. You can only remove this tag by resetting the game's playtime.",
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
            row(.hydraLogo, "Hydra", hydraMinutes)
            if game.steamPlaytimeMinutes > 0 { row(.steamLibrary, "Steam", game.steamPlaytimeMinutes) }
            if game.epicPlaytimeMinutes > 0 { row(.epicLogo, "Epic", game.epicPlaytimeMinutes) }
            HydraDivider(color: HydraColors.borderStrong)
            row(.clock, "Total", hydraMinutes + game.importedPlaytimeMinutes, total: true)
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
            Text(String(format: "%dh %02dm", minutes / 60, minutes % 60))
                .font(HydraFont.body.weight(total ? .bold : .semibold))
                .foregroundStyle(HydraColors.muted)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

func hoursAndMinutes(_ totalMinutes: Int) -> String {
    "\(totalMinutes / 60) hours \(totalMinutes % 60) minutes"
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
