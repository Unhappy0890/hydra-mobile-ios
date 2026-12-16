import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// Bolds the first case-insensitive occurrence of `query` in `title`. `font` is the row's own font:
/// the match keeps its size (a compact row's title is smaller than a full row's) and only gets bolder.
func highlightMatch(_ title: String, query: String, font: Font) -> AttributedString {
    var result = AttributedString(title)
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty, let range = result.range(of: q, options: .caseInsensitive) else { return result }
    result[range].font = font.weight(.bold)
    return result
}

// At accessibility sizes the rows drop their leading glyph (and a recent row its ↖, which does
// what the row does), so the text gets the width and the lines it needs.

struct RecentSearchRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let text: String
    let onPick: () -> Void
    let onForget: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onPick) {
                HStack(spacing: 16) {
                    if !typeSize.isAccessibilitySize {
                        HydraIconImage(.history, size: 22).foregroundStyle(HydraColors.secondary).accessibilityHidden(true)
                    }
                    Text(text)
                        .font(HydraFont.bodyLarge.weight(.regular))
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !typeSize.isAccessibilitySize {
                Button { onPick() } label: { Label("Search for \(text)", hydraIcon: .arrowUpLeft) }
                    .labelStyle(.iconOnly)
                    .hydraIconButton(.plain)
                    .foregroundStyle(HydraColors.secondary)
            }
            Button { onForget() } label: { Label("Remove \(text) from history", hydraIcon: .close) }
                .labelStyle(.iconOnly)
                .hydraIconButton(.plain, size: .small, tint: HydraColors.placeholder)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: 56)
    }
}

struct SuggestionRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let text: String
    let query: String
    let onPick: () -> Void
    let onFill: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onPick) {
                HStack(spacing: 16) {
                    if !typeSize.isAccessibilitySize {
                        HydraIconImage(.search, size: 22).foregroundStyle(HydraColors.secondary).accessibilityHidden(true)
                    }
                    Text(highlightMatch(text, query: query, font: HydraFont.bodyLarge.weight(.regular)))
                        .font(HydraFont.bodyLarge.weight(.regular))
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { onFill() } label: { Label("Search for \(text)", hydraIcon: .arrowUpLeft) }
                .labelStyle(.iconOnly)
                .hydraIconButton(.plain)
                .foregroundStyle(HydraColors.secondary)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: 56)
    }
}

struct SearchResultRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let entry: CatalogueEntry
    let query: String
    let showRecompBadge: Bool
    let compact: Bool
    let onClick: () -> Void
    let onAdd: () -> Void

    var body: some View {
        let game = entry.game
        // At accessibility sizes the add button goes under the text, which then has the row's width.
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    rowButton(game)
                    libraryButton(game).padding(.leading, coverWidth + 14)
                }
            } else {
                HStack(spacing: 6) {
                    rowButton(game)
                    libraryButton(game)
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
    }

    private var coverWidth: CGFloat { compact ? 40 : 56 }

    private func rowButton(_ game: Game) -> some View {
        let large = typeSize.isAccessibilitySize
        return Button(action: onClick) {
            HStack(alignment: large ? .top : .center, spacing: 14) {
                GameCover(url: game.coverUrl, width: coverWidth, cornerRadius: 6)
                VStack(alignment: .leading, spacing: 4) {
                    let titleFont = compact ? HydraFont.titleSmall : HydraFont.bodyLarge
                    Text(highlightMatch(game.title, query: query, font: titleFont))
                        .font(titleFont)
                        .foregroundStyle(HydraColors.muted)
                        // Accessibility sizes get the lines they need instead of "The…".
                        .lineLimit(large ? 5 : compact ? 1 : 2)
                        .multilineTextAlignment(.leading)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                            .lineLimit(large ? 3 : 1)
                    }
                    if game.hasRecompilation && showRecompBadge { HydraTag("Recomp") }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func libraryButton(_ game: Game) -> some View {
        if entry.inLibrary {
            Button(action: onClick) { Label("\(game.title) is in your library", hydraIcon: .check) }
                .labelStyle(.iconOnly)
                .hydraIconButton(.success, size: .regular)
        } else {
            Button(action: onAdd) { Label("Add \(game.title) to library", hydraIcon: .plus) }
                .labelStyle(.iconOnly)
                .hydraIconButton(.glass, size: .regular)
        }
    }

    private var subtitle: String {
        let game = entry.game
        let kind = game.platform.map { classicsBadgeLabel(platform: $0) ?? $0 } ?? game.genres.first
        return [game.releaseYear.map(String.init), kind].compactMap { $0 }.joined(separator: " · ")
    }
}

struct TrendingRow: View {
    let entry: CatalogueEntry
    let onClick: () -> Void

    var body: some View {
        let game = entry.game
        Button(action: onClick) {
            HStack(spacing: 14) {
                GameCover(url: game.coverUrl, width: 32, cornerRadius: 4)
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.title)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                    let genres = game.genres.prefix(2).joined(separator: " · ")
                    if !genres.isEmpty {
                        Text(genres)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SeeAllResultsRow: View {
    let total: Int
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 8) {
                Text(total == 1 ? "See \(total.formatted()) result" : "See all \(total.formatted()) results")
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                HydraIconImage(.chevronRight, size: 16).foregroundStyle(HydraColors.muted).accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SurpriseCard: View {
    let busy: Bool
    let onClick: () -> Void

    var body: some View {
        HydraCard(padding: 14, action: onClick, accessibilityHint: "Open a random game from the catalogue") {
            HStack(spacing: 14) {
                HydraIconImage(.shuffle, size: 20)
                    .foregroundStyle(HydraColors.muted)
                    .frame(width: 40, height: 40)
                    .background(HydraColors.muted.opacity(0.08), in: .rect(cornerRadius: HydraRadius.medium))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Surprise me").font(HydraFont.titleSmall).foregroundStyle(HydraColors.muted)
                    Text("Open a random game from the catalogue").font(HydraFont.bodySmall).foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if busy {
                    ProgressView().tint(HydraColors.muted)
                } else {
                    HydraIconImage(.chevronRight, size: 20).foregroundStyle(HydraColors.secondary).accessibilityHidden(true)
                }
            }
        }
        .padding(.init(top: 16, leading: 16, bottom: 8, trailing: 16))
    }
}

struct GenreShortcuts: View {
    let onPick: (String) -> Void

    private static let genres = [
        ("Action", "Action"), ("Adventure", "Adventure"), ("RPG", "RPG"),
        ("Indie", "Indie"), ("Strategy", "Strategy"), ("Simulation", "Simulation"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Overline("Browse by genre").padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.genres, id: \.0) { value, label in
                        HydraChip(label) { onPick(value) }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 16)
    }
}

struct ResultsHeader: View {
    let total: Int
    let sort: CatalogueSort
    let onSortClick: () -> Void

    var body: some View {
        // Count and sort share a line until the text is too big for both; then the sort button
        // goes under the count rather than breaking "Popularity" over three lines.
        ViewThatFits(in: .horizontal) {
            HStack {
                count(lines: 1).frame(maxWidth: .infinity, alignment: .leading)
                sortButton
            }
            VStack(alignment: .leading, spacing: 0) {
                count(lines: nil).padding(.trailing, 12)
                sortButton.padding(.leading, -12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 16).padding(.trailing, 4).padding(.top, 12)
    }

    private func count(lines: Int?) -> some View {
        Text(total == 1 ? "\(total.formatted()) result in the catalogue" : "\(total.formatted()) results in the catalogue")
            .font(HydraFont.labelMedium.weight(.regular))
            .foregroundStyle(HydraColors.secondary)
            .lineLimit(lines)
    }

    private var sortButton: some View {
        Button(action: onSortClick) { Label(sort.label, hydraIcon: .sort).lineLimit(1) }
            .hydraButton(.text(color: HydraColors.muted), size: .regular)
    }
}

/// Asks for the next page as soon as it shows; after a failed page it waits for a tap.
struct LoadMoreFooter: View {
    let failed: Bool
    let loaded: Int
    let onLoadMore: () -> Void

    var body: some View {
        if failed {
            HStack {
                Text("Couldn't load more results")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Retry", action: onLoadMore).hydraButton(.text(), size: .regular)
            }
            .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 8)
        } else {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .accessibilityLabel("Loading more results")
                .task(id: loaded) { onLoadMore() }
        }
    }
}

extension CatalogueSort {
    var label: String {
        switch self {
        case .popularity: "Popularity"
        case .newest: "Newest"
        case .oldest: "Oldest"
        case .titleAscending: "Title, A to Z"
        case .titleDescending: "Title, Z to A"
        case .highestRated: "Highest rated"
        case .lowestRated: "Lowest rated"
        }
    }
}

extension CatalogueFilter {
    var label: String {
        switch self {
        case .platforms: "Platforms"
        case .genres: "Genres"
        case .tags: "Tags"
        case .developers: "Developers"
        case .publishers: "Publishers"
        }
    }
}

extension CatalogueMode {
    var label: String {
        switch self {
        case .modern: "Modern games"
        case .classics: "Classics"
        }
    }

    var systemImage: String {
        switch self {
        case .modern: "desktopcomputer"
        case .classics: "gamecontroller"
        }
    }
}

/// The desktop catalogue's mode switch (modern games or classics), then its filters.
struct FilterChips: View {
    @Binding var mode: CatalogueMode
    let filters: CatalogueFilters
    let showRecompilations: Bool
    let onToggleRecompilations: () -> Void
    let onFilterClick: (CatalogueFilter) -> Void
    let onReleaseYearClick: () -> Void
    let onClearFilters: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                HydraSegmented(selection: $mode, label: \.label, systemImage: { $0.systemImage })
                    .fixedSize()
                if showRecompilations {
                    HydraChip("Recomps", isSelected: filters.onlyRecompilations, systemImage: "desktopcomputer", action: onToggleRecompilations)
                }
                ForEach(CatalogueFilter.of(mode: mode), id: \.self) { filter in
                    let picked = filters[filter].count
                    HydraChip(
                        picked == 0 ? filter.label : "\(filter.label) · \(picked)",
                        isSelected: picked > 0,
                        trailingSystemImage: "chevron.down"
                    ) { onFilterClick(filter) }
                }
                HydraChip(
                    filters.releaseYears.map { "\($0.lowerBound)–\($0.upperBound)" } ?? "Release year",
                    isSelected: filters.releaseYears != nil,
                    trailingSystemImage: "chevron.down",
                    action: onReleaseYearClick
                )
                if !filters.isEmpty {
                    HydraChip("Clear filters", systemImage: "xmark", action: onClearFilters)
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 12)
    }
}
