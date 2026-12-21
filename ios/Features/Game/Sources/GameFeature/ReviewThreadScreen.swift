import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug): `thread.reply` (the field focused, keyboard up), `thread.draft`
/// (text typed, Send showing), `thread.report`, `thread.reportReply`, `thread.deleteReply` (on
/// your reply in `subpages.fixtures`), `thread.deleteReview` (with `thread.own`). Sample data:
/// `subpages.fixtures` (nine replies, one yours, one blocked), `thread.own` (the review is yours),
/// `thread.blocked` (its author is blocked), `thread.unplayed` (under an hour played),
/// `subpages.failed`, `subpages.notFound`, `subpages.loading`.
public struct ReviewThreadScreen: View {
    @State private var model: ReviewThreadViewModel
    @State private var reportTarget: ThreadReportTarget?
    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.dismiss) private var dismiss
    @Environment(\.toast) private var toast
    @Environment(\.signInSnackbar) private var promptSignIn

    public init(gameId: String, reviewId: String, recompilationSlug: String?, dependencies: HydraDependencies) {
        #if DEBUG
        let dependencies = dependencies.withDebugFixtures()
        #endif
        _model = State(initialValue: ReviewThreadViewModel(
            gameId: gameId,
            reviewId: reviewId,
            recompilationSlug: recompilationSlug,
            catalogue: dependencies.catalogue,
            library: dependencies.library
        ))
    }

    public var body: some View {
        ReviewThreadContent(
            model: model,
            onProfileClick: { navigate(profileRoute($0)) },
            onVoteReview: { vote in
                guard account.signedIn else { return promptSignIn(String(localized: "Sign in to vote on reviews", bundle: #bundle)) }
                model.voteReview(vote)
            },
            onVoteReply: { reply, vote in
                guard account.signedIn else { return promptSignIn(String(localized: "Sign in to vote on reviews", bundle: #bundle)) }
                model.voteReply(reply.id, vote)
            },
            onReport: { reportTarget = $0 },
            onSignIn: account.requestSignIn
        )
        .hydraSheet(item: $reportTarget) { target in
            ReviewReportSheet(forReply: target != .review, onDismiss: { reportTarget = nil }) { reason, description in
                reportTarget = nil
                report(target, reason: reason, description: description)
            }
        }
        .task(id: model.attempt) { await model.loadReview() }
        .task { model.start() }
        .task { await model.observeUpdates() }
        .task { await model.observePlaytime() }
        .task { await handleEvents() }
    }

    private func handleEvents() async {
        for await event in model.events.stream() {
            if event == .reviewDeleted { dismiss() }
            toast(Toast(event.message, style: event.isFailure ? .failure : .success))
        }
    }

    /// Runs past the screen, like Android's app scope: the toast still comes if they leave.
    private func report(_ target: ThreadReportTarget, reason: ReviewReportReason, description: String) {
        let model = model
        let toast = toast
        Task {
            let result = switch target {
            case .review: await model.reportReview(reason, description)
            case let .reply(id): await model.reportReply(id, reason, description)
            }
            toast(Toast(result.message, style: result == .sent ? .success : result == .failed ? .failure : .info))
        }
    }
}
