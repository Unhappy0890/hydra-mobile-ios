import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Longer lists get a search box, as every section of the desktop sidebar has.
private let searchableFrom = 13

private enum PlatformGroup: Int, CaseIterable, Comparable {
    case sony, nintendo, other

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .sony: "Sony"
        case .nintendo: "Nintendo"
        case .other: "Other"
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
    @State private var group: PlatformGroup?

    var body: some View {
        // Long lists take the whole height, so the sheet doesn't jump while searching.
        let tall = options.value.map { $0.count >= searchableFrom } ?? true
        VStack(spacing: 0) {
            SheetTitle(filter.label) {
                if !selected.isEmpty {
                    Button("Clear (\(selected.count))", action: onClear).hydraButton(.text(), size: .regular)
                }
            }
            .padding(.top, 20)
            content
            Button("Done") { dismiss() }
                .hydraButton(.primary)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
        }
        .background(HydraColors.background)
        .presentationDetents(tall ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var content: some View {
        switch options {
        case .loading:
            ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            EmptyState(icon: .info, title: "Couldn't load this list", message: "Check your connection and try again.") {
                Button { onRetry() } label: { Label("Retry", hydraIcon: .sync) }
                    .hydraButton(.outline)
            }
            .frame(maxHeight: .infinity)
        case let .loaded(all):
            let groups = platformGroups(all)
            if groups.count > 1 {
                let active = activeGroup(groups)
                Picker("Platform group", selection: Binding(get: { active }, set: { group = $0 })) {
                    ForEach(groups.keys.sorted(), id: \.self) { key in
                        let picked = groups[key, default: []].filter { selected.contains($0.value) }.count
                        Text(picked > 0 ? "\(key.label) · \(picked)" : key.label).tag(key)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.init(top: 4, leading: 16, bottom: 8, trailing: 16))
                let shown = groups[active, default: []]
                OptionList(options: shown, selected: selected, onToggle: onToggle, searchable: shown.count >= searchableFrom)
                    .id(active)
            } else {
                OptionList(options: all, selected: selected, onToggle: onToggle, searchable: all.count >= searchableFrom)
            }
        }
    }

    private func platformGroups(_ all: [CatalogueFilterOption]) -> [PlatformGroup: [CatalogueFilterOption]] {
        filter == .platforms ? Dictionary(grouping: all) { PlatformGroup(name: $0.label) } : [:]
    }

    /// The group holding a pick, else the first one.
    private func activeGroup(_ groups: [PlatformGroup: [CatalogueFilterOption]]) -> PlatformGroup {
        if let group, groups[group] != nil { return group }
        let keys = groups.keys.sorted()
        return keys.first { key in groups[key, default: []].contains { selected.contains($0.value) } } ?? keys[0]
    }
}

private struct OptionList: View {
    let options: [CatalogueFilterOption]
    let selected: Set<String>
    let onToggle: (String) -> Void
    let searchable: Bool

    @State private var query = ""
    /// Picks made before opening come first; ones made now stay put, so rows don't jump under a tap.
    @State private var pinned: Set<String>

    init(options: [CatalogueFilterOption], selected: Set<String>, onToggle: @escaping (String) -> Void, searchable: Bool) {
        self.options = options
        self.selected = selected
        self.onToggle = onToggle
        self.searchable = searchable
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
            HydraSearchField(text: $query, prompt: "Search")
                .padding(.init(top: 4, leading: 16, bottom: 8, trailing: 16))
        }
        let rows = shown
        if rows.isEmpty {
            Text("No matches")
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
                .padding(.top, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows, id: \.value) { option in
                        OptionRow(label: option.label, checked: selected.contains(option.value)) { onToggle(option.value) }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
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
