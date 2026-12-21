import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug): `reviews.sheet` (the review sheet at four stars), `reviews.report`
/// (the report sheet on the first review you didn't write), `reviews.scrolled`. Sample data:
/// `subpages.fixtures` (your own review, a translated and a blocked one), `subpages.failed`,
/// `subpages.loading`.
public struct ReviewsScreen: View {
    @State private var model: ReviewsViewModel
    @State private var reviewActions: ReviewActions
    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @Environment(\.signInSnackbar) private var promptSignIn

    public init(gameId: String, recompilationSlug: String?, recompilationName: String?, dependencies: HydraDependencies) {
        #if DEBUG
        let dependencies = dependencies.withDebugFixtures()
        #endif
        let model = ReviewsViewModel(
            gameId: gameId,
            recompilationSlug: recompilationSlug,
            recompilationName: recompilationName,
            catalogue: dependencies.catalogue,
            recompilations: dependencies.recompilations
        )
        _model = State(initialValue: model)
        _reviewActions = State(initialValue: ReviewActions(onVote: model.voteReview, onDelete: model.deleteReview, onReport: model.reportReview))
    }

    public var body: some View {
        ReviewsContent(
            model: model,
            reviewActions: reviewActions,
            onRefresh: refresh,
            onProfileClick: { navigate(profileRoute($0)) },
            onReviewClick: { navigate(GameRoutes.reviewThread(gameId: model.gameId, reviewId: $0, recompilationSlug: model.recompilationSlug)) },
            onWriteReview: writeReview,
            onSubmitReview: submitReview
        )
        .reviewActionsHost(reviewActions)
        .task(id: model.detailsAttempt) { await model.loadDetails() }
        .task { model.start() }
        .task { await model.observeUpdates() }
        .task { await model.observeDeletions() }
        .task(id: account.signedIn) { await model.loadReviewed(signedIn: account.signedIn) }
        #if DEBUG
        .task { await openDebugState() }
        #endif
    }

    private func refresh() async {
        if await !model.pullToRefresh(signedIn: account.signedIn) {
            toast(Toast(String(localized: "Couldn't load reviews", bundle: #bundle), style: .failure))
        }
    }

    private func writeReview(score: Int) {
        guard account.signedIn else { return promptSignIn(String(localized: "Sign in to review games", bundle: #bundle)) }
        model.openReview(score: score)
    }

    private func submitReview() {
        let model = model
        let toast = toast
        Task {
            guard let posted = await model.submitReview() else { return }
            if posted { HydraHaptics.success() } else { HydraHaptics.error() }
            toast(posted ? Toast(String(localized: "Review submitted", bundle: #bundle), style: .success) : Toast(String(localized: "Couldn't post your review. Try again.", bundle: #bundle), style: .failure))
        }
    }

    #if DEBUG
    private func openDebugState() async {
        if debugOpens("reviews.sheet") { model.openReview(score: 4) }
        if debugOpens("reviews.report") {
            // Wait for the first page, then open the sheet on a review someone else wrote.
            for _ in 0..<40 {
                if case let .success(page) = model.uiState, let review = page.feed.reviews.first(where: { !$0.isOwn }) {
                    reviewActions.reportOf(review)?()
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
    #endif
}
