package gg.hydralauncher.mobile.feature.game

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

/** Review form draft; [isOpen] drives the bottom sheet. */
data class ReviewDraft(
    val isOpen: Boolean = false,
    val score: Int = 0,
    val text: String = "",
    val isSubmitting: Boolean = false,
) {
    val canSubmit: Boolean get() = score in 1..5 && text.isNotBlank() && !isSubmitting
}

/** Review form state shared by the game page and the reviews page. */
internal class ReviewComposer {
    private val state = MutableStateFlow(ReviewDraft())
    val draft: StateFlow<ReviewDraft> = state.asStateFlow()

    fun open(score: Int = 0) {
        state.update { it.copy(isOpen = true, score = score) }
    }

    fun setScore(score: Int) {
        state.update { it.copy(score = score) }
    }

    fun setText(text: String) {
        state.update { it.copy(text = text.take(MAX_REVIEW_LENGTH)) }
    }

    fun dismiss() {
        state.update { it.copy(isOpen = false) }
    }

    /** Posts the draft with [post]; clears it once posted, keeps it for another try otherwise. Null when it wasn't sent. */
    suspend fun submit(post: suspend (score: Int, text: String) -> Boolean): Boolean? {
        val draft = state.value
        if (!draft.canSubmit) return null
        state.update { it.copy(isSubmitting = true) }
        val posted = try {
            post(draft.score, draft.text.trim())
        } finally {
            state.update { it.copy(isSubmitting = false) }
        }
        if (posted) state.value = ReviewDraft()
        return posted
    }

    companion object {
        const val MAX_REVIEW_LENGTH = 1000
    }
}
