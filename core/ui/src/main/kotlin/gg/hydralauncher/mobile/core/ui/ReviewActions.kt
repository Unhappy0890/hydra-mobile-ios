package gg.hydralauncher.mobile.core.ui

import androidx.compose.material3.SnackbarDuration
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.res.stringResource
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.Vote
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

@Stable
class ReviewActions internal constructor(
    private val signedIn: () -> Boolean,
    private val canDelete: (Review) -> Boolean,
    private val vote: (Review, Vote) -> Unit,
    private val delete: (Review) -> Unit,
    private val promptSignIn: () -> Unit,
) {
    fun voteOn(review: Review): (Vote) -> Unit = { choice ->
        if (signedIn()) vote(review, choice) else promptSignIn()
    }

    fun deleteOf(review: Review): (() -> Unit)? = if (canDelete(review)) ({ delete(review) }) else null
}

@Composable
fun rememberReviewActions(
    onVote: suspend (Review, Vote) -> Boolean,
    onDelete: suspend (Review) -> Boolean,
    canDelete: (Review) -> Boolean = { it.isOwn },
): ReviewActions {
    val account = rememberUpdatedState(LocalAccountAccess.current)
    val snackbar = LocalSnackbarHostState.current
    val appScope = LocalAppCoroutineScope.current
    val promptSignIn = rememberSignInSnackbar()
    val voteRequest = rememberUpdatedState(onVote)
    val deleteRequest = rememberUpdatedState(onDelete)
    val deletable = rememberUpdatedState(canDelete)
    val signInToVote = stringResource(R.string.core_ui_review_sign_in_to_vote)
    val voteFailed = stringResource(R.string.core_ui_review_vote_failed)
    val deleted = stringResource(R.string.core_ui_review_deleted)
    val deleteFailed = stringResource(R.string.core_ui_review_delete_failed)

    fun CoroutineScope.toast(message: String) = launch { snackbar.showSnackbar(message, duration = SnackbarDuration.Short) }

    return remember(appScope, snackbar) {
        val voting = mutableSetOf<String>()
        ReviewActions(
            signedIn = { account.value.signedIn },
            canDelete = { deletable.value(it) },
            vote = { review, choice ->
                if (voting.add(review.id)) {
                    appScope.launch {
                        try {
                            if (!voteRequest.value(review, choice)) toast(voteFailed)
                        } finally {
                            voting.remove(review.id)
                        }
                    }
                }
            },
            delete = { review ->
                appScope.launch { toast(if (deleteRequest.value(review)) deleted else deleteFailed) }
            },
            promptSignIn = { promptSignIn(signInToVote) },
        )
    }
}
