import SwiftUI
import HydraDesign
import HydraData

/// A review or reply body (HTML). When it's a machine translation (`originalLanguage` set),
/// desktop's "Show original" button follows it and opens the author's own text underneath in
/// secondary grey, tagged with its language so VoiceOver reads it with the right voice. Opening
/// the original also lifts `collapsedMaxLines`, so both texts read in full. The choice is kept
/// per `key`.
public struct TranslatableBody: View {
    private let key: String
    private let content: String
    private let originalContent: String
    private let originalLanguage: String?
    private let style: Font
    private let lineSpacing: CGFloat
    private let collapsedMaxLines: Int?
    @State private var showOriginal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        key: String,
        content: String,
        originalContent: String,
        originalLanguage: String?,
        style: Font,
        lineSpacing: CGFloat = 0,
        collapsedMaxLines: Int? = nil
    ) {
        self.key = key
        self.content = content
        self.originalContent = originalContent
        self.originalLanguage = originalLanguage
        self.style = style
        self.lineSpacing = lineSpacing
        self.collapsedMaxLines = collapsedMaxLines
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(reviewBody(content))
                .font(style)
                .lineSpacing(lineSpacing)
                .foregroundStyle(HydraColors.body)
                .lineLimit(showOriginal ? nil : collapsedMaxLines)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let originalLanguage {
                OriginalToggle(language: originalLanguage, showOriginal: showOriginal) {
                    withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                        showOriginal.toggle()
                    }
                }
                if showOriginal {
                    Text(originalBody(originalContent, language: originalLanguage))
                        .font(style)
                        .lineSpacing(lineSpacing)
                        .foregroundStyle(HydraColors.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                        .environment(\.locale, Locale(identifier: originalLanguage))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .clipped()
        .onChange(of: key) { showOriginal = false }
    }
}

/// A review's HTML as text, trimmed.
func reviewBody(_ html: String) -> AttributedString {
    AttributedString.fromHtml(html.trimmingCharacters(in: .whitespacesAndNewlines)).trimmingWhitespace()
}

/// The original text, tagged with its language (with the `Text`'s locale, for VoiceOver's voice).
func originalBody(_ html: String, language: String) -> AttributedString {
    var text = reviewBody(html)
    text.languageIdentifier = language
    return text
}

/// "Show original (translated from Portuguese)" / "Hide original", with desktop's Languages icon.
private struct OriginalToggle: View {
    let language: String
    let showOriginal: Bool
    let action: @MainActor () -> Void

    var body: some View {
        let tint = showOriginal ? HydraColors.muted : HydraColors.secondary
        Button(action: action) {
            HStack(spacing: 6) {
                HydraIconImage(.languages).font(.system(size: 14, weight: .medium))
                Text(originalToggleLabel(language: language, showOriginal: showOriginal))
                    .font(HydraFont.labelMedium)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(.capsule)
        }
        .buttonStyle(PressHighlightStyle(shape: Capsule()))
        // The text lines up with the body; the highlight and the touch target reach past it.
        .padding(.leading, -12)
        .padding(.top, 4)
    }
}

func originalToggleLabel(language: String, showOriginal: Bool, displayLocale: Locale = DeviceLocale.current) -> String {
    showOriginal
        ? String(localized: "Hide original", bundle: #bundle)
        : String(localized: "Show original (translated from \(languageName(language, displayLocale: displayLocale)))", bundle: #bundle)
}

#Preview("Translatable body") {
    VStack(alignment: .leading, spacing: 24) {
        TranslatableBody(
            key: "rv-1",
            content: "<p>One of the <strong>best</strong> roguelikes ever made.</p><p>The story keeps pulling you back, run after run, and the soundtrack is <em>incredible</em>.</p>",
            originalContent: "<p>Um dos <strong>melhores</strong> roguelikes já feitos.</p>",
            originalLanguage: "pt",
            style: HydraFont.body,
            collapsedMaxLines: 3
        )
        TranslatableBody(key: "rv-2", content: FakeData.reviews[1].content, originalContent: "", originalLanguage: nil, style: HydraFont.bodyLarge)
    }
    .hydraUIPreview()
}
