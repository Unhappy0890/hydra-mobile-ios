import SwiftUI
import HydraDesign
import HydraModel

/// The longest report description the API takes.
let reportDescriptionMax = 255

/// Why the person is reporting a review or reply: a reason, optional details, and Report. Present
/// it with `.hydraSheet`; the host closes it on submit, and `onDismiss` runs whenever it goes away
/// (a swipe down included).
public struct ReviewReportSheet: View {
    private let forReply: Bool
    private let onDismiss: @MainActor () -> Void
    private let onSubmit: @MainActor (ReviewReportReason, String) -> Void
    @State private var reason = ReviewReportReason.allCases[0]
    @State private var description = ""
    @FocusState private var detailsFocused: Bool

    public init(
        forReply: Bool,
        onDismiss: @escaping @MainActor () -> Void,
        onSubmit: @escaping @MainActor (ReviewReportReason, String) -> Void
    ) {
        self.forReply = forReply
        self.onDismiss = onDismiss
        self.onSubmit = onSubmit
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(forReply ? "Report reply" : "Report review")
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                Text(forReply ? "Why are you reporting this reply?" : "Why are you reporting this review?")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                VStack(spacing: 0) {
                    ForEach(ReviewReportReason.allCases, id: \.self) { option in
                        ReasonRow(label: reviewReportReasonLabel(option), selected: option == reason) { reason = option }
                    }
                }
                DetailsField(text: $description, focused: $detailsFocused)
                Text(verbatim: "\(reportDescriptionLength(description))/\(reportDescriptionMax)")
                    .font(HydraFont.labelMedium)
                    .foregroundStyle(HydraColors.placeholder)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityHidden(true)
                Button {
                    onSubmit(reason, description)
                } label: {
                    Label("Report", hydraIcon: .flag).frame(maxWidth: .infinity)
                }
                .hydraButton(.primary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .onDisappear { onDismiss() }
    }
}

/// "Hate speech", "Sexual content", "Violence", "Spam", "Personal information" or "Other".
public func reviewReportReasonLabel(_ reason: ReviewReportReason) -> String {
    switch reason {
    case .hate: "Hate speech"
    case .sexualContent: "Sexual content"
    case .violence: "Violence"
    case .spam: "Spam"
    case .personalInformation: "Personal information"
    case .other: "Other"
    }
}

extension ReviewReportResult {
    /// What to tell the person after a report: Android's `messageRes`.
    public var message: String {
        switch self {
        case .sent: "Report sent. Thanks, moderators will review it."
        case .alreadyReported: "You already reported this"
        case .rateLimited: "You've sent too many reports. Try again later."
        case .gone: "This is no longer available"
        case .failed: "Couldn't send the report. Try again."
        }
    }
}

/// A report description's length as Android counts it (`String.length`, UTF-16 units) and the
/// API limits it: an emoji can count two or more.
func reportDescriptionLength(_ text: String) -> Int {
    text.utf16.count
}

/// Keeps a report description within what the API takes: Kotlin's `take(255)` in UTF-16 units,
/// without splitting a character (a cut emoji drops whole).
func clampedReportDescription(_ text: String) -> String {
    guard reportDescriptionLength(text) > reportDescriptionMax else { return text }
    var kept = ""
    var units = 0
    for character in text {
        units += character.utf16.count
        if units > reportDescriptionMax { break }
        kept.append(character)
    }
    return kept
}

private struct ReasonRow: View {
    let label: String
    let selected: Bool
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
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

private struct DetailsField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        TextField("", text: $text, prompt: Text("Details (optional)").foregroundStyle(HydraColors.placeholder), axis: .vertical)
            .lineLimit(3...6)
            .font(HydraFont.body)
            .foregroundStyle(HydraColors.muted)
            .tint(HydraColors.muted)
            .textInputAutocapitalization(.sentences)
            .focused(focused)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(HydraColors.background, in: shape)
            .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
            .onChange(of: text) { _, value in
                let clamped = clampedReportDescription(value)
                if clamped != value { text = clamped }
            }
            .accessibilityLabel("Details (optional)")
            .accessibilityValue("\(reportDescriptionLength(text))/\(reportDescriptionMax)")
    }
}

#Preview("Report sheet") {
    @Previewable @State var shown = true
    Color.clear
        .hydraSheet(isPresented: $shown) {
            ReviewReportSheet(forReply: false, onDismiss: {}, onSubmit: { _, _ in shown = false })
        }
        .hydraUIPreview()
}
