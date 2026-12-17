import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// The whole library as cover cards (LBX-1099), like desktop: pinned games, then every game in
/// the chosen order, a page at a time.
struct ProfileLibraryTab: View {
    let profile: UserProfile
    let state: ProfileLibraryState
    let columns: Int
    let isSelf: Bool
    let onSortClick: @MainActor () -> Void
    let onGameClick: @MainActor (LibraryGame) -> Void
    let onGameLongClick: @MainActor (LibraryGame) -> Void
    let onRetry: @MainActor () -> Void

    var body: some View {
        let filtered = state.platform != .all
        HStack(spacing: 0) {
            Text([state.sort.label, filtered ? state.platform.label : nil].compactMap(\.self).joined(separator: " · "))
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            SortFilterAction(active: filtered, onClick: onSortClick)
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.top, 8)
        if !state.pinned.isEmpty {
            LibrarySectionTitle(icon: .pin, title: "Pinned", count: String(state.pinned.count))
            gameRows(state.pinned)
        }
        LibrarySectionTitle(icon: nil, title: "Library", count: libraryCount)
        gameRows(state.games)
        if state.loading {
            CoverSkeletonRow(columns: columns)
        } else if state.failed {
            LoadMoreFailed(onRetry: onRetry)
        } else if state.games.isEmpty {
            EmptyState(
                icon: .gamepad,
                title: "Hmmm… nothing here",
                message: isSelf ? "You haven't played any games recently. It's time to change that!" : "No games to show here."
            )
        }
    }

    /// The library's size once it's known, else the profile's game count; nothing for none.
    private var libraryCount: String? {
        let count = state.total ?? profile.stats.games
        return count > 0 ? String(count) : nil
    }

    private func gameRows(_ games: [LibraryGame]) -> some View {
        let playingId = profile.currentGame?.game.id
        let showAchievements = profile.user.isCloudSubscriber
        return ForEach(games.chunked(columns), id: \.first?.game.id) { row in
            HStack(alignment: .top, spacing: ProfileLayout.cardSpacing) {
                ForEach(row, id: \.game.id) { game in
                    LibraryGameCard(
                        entry: shown(game, showAchievements: showAchievements),
                        onClick: { onGameClick(game) },
                        onLongClick: longClick(game),
                        playingNow: game.game.id == playingId
                    )
                    .frame(maxWidth: .infinity)
                }
                ForEach(0..<(columns - row.count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, ProfileLayout.cardSpacing)
        }
    }

    /// Only your own games have the pin and favourite actions.
    private func longClick(_ game: LibraryGame) -> (@MainActor () -> Void)? {
        guard isSelf else { return nil }
        let action = onGameLongClick
        return { action(game) }
    }

    /// Store badges are the owner's business; desktop only shows them on your own profile.
    private func shown(_ game: LibraryGame, showAchievements: Bool) -> LibraryGame {
        var game = game
        game.hasSteamImport = isSelf && game.hasSteamImport
        game.hasEpicImport = isSelf && game.hasEpicImport
        if !showAchievements { game.achievementsTotal = 0 }
        return game
    }
}

private struct LibrarySectionTitle: View {
    let icon: HydraIcon?
    let title: String
    let count: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let icon {
                HydraIconImage(icon, size: 16)
                    .font(.footnote)
                    .foregroundStyle(HydraColors.secondary)
            }
            Text(title)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
            if let count {
                Text(count)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }
}

/// Covers still loading: a row of placeholders the size of the cards.
private struct CoverSkeletonRow: View {
    let columns: Int

    var body: some View {
        HStack(spacing: ProfileLayout.cardSpacing) {
            ForEach(0..<columns, id: \.self) { _ in
                RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
                    .fill(HydraColors.surfaceHighest.opacity(0.55))
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, ProfileLayout.cardSpacing)
        .accessibilityHidden(true)
    }
}

/// "Couldn't load more" and Try again.
private struct LoadMoreFailed: View {
    let onRetry: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text("Couldn't load more")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
            Button("Try again", action: onRetry)
                .hydraButton(.text(color: HydraColors.muted))
        }
        .frame(maxWidth: .infinity)
        .padding(16)
    }
}

/// Each review opens its thread (LBX-1099); the game in its header opens the game.
struct ProfileReviewsTab: View {
    let profile: UserProfile
    let reviewActions: ReviewActions
    @Environment(\.navigate) private var navigate

    var body: some View {
        if profile.reviews.isEmpty {
            EmptyState(icon: .star, title: "No reviews yet", message: "Reviews will show up here once they are written.")
        } else {
            Color.clear.frame(height: 12)
            ForEach(profile.reviews, id: \.id) { review in
                ReviewCard(
                    review: review,
                    header: .game,
                    onHeaderClick: { navigate(.game(gameId: review.game.id)) },
                    onClick: { navigate(.reviewThread(gameId: review.game.id, reviewId: review.id)) },
                    onVote: reviewActions.voteOn(review),
                    onDelete: reviewActions.deleteOf(review),
                    onReport: reviewActions.reportOf(review)
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
        }
    }
}

extension ProfileLibrarySort {
    var label: String {
        switch self {
        case .playedRecently: "Played recently"
        case .playtime: "Playtime"
        case .achievements: "Achievements earned"
        }
    }
}

extension ProfileLibraryPlatform {
    var label: String {
        switch self {
        case .all: "All"
        case .pc: "PC"
        case .classics: "Classics"
        }
    }
}

#Preview("Library tab") {
    ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
            ProfileLibraryTab(
                profile: FakeData.profile(for: FakeData.me),
                state: ProfileLibraryState(pinned: Array(FakeData.libraryGames.prefix(1)), games: FakeData.libraryGames, total: FakeData.libraryGames.count, nextSkip: nil),
                columns: 3,
                isSelf: true,
                onSortClick: {},
                onGameClick: { _ in },
                onGameLongClick: { _ in },
                onRetry: {}
            )
        }
    }
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
