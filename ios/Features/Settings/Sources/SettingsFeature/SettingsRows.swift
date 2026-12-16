import SwiftUI
import HydraDesign

/// Icon, title, optional subtitle and trailing value: the content of every settings row
/// (Android's `SettingsRow`). Navigation, menu and toggle rows wrap it.
struct SettingsRowLabel: View {
    let icon: HydraIcon
    let title: String
    var subtitle: String?
    var trailingText: String?

    var body: some View {
        HStack(spacing: 16) {
            HydraIconImage(icon, size: 20)
                .foregroundStyle(HydraColors.body)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(HydraFont.bodyLarge).foregroundStyle(HydraColors.muted)
                if let subtitle {
                    Text(subtitle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
            }
            Spacer(minLength: 8)
            if let trailingText {
                Text(trailingText).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
            }
        }
        .padding(.vertical, subtitle == nil ? 4 : 6)
        .contentShape(.rect)
    }
}

/// A row that opens `route` (the system draws the chevron).
struct SettingsLinkRow<Value: Hashable>: View {
    let icon: HydraIcon
    let title: String
    var subtitle: String?
    var trailingText: String?
    let value: Value

    var body: some View {
        NavigationLink(value: value) {
            SettingsRowLabel(icon: icon, title: title, subtitle: subtitle, trailingText: trailingText)
        }
    }
}

/// A row that runs an action. `trailingIcon` marks what it does (a chevron, or the external-link arrow).
struct SettingsActionRow: View {
    let icon: HydraIcon
    let title: String
    var subtitle: String?
    var trailingIcon: HydraIcon = .chevronRight
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                SettingsRowLabel(icon: icon, title: title, subtitle: subtitle)
                HydraIconImage(trailingIcon, size: 14, relativeTo: .footnote)
                    .foregroundStyle(HydraColors.secondary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Android's `SettingsSwitchRow`: the whole row toggles.
struct SettingsSwitchRow: View {
    let icon: HydraIcon
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            SettingsRowLabel(icon: icon, title: title, subtitle: subtitle)
        }
        .hydraToggleStyle()
    }
}

/// Android's `ChoiceDialog` as a menu: the current choice shows on the trailing edge and the
/// options open from the row, with a check on the selected one.
struct SettingsChoiceRow<Choice: Hashable>: View {
    let icon: HydraIcon
    let title: String
    var subtitle: String?
    var trailingText: String?
    let options: [(Choice, String)]
    let current: Choice?
    let onSelect: (Choice) -> Void

    var body: some View {
        Menu {
            Picker(title, selection: Binding(get: { current }, set: { if let choice = $0 { onSelect(choice) } })) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index].1).tag(Optional(options[index].0))
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 8) {
                SettingsRowLabel(icon: icon, title: title, subtitle: subtitle, trailingText: trailingText)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(HydraColors.secondary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(trailingText ?? subtitle ?? "")
    }
}

extension View {
    /// The settings list look: Hydra background, cards on `surfaceLow`, hairline separators.
    func settingsListStyle() -> some View {
        scrollContentBackground(.hidden)
            .background(HydraColors.background)
            .listRowSeparatorTint(HydraColors.divider)
            .tint(HydraColors.muted)
    }

    func settingsRowBackground() -> some View {
        listRowBackground(HydraColors.surfaceLow)
    }
}
