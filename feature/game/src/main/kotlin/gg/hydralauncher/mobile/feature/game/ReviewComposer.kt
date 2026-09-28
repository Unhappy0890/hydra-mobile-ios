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
) {
    val canSubmit: Boolean get() = score in 1..5 && text.isNotBlank()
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

    private var submitting = false

    /** Posts the draft with [post]; clears it once posted, keeps it for another try otherwise. */
    suspend fun submit(post: suspend (score: Int, text: String) -> Boolean): Boolean {
        val draft = state.value
        if (!draft.canSubmit || submitting) return false
        submitting = true
        val posted = try {
            post(draft.score, draft.text.trim())
        } finally {
            submitting = false
        }
        if (posted) state.value = ReviewDraft()
        return posted
    }

    companion object {
        const val MAX_REVIEW_LENGTH = 1000
    }
}
