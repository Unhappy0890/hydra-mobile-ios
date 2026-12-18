import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's CompareAchievementsScreen.kt (CompareAchievementsContent and its parts).

private let statusCellWidth: CGFloat = 60
private let compareIconSize: CGFloat = 44

struct CompareAchievementsContent: View {
    let model: CompareAchievementsViewModel
    let onOpenGame: @MainActor () -> Void

    @State private var bar = HeroBarState()
    @State private var position = ScrollPosition()

    var body: some View {
        let state = model.uiState
        Group {
            switch state {
            case .loading:
                SubpageLoading()
            case .error:
                SubpageGameError(notFound: false, onRetry: model.retry)
            case .needsCloud:
                unavailable(icon: .cloud, title: "Comparison unavailable", message: "Comparing achievements needs Hydra Cloud on their account.")
            case .profileHidden, .gameHidden:
                unavailable(icon: .eyeOff, title: "Achievements hidden", message: "This player keeps this game or their profile private.")
            case let .ready(ready):
                list(ready)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .subpageNavigation(title: "Compare achievements", bar: state.isReady ? bar : nil)
        #if DEBUG
        .task(id: state.isReady) {
            if state.isReady, debugOpens("compare.comparing") { model.setComparing(true) }
        }
        #endif
    }

    private func unavailable(icon: HydraIcon, title: String, message: String) -> some View {
        EmptyState(icon: icon, title: title, message: message) {
            Button("Open game page", action: onOpenGame)
                .hydraButton(.outline)
        }
    }

    private func list(_ state: CompareReady) -> some View {
        let comparison = state.comparison
        let owner = state.showsMine ? comparison.owner : nil
        let overline = "Achievements · \(comparison.target.name)"
        return SubpageScroll(bar: $bar, position: $position, heroUnderBar: state.game != nil) {
            if let game = state.game {
                Button(action: onOpenGame) {
                    SubpageHero(game: game, overline: overline, bar: bar)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Open game page")
            } else {
                Text(overline)
                    .font(HydraFont.titleMedium)
                    .foregroundStyle(HydraColors.muted)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
            }
        } content: {
            HStack(spacing: 8) {
                if let owner {
                    PlayerCard(player: owner, name: "You")
                }
                PlayerCard(player: comparison.target, name: comparison.target.name)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)

            CompareActions(state: state, onComparingChange: model.setComparing, onOpenGame: onOpenGame)

            if comparison.pointsTotal > 0 {
                PointsCard(total: comparison.pointsTotal, owner: owner, target: comparison.target)
            }

            HydraSearchField(text: Binding(get: { model.query }, set: { model.setQuery($0) }), prompt: "Search achievements")
                .padding(.horizontal, 16)
                .padding(.top, 16)

            FilterChips(state: state, onFilterChange: model.setFilter)

            HStack(spacing: 0) {
                SubpageSortMenu(selected: state.sort, options: CompareSort.allCases, label: compareSortLabel, onSelect: model.setSort)
                Spacer(minLength: 8)
                if owner != nil { StatusHeader(name: "You") }
                StatusHeader(name: comparison.target.name)
            }
            .padding(.leading, 8)
            .padding(.trailing, 20)
            .padding(.top, 4)

            if state.entries.isEmpty {
                EmptyState(icon: .search, title: "No achievements match your search", message: "Try a different name or description.")
            }
            let runs = runsOfRows(state.entries)
            ForEach(Array(state.entries.enumerated()), id: \.element.id) { index, entry in
                switch entry {
                case let .setHeader(set, unlocked, total, mine):
                    let counts = mine.map { ["\($0) / \(total)", "\(unlocked) / \(total)"] } ?? ["\(unlocked) / \(total)"]
                    SetHeader(name: setName(set), counts: counts, countWidth: mine == nil ? nil : statusCellWidth)
                        .padding(.top, 4)
                case let .row(achievement, concealed):
                    CompareRow(
                        achievement: achievement,
                        concealed: concealed,
                        showMine: owner != nil,
                        targetName: comparison.target.name,
                        isFirst: runs.first[index],
                        isLast: runs.last[index],
                        onReveal: { model.reveal(achievement.key) }
                    )
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

private extension CompareUiState {
    var isReady: Bool {
        if case .ready = self { true } else { false }
    }
}

/// Whether each entry starts or ends a run of rows, so a card's corners round only at its ends.
private func runsOfRows(_ entries: [CompareEntry]) -> (first: [Bool], last: [Bool]) {
    func isRow(_ index: Int) -> Bool {
        guard entries.indices.contains(index), case .row = entries[index] else { return false }
        return true
    }
    let first = entries.indices.map { isRow($0) && !isRow($0 - 1) }
    let last = entries.indices.map { isRow($0) && !isRow($0 + 1) }
    return (first, last)
}

func compareSortLabel(_ sort: CompareSort) -> String {
    switch sort {
    case .mostCommon: "Most common"
    case .mostRare: "Most rare"
    case .recent: "Recently unlocked"
    }
}

private func filterLabel(_ filter: CompareFilter, friend: String, comparing: Bool) -> String {
    switch filter {
    case .all: "All"
    case .both: "Both"
    case .neither: comparing ? "Neither" : "Locked"
    case .mine: "You"
    case .theirs: friend
    }
}

/// Java's `DateFormat.SHORT` in the device's locale ("12/13/25" in the US), as Android's status
/// columns show it.
func compareShortDate(_ millis: Int64, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.dateStyle = .short
    formatter.timeStyle = .none
    return formatter.string(from: Date(epochMillis: millis))
}

// MARK: - Header

private struct PlayerCard: View {
    let player: ComparedPlayer
    let name: String

    var body: some View {
        let progress = player.total == 0 ? 0 : Double(player.unlocked) / Double(player.total)
        HydraCard(padding: 12) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    UserAvatar(user: UserSummary(id: "", displayName: player.name, avatarUrl: player.avatarUrl, isCloudSubscriber: false), size: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name)
                            .font(HydraFont.titleSmall)
                            .foregroundStyle(HydraColors.muted)
                            .lineLimit(1)
                        Text("\(player.unlocked.formatted(.number)) / \(player.total.formatted(.number))")
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: "\(Int(progress * 100))%")
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                }
                HydraProgressBar(progress)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct CompareActions: View {
    let state: CompareReady
    let onComparingChange: @MainActor (Bool) -> Void
    let onOpenGame: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if state.canCompare {
                    Button { onComparingChange(!state.comparing) } label: {
                        Label(state.comparing ? "Stop comparing" : "Compare with me", hydraIcon: state.comparing ? .close : .players)
                            .frame(maxWidth: .infinity)
                    }
                    .hydraButton(.outline, size: .regular)
                }
                Button(action: onOpenGame) {
                    Label("Game page", hydraIcon: .gamepad)
                        .frame(maxWidth: state.canCompare ? nil : .infinity)
                }
                .hydraButton(.outline, size: .regular)
            }
            if !state.canCompare {
                Text("Comparing with your own progress needs your Hydra Cloud.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }
}

private struct PointsCard: View {
    let total: Int
    let owner: ComparedPlayer?
    let target: ComparedPlayer

    var body: some View {
        HydraCard(padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            HStack(spacing: 8) {
                HydraIconImage(.hydraLogo)
                    .frame(width: 16, height: 16)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Hydra points")
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                    Text("\(total.formatted(.number)) available")
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let owner { PointsCell(name: "You", points: owner.points) }
                PointsCell(name: target.name, points: target.points)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }
}

private struct PointsCell: View {
    let name: String
    let points: Int?

    var body: some View {
        VStack(spacing: 0) {
            Text(points.map { $0.formatted(.number) } ?? "—")
                .font(HydraFont.titleSmall)
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(name)
                .font(HydraFont.labelSmall)
                .foregroundStyle(HydraColors.secondary)
                .lineLimit(1)
        }
        .frame(width: statusCellWidth)
        .accessibilityElement(children: .combine)
    }
}

private struct FilterChips: View {
    let state: CompareReady
    let onFilterChange: @MainActor (CompareFilter) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(state.filters, id: \.filter) { option in
                    let label = filterLabel(option.filter, friend: state.comparison.target.name, comparing: state.comparing)
                    HydraChip("\(label) \(option.count.formatted(.number))", isSelected: option.filter == state.filter) {
                        onFilterChange(option.filter)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.top, 12)
    }
}

private struct StatusHeader: View {
    let name: String

    var body: some View {
        Text(name)
            .font(HydraFont.labelMedium)
            .foregroundStyle(HydraColors.secondary)
            .lineLimit(1)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 2)
            .frame(width: statusCellWidth)
    }
}

// MARK: - Rows

private struct CompareRow: View {
    let achievement: ComparedAchievement
    let concealed: Bool
    let showMine: Bool
    let targetName: String
    let isFirst: Bool
    let isLast: Bool
    let onReveal: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if !isFirst { HydraDivider().padding(.leading, 70) }
            Group {
                if concealed {
                    Button(action: onReveal) { content }
                        .buttonStyle(.plain)
                        .accessibilityHint("Reveal")
                } else {
                    content
                }
            }
        }
        .cardSegment(isFirst: isFirst, isLast: isLast)
        .padding(.horizontal, 16)
    }

    private var content: some View {
        HStack(spacing: 12) {
            CompareIcon(achievement: achievement, concealed: concealed, unlocked: achievement.theirs.unlocked || achievement.mine?.unlocked == true)
            VStack(alignment: .leading, spacing: 1) {
                Text(concealed ? "Hidden achievement" : achievement.name)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                let description = concealed ? "Contains spoilers · tap to reveal" : achievement.description
                if let description, !description.allSatisfy(\.isWhitespace) {
                    Text(description)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(3)
                }
                let meta = [
                    concealed ? nil : achievement.rarityPercent.map { "\(formatPercent($0)) of players" },
                    achievement.points.map { "\($0.formatted(.number)) pts" },
                ].compactMap { $0 }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Flush, so each column sits under its name in the sort row (Android's spacing drifts).
            HStack(spacing: 0) {
                if showMine { StatusCell(unlock: achievement.mine, who: "You") }
                StatusCell(unlock: achievement.theirs, who: targetName)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct StatusCell: View {
    let unlock: ComparedUnlock?
    let who: String

    var body: some View {
        let unlocked = unlock?.unlocked == true
        VStack(spacing: 2) {
            HydraIconImage(unlocked ? .checkCircle : .lock)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(unlocked ? HydraColors.muted : HydraColors.placeholder)
            if let at = unlock?.at {
                Text(compareShortDate(at))
                    .font(HydraFont.labelSmall.weight(.regular))
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if unlock?.hardcoreAt != nil {
                HydraTag("HC")
            }
        }
        .frame(width: statusCellWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(who): \(unlocked ? "Unlocked" : "Locked")")
    }
}

private struct CompareIcon: View {
    let achievement: ComparedAchievement
    let concealed: Bool
    let unlocked: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.small, style: .continuous)
        ZStack {
            HydraColors.surfaceLow
            if concealed {
                image
                    .grayscale(1)
                    .blur(radius: 7)
                    .opacity(0.55)
                HydraIconImage(.eyeOff)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(HydraColors.body)
            } else {
                image.grayscale(unlocked ? 0 : 1)
            }
        }
        .frame(width: compareIconSize, height: compareIconSize)
        .clipShape(shape)
        .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var image: some View {
        RemoteImage(achievement.iconUrl) { Color.clear } failure: { Color.clear }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Compare · ready") {
    NavigationStack {
        CompareAchievementsContent(model: SubpagePreviews.compareModel(), onOpenGame: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Compare · comparing") {
    NavigationStack {
        CompareAchievementsContent(model: SubpagePreviews.compareModel(comparing: true), onOpenGame: {})
    }
    .preferredColorScheme(.dark)
}

#Preview("Compare · needs cloud") {
    NavigationStack {
        CompareAchievementsContent(model: SubpagePreviews.compareModel(result: .needsCloud), onOpenGame: {})
    }
    .preferredColorScheme(.dark)
}
#endif
