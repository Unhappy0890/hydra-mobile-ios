import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Longer lists get a search box, as every section of the desktop sidebar has.
private let searchableFrom = 13

enum PlatformGroup: Int, CaseIterable, Comparable {
    case sony, nintendo, other

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .sony: String(localized: "Sony", bundle: #bundle)
        case .nintendo: String(localized: "Nintendo", bundle: #bundle)
        case .other: String(localized: "Other", bundle: #bundle)
        }
    }

    init(name: String) {
        let lower = name.lowercased()
        if lower.hasPrefix("sony ") {
            self = .sony
        } else if lower.contains("nintendo") {
            self = .nintendo
        } else {
            self = .other
        }
    }

    /// Platforms split into the groups that hold any; only Platforms is grouped.
    static func groups(_ options: [CatalogueFilterOption], filter: CatalogueFilter) -> [PlatformGroup: [CatalogueFilterOption]] {
        filter == .platforms ? Dictionary(grouping: options) { PlatformGroup(name: $0.label) } : [:]
    }

    /// The group the sheet opens on: the first holding a platform picked before it opened, else the
    /// first. Picks made while it's open don't move it, so the list never jumps under a tap.
    static func opening(_ groups: [PlatformGroup: [CatalogueFilterOption]], pickedAtOpen: Set<String>) -> PlatformGroup? {
        let keys = groups.keys.sorted()
        return keys.first { key in groups[key, default: []].contains { pickedAtOpen.contains($0.value) } } ?? keys.first
    }
}

/// One section of the desktop catalogue's filter sidebar: a row per choice, a search box over
/// long lists, and Clear. Picks apply at once, so the results behind the sheet follow along.
struct FilterSheet: View {
    let filter: CatalogueFilter
    let options: LoadState<[CatalogueFilterOption]>
    let selected: Set<String>
    let onToggle: (String) -> Void
    let onClear: () -> Void
    let onRetry: () -> Void

    @Environment(\.dismiss) private var dismiss
    /// The group picked in the segmented control; nil until one is.
    @State private var group: PlatformGroup?
    /// Picks at the time the sheet opened, which choose the group it opens on.
    @State private var pickedAtOpen: Set<String>

    init(
        filter: CatalogueFilter,
        options: LoadState<[CatalogueFilterOption]>,
        selected: Set<String>,
        onToggle: @escaping (String) -> Void,
        onClear: @escaping () -> Void,
        onRetry: @escaping () -> Void
    ) {
        self.filter = filter
        self.options = options
        self.selected = selected
        self.onToggle = onToggle
        self.onClear = onClear
        self.onRetry = onRetry
        _pickedAtOpen = State(initialValue: selected)
    }

    var body: some View {
        // Long lists take the whole height, so the sheet doesn't jump while searching; short ones
        // wrap their rows, as Android's sheet does.
        let tall = options.value.map { $0.count >= searchableFrom } ?? true
        Group {
            if tall {
                VStack(spacing: 0) { sheetBody(scrolls: true) }
                    .presentationDetents([.large])
            } else {
                VStack(spacing: 0) { sheetBody(scrolls: false) }
                    .fittedSheet()
            }
        }
        .background(HydraColors.background)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func sheetBody(scrolls: Bool) -> some View {
        SheetTitle(filter.label) {
            if !selected.isEmpty {
                Button(String(localized: "Clear (\(selected.count))", bundle: #bundle), action: onClear).hydraButton(.text(), size: .regular)
            }
        }
        .padding(.top, scrolls ? sheetHandleArea : 0)
        content(scrolls: scrolls)
        Button { dismiss() } label: { Text("Done", bundle: #bundle).frame(maxWidth: .infinity) }
            .hydraButton(.primary)
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
    }

    @ViewBuilder private func content(scrolls: Bool) -> some View {
        switch options {
        case .loading:
            ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            EmptyState(icon: .info, title: String(localized: "Couldn't load this list", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                Button { onRetry() } label: { Label(String(localized: "Retry", bundle: #bundle), hydraIcon: .sync) }
                    .hydraButton(.outline)
            }
            .frame(maxHeight: .infinity)
        case let .loaded(all):
            let groups = PlatformGroup.groups(all, filter: filter)
            if groups.count > 1, let opening = PlatformGroup.opening(groups, pickedAtOpen: pickedAtOpen) {
                let active = group.flatMap { groups[$0] == nil ? nil : $0 } ?? opening
                Picker(String(localized: "Platform group", bundle: #bundle), selection: Binding(get: { active }, set: { group = $0 })) {
                    ForEach(groups.keys.sorted(), id: \.self) { key in
                        let picked = groups[key, default: []].filter { selected.contains($0.value) }.count
                        Text(picked > 0 ? String(localized: "\(key.label) · \(picked)", bundle: #bundle) : key.label).tag(key)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.init(top: 4, leading: 16, bottom: 8, trailing: 16))
                let shown = groups[active, default: []]
                OptionList(options: shown, selected: selected, onToggle: onToggle, searchable: shown.count >= searchableFrom, scrolls: scrolls)
                    .id(active)
            } else {
                OptionList(options: all, selected: selected, onToggle: onToggle, searchable: all.count >= searchableFrom, scrolls: scrolls)
            }
        }
    }
}

private struct OptionList: View {
    let options: [CatalogueFilterOption]
    let selected: Set<String>
    let onToggle: (String) -> Void
    let searchable: Bool
    /// In a full-height sheet the list scrolls itself; in a fitted one the sheet scrolls.
    let scrolls: Bool

    @State private var query = ""
    /// Picks made before opening come first; ones made now stay put, so rows don't jump under a tap.
    @State private var pinned: Set<String>

    init(options: [CatalogueFilterOption], selected: Set<String>, onToggle: @escaping (String) -> Void, searchable: Bool, scrolls: Bool) {
        self.options = options
        self.selected = selected
        self.onToggle = onToggle
        self.searchable = searchable
        self.scrolls = scrolls
        _pinned = State(initialValue: selected)
    }

    private var shown: [CatalogueFilterOption] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty { return options.filter { $0.label.localizedCaseInsensitiveContains(q) } }
        if pinned.isEmpty { return options }
        return options.filter { pinned.contains($0.value) } + options.filter { !pinned.contains($0.value) }
    }

    var body: some View {
        if searchable {
            HydraSearchField(text: $query, prompt: String(localized: "Search", bundle: #bundle))
                .padding(.init(top: 4, leading: 16, bottom: 8, trailing: 16))
        }
        let rows = shown
        if rows.isEmpty {
            Text("No matches", bundle: #bundle)
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
                .padding(.top, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else if scrolls {
            ScrollView {
                LazyVStack(spacing: 0) { optionRows(rows) }
            }
            .scrollDismissesKeyboard(.interactively)
        } else {
            VStack(spacing: 0) { optionRows(rows) }.padding(.bottom, 4)
        }
    }

    private func optionRows(_ rows: [CatalogueFilterOption]) -> some View {
        ForEach(rows, id: \.value) { option in
            OptionRow(label: option.label, checked: selected.contains(option.value)) { onToggle(option.value) }
        }
    }
}

private struct OptionRow: View {
    let label: String
    let checked: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Text(label)
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.body)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checked ? HydraColors.muted : HydraColors.disabled)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 24)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? [.isSelected] : [])
        .accessibilityAddTraits(.isToggle)
    }
}

#Preview("Filter sheet") {
    Color.clear.sheet(isPresented: .constant(true)) {
        FilterSheet(
            filter: .genres,
            options: .loaded((1...5).map { CatalogueFilterOption(value: "g\($0)", label: "Genre \($0)") }),
            selected: ["g2"], onToggle: { _ in }, onClear: {}, onRetry: {}
        )
    }
    .preferredColorScheme(.dark)
}
