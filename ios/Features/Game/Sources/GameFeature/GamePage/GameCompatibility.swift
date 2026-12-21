import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// The languages table: captions are always listed, full audio only where the store says so.
struct LanguagesSection: View {
    static let collapsedLanguages = 6
    private static let supportColumnWidth: CGFloat = 80

    let languages: [GameLanguage]
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "Languages", bundle: #bundle))
            VStack(alignment: .leading, spacing: 0) {
                HydraCard {
                    VStack(spacing: 0) {
                        LanguageRow {
                            Text("Language", bundle: #bundle).frame(maxWidth: .infinity, alignment: .leading)
                            Text("Captions", bundle: #bundle).frame(width: Self.supportColumnWidth)
                            Text("Audio", bundle: #bundle).frame(width: Self.supportColumnWidth)
                        }
                        .font(HydraFont.labelMedium)
                        .foregroundStyle(HydraColors.secondary)
                        .accessibilityHidden(true)
                        ForEach(expanded ? languages : Array(languages.prefix(Self.collapsedLanguages)), id: \.self) { language in
                            HydraDivider(color: HydraColors.border)
                            LanguageRow {
                                Text(language.name)
                                    .font(HydraFont.body)
                                    .foregroundStyle(HydraColors.body)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                SupportCell(supported: true, description: String(localized: "Captions", bundle: #bundle))
                                    .frame(width: Self.supportColumnWidth)
                                SupportCell(supported: language.fullAudio, description: language.fullAudio ? String(localized: "Audio", bundle: #bundle) : String(localized: "No audio", bundle: #bundle))
                                    .frame(width: Self.supportColumnWidth)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if languages.count > Self.collapsedLanguages {
                    Button {
                        expanded.toggle()
                    } label: {
                        Label(expanded ? String(localized: "Show less", bundle: #bundle) : String(localized: "Show more", bundle: #bundle), hydraIcon: expanded ? .chevronUp : .chevronDown)
                            .labelStyle(.trailingIcon)
                    }
                    .hydraButton(.text(color: HydraColors.muted), size: .regular)
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, GameLayout.sectionGap)
    }
}

private struct LanguageRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) { content }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 4)
            .frame(minHeight: 44)
    }
}

private struct SupportCell: View {
    let supported: Bool
    let description: String

    var body: some View {
        Image(systemName: supported ? "checkmark" : "xmark")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(supported ? HydraColors.muted : HydraColors.disabled)
            .accessibilityLabel(description)
    }
}
