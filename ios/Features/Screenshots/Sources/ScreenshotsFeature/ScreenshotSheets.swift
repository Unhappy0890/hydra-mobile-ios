import SwiftUI
import HydraDesign
import HydraModel

private let descriptionMax = 200
private let gameTitleMax = 100
private let reportDescriptionMax = 255

/// Edit your own screenshot: description, visibility, spoiler, comments and (for a custom game)
/// its title. Save is on only once something differs.
struct ScreenshotSettingsSheet: View {
    let screenshot: Screenshot
    let commentsFeature: Bool
    let onDismiss: () -> Void
    let onSave: (ScreenshotEdit) -> Void

    @State private var description: String
    @State private var gameTitle: String
    @State private var visibility: ProfileVisibility
    @State private var spoiler: Bool
    @State private var comments: Bool

    init(screenshot: Screenshot, commentsFeature: Bool, onDismiss: @escaping () -> Void, onSave: @escaping (ScreenshotEdit) -> Void) {
        self.screenshot = screenshot
        self.commentsFeature = commentsFeature
        self.onDismiss = onDismiss
        self.onSave = onSave
        _description = State(initialValue: screenshot.description ?? "")
        _gameTitle = State(initialValue: screenshot.game.title ?? "")
        _visibility = State(initialValue: screenshot.visibility ?? .public)
        _spoiler = State(initialValue: screenshot.isSpoiler)
        _comments = State(initialValue: screenshot.commentsEnabled)
    }

    var edit: ScreenshotEdit {
        ScreenshotSettingsSheet.edit(
            for: screenshot, description: description, gameTitle: gameTitle, visibility: visibility,
            spoiler: spoiler, comments: comments, commentsFeature: commentsFeature
        )
    }

    /// What differs from `screenshot`: Kotlin's `ScreenshotEdit(...)` built in the sheet.
    static func edit(
        for screenshot: Screenshot, description: String, gameTitle: String, visibility: ProfileVisibility,
        spoiler: Bool, comments: Bool, commentsFeature: Bool
    ) -> ScreenshotEdit {
        let trimmedDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = gameTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return ScreenshotEdit(
            description: trimmedDescription != (screenshot.description ?? "") ? trimmedDescription : nil,
            visibility: visibility != (screenshot.visibility ?? .public) ? visibility : nil,
            isSpoiler: spoiler != screenshot.isSpoiler ? spoiler : nil,
            commentsEnabled: commentsFeature && comments != screenshot.commentsEnabled ? comments : nil,
            customGameTitle: screenshot.game.isCustom && trimmedTitle != (screenshot.game.title ?? "") ? trimmedTitle : nil
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Screenshot settings", bundle: #bundle)
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                if screenshot.game.isCustom {
                    field(String(localized: "Game title", bundle: #bundle), text: $gameTitle, placeholder: String(localized: "Custom Game", bundle: #bundle), max: gameTitleMax)
                }
                field(String(localized: "Description", bundle: #bundle), text: $description, placeholder: String(localized: "Add description", bundle: #bundle), max: descriptionMax)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Visibility", bundle: #bundle).font(HydraFont.labelLarge).foregroundStyle(HydraColors.secondary)
                    ForEach(ProfileVisibility.allCases, id: \.self) { option in
                        RadioRow(label: Self.label(option), selected: option == visibility) { visibility = option }
                    }
                }
                switchRow(String(localized: "Mark as spoiler", bundle: #bundle), subtitle: String(localized: "Blurred until someone taps it", bundle: #bundle), isOn: $spoiler)
                if commentsFeature { switchRow(String(localized: "Allow comments", bundle: #bundle), subtitle: nil, isOn: $comments) }
                HStack(spacing: 8) {
                    Button(action: onDismiss) { Text("Cancel", bundle: #bundle).frame(maxWidth: .infinity) }.hydraButton(.outline)
                    Button { onSave(edit) } label: { Text("Save", bundle: #bundle).frame(maxWidth: .infinity) }
                        .hydraButton(.primary)
                        .disabled(edit == ScreenshotEdit())
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String, max: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(HydraFont.labelLarge).foregroundStyle(HydraColors.secondary)
            SheetTextField(text: text, placeholder: placeholder, multiline: false)
                .onChange(of: text.wrappedValue) { _, value in
                    let clean = value.replacingOccurrences(of: "\n", with: " ").kotlinPrefix(max)
                    if clean != value { text.wrappedValue = clean }
                }
            Counter(count: text.wrappedValue.kotlinLength, max: max)
        }
    }

    private func switchRow(_ title: String, subtitle: String?, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(HydraFont.bodyLarge).foregroundStyle(HydraColors.muted)
                if let subtitle { Text(subtitle).font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary) }
            }
        }
        .hydraToggleStyle()
        .frame(minHeight: 52)
    }

    static func label(_ visibility: ProfileVisibility) -> String {
        switch visibility {
        case .public: String(localized: "Everyone", bundle: #bundle)
        case .friendsOnly: String(localized: "Friends only", bundle: #bundle)
        case .private: String(localized: "Only me", bundle: #bundle)
        }
    }
}

/// Why the person is reporting a screenshot or one of its comments.
struct ScreenshotReportSheet: View {
    let forComment: Bool
    let onSubmit: (ScreenshotReportReason, String) -> Void

    @State private var reason: ScreenshotReportReason
    @State private var description = ""

    init(forComment: Bool, onSubmit: @escaping (ScreenshotReportReason, String) -> Void) {
        self.forComment = forComment
        self.onSubmit = onSubmit
        _reason = State(initialValue: Self.reasons(forComment: forComment)[0])
    }

    static func reasons(forComment: Bool) -> [ScreenshotReportReason] {
        forComment ? ScreenshotReportReason.allCases.filter { $0 != .notGameScreenshot } : ScreenshotReportReason.allCases
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(forComment ? String(localized: "Report comment", bundle: #bundle) : String(localized: "Report screenshot", bundle: #bundle))
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                Text(forComment ? String(localized: "Why are you reporting this comment?", bundle: #bundle) : String(localized: "Why are you reporting this screenshot?", bundle: #bundle))
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                VStack(spacing: 0) {
                    ForEach(Self.reasons(forComment: forComment), id: \.self) { option in
                        RadioRow(label: Self.label(option), selected: option == reason) { reason = option }
                    }
                }
                SheetTextField(text: $description, placeholder: String(localized: "Details (optional)", bundle: #bundle), multiline: true)
                    .onChange(of: description) { _, value in
                        let clean = value.kotlinPrefix(reportDescriptionMax)
                        if clean != value { description = clean }
                    }
                Counter(count: description.kotlinLength, max: reportDescriptionMax)
                Button { onSubmit(reason, description) } label: {
                    Label(String(localized: "Report", bundle: #bundle), hydraIcon: .flag).frame(maxWidth: .infinity)
                }
                .hydraButton(.primary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    static func label(_ reason: ScreenshotReportReason) -> String {
        switch reason {
        case .hate: String(localized: "Hate speech", bundle: #bundle)
        case .notGameScreenshot: String(localized: "Not a game screenshot", bundle: #bundle)
        case .personalInformation: String(localized: "Personal information", bundle: #bundle)
        case .sexualContent: String(localized: "Sexual content", bundle: #bundle)
        case .spam: String(localized: "Spam", bundle: #bundle)
        case .violence: String(localized: "Violence", bundle: #bundle)
        case .other: String(localized: "Other", bundle: #bundle)
        }
    }
}

private struct Counter: View {
    let count: Int
    let max: Int

    var body: some View {
        Text(verbatim: "\(count)/\(max)")
            .font(HydraFont.labelMedium)
            .foregroundStyle(HydraColors.placeholder)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityHidden(true)
    }
}

private struct SheetTextField: View {
    @Binding var text: String
    let placeholder: String
    let multiline: Bool
    private let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)

    var body: some View {
        TextField(text: $text, axis: multiline ? .vertical : .horizontal) {
            Text(placeholder).foregroundStyle(HydraColors.placeholder)
        }
        .lineLimit(multiline ? 3...6 : 1...1)
        .font(HydraFont.body)
        .foregroundStyle(HydraColors.muted)
        .textInputAutocapitalization(.sentences)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(HydraColors.background, in: shape)
        .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
    }
}

private struct RadioRow: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? HydraColors.muted : HydraColors.secondary)
                Text(label)
                    .font(HydraFont.bodyLarge)
                    .foregroundStyle(HydraColors.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .sensoryFeedback(.selection, trigger: selected) { _, now in now }
    }
}
