import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// The game's leaderboard card: scope and period, the metric chips, the top five (and you, when
/// you're further down), and a way into the full board.
struct GameRankingSection: View {
    let state: GameRankingUiState
    let onPeriod: @MainActor (LeaderboardPeriod) -> Void
    let onScope: @MainActor (LeaderboardScope) -> Void
    let onRetry: @MainActor () -> Void
    var onMetric: @MainActor (String) -> Void = { _ in }
    let onProfileClick: @MainActor (LeaderboardUser) -> Void
    let onViewFull: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader("Ranking")
            VStack(alignment: .leading, spacing: 8) {
                SideBySideOrStacked(spacing: 8) {
                    if state.extended && state.signedIn {
                        HydraSegmented(selection: Binding(get: { state.scope }, set: { onScope($0) }), label: rankingScopeLabel)
                    }
                    HydraSegmented(selection: Binding(get: { state.period }, set: { onPeriod($0) }), label: rankingPeriodLabel)
                }
                .padding(.bottom, 4)
                if state.metrics.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(state.metrics, id: \.id) { metric in
                                HydraChip(gameMetricTitle(metric), isSelected: metric.id == state.board.metric?.id) { onMetric(metric.id) }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .contentMargins(.horizontal, 16, for: .scrollContent)
                    .padding(.horizontal, -16)
                }
                board
                Button(action: onViewFull) { Text("View full ranking").frame(maxWidth: .infinity) }
                    .hydraButton(.outline)
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, GameLayout.sectionGap)
    }

    @ViewBuilder
    private var board: some View {
        switch state.board {
        case .loading:
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
                    // Android's 0x08FFFFFF: white at 3%.
                    .fill(Color.white.opacity(0x08 / 255.0))
                    .frame(height: 56)
            }
            .accessibilityHidden(true)
        case .failed:
            RankingMessage(text: "Couldn't load the ranking.", action: "Try again", onAction: onRetry)
        case let .ready(metric, leaderboard):
            RankingRows(
                layout: RankingRowsLayout(board: leaderboard, viewer: state.viewer, scope: state.scope, period: state.period),
                board: leaderboard,
                kind: metric.kind,
                state: state,
                onProfileClick: onProfileClick,
                onSeeAllTime: { onPeriod(.allTime) }
            )
        }
    }
}

/// Which rows the card shows, and the message under them. Kept apart from the view for tests.
struct RankingRowsLayout: Equatable {
    static let cardRows = 5

    enum Message: Equatable {
        case emptyFriends, emptyWeek, emptyAll, solo

        var text: String {
            switch self {
            case .emptyFriends: "None of your friends are on this ranking yet."
            case .emptyWeek: "No one played this week."
            case .emptyAll: "No one on this ranking yet."
            case .solo: "Only you so far."
            }
        }
    }

    /// The board has no one on it (you included): only `message` shows.
    var empty = false
    var top: [LeaderboardEntry] = []
    /// Your place, when it isn't in `top`.
    var viewerRow: LeaderboardEntry?
    /// Dots before your row: there are places between the top five and you.
    var gapBeforeViewer = false
    var message: Message?

    init(board: Leaderboard, viewer: LeaderboardUser?, scope: LeaderboardScope, period: LeaderboardPeriod) {
        let viewerId = viewer?.id
        let others = board.entries.filter { $0.user.id != viewerId }
        if board.entries.isEmpty && board.viewer?.rank == nil {
            empty = true
            message = scope == .friends ? .emptyFriends : period == .week ? .emptyWeek : .emptyAll
            return
        }
        top = Array(board.entries.prefix(Self.cardRows))
        if let viewer, !top.contains(where: { $0.user.id == viewer.id }) {
            viewerRow = board.entries.first { $0.user.id == viewer.id }
                ?? board.viewer.flatMap { standing in standing.rank.map { LeaderboardEntry(rank: $0, value: standing.value, user: viewer) } }
        }
        if let viewerRow { gapBeforeViewer = viewerRow.rank > (top.last?.rank ?? 0) + 1 }
        if scope == .friends && others.isEmpty {
            message = .emptyFriends
        } else if others.isEmpty {
            message = .solo
        }
    }
}

/// The nudge under your own row: you lead, or how far the next place (or the top of a global
/// board) is.
func rankingNudge(entry: LeaderboardEntry, board: Leaderboard, kind: LeaderboardValueKind, scope: LeaderboardScope) -> String? {
    if entry.rank == 1 { return "You lead this ranking" }
    if let above = board.entries.first(where: { $0.rank == entry.rank - 1 }) {
        let gap = above.value - entry.value
        return gap > 0 ? "\(leaderboardValue(kind, gap)) to reach #\(above.rank)" : nil
    }
    guard scope == .global, let top = board.viewer?.toTop else { return nil }
    let gap = top.value - entry.value
    return gap > 0 ? "\(leaderboardValue(kind, gap)) to reach the top \(top.rank)" : nil
}

private struct RankingRows: View {
    let layout: RankingRowsLayout
    let board: Leaderboard
    let kind: LeaderboardValueKind
    let state: GameRankingUiState
    let onProfileClick: @MainActor (LeaderboardUser) -> Void
    let onSeeAllTime: @MainActor () -> Void

    var body: some View {
        if layout.empty, let message = layout.message {
            RankingMessage(
                text: message.text,
                action: message == .emptyWeek ? "View all-time ranking" : nil,
                onAction: onSeeAllTime
            )
        } else {
            VStack(spacing: 8) {
                ForEach(layout.top, id: \.user.id) { row($0) }
                if let viewerRow = layout.viewerRow {
                    if layout.gapBeforeViewer { RankGapMarker() }
                    row(viewerRow)
                }
            }
            if let message = layout.message {
                RankingMessage(text: message.text)
            }
        }
    }

    private func row(_ entry: LeaderboardEntry) -> some View {
        let isViewer = entry.user.id == state.viewer?.id
        return LeaderboardRow(
            entry: entry,
            value: leaderboardValue(kind, entry.value),
            isViewer: isViewer,
            onClick: { onProfileClick(entry.user) },
            medal: true,
            tinted: true,
            subtitle: isViewer ? rankingNudge(entry: entry, board: board, kind: kind, scope: state.scope) : nil
        )
    }
}

private struct RankingMessage: View {
    let text: String
    var action: String?
    var onAction: @MainActor () -> Void = {}

    var body: some View {
        VStack(spacing: 12) {
            Text(text)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .multilineTextAlignment(.center)
            if let action {
                Button(action, action: onAction).hydraButton(.outline, size: .regular)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

func rankingScopeLabel(_ scope: LeaderboardScope) -> String {
    scope == .global ? "Global" : "Friends"
}

func rankingPeriodLabel(_ period: LeaderboardPeriod) -> String {
    period == .week ? "This week" : "All time"
}

func gameMetricTitle(_ metric: LeaderboardMetric) -> String {
    switch metric.id {
    case LeaderboardMetric.playtime: "Playtime"
    case LeaderboardMetric.streak: "Play streak"
    default: metric.label
    }
}
