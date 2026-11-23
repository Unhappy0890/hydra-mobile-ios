package gg.hydralauncher.mobile.feature.friends.navigation

import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import androidx.navigation.toRoute
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.ui.ProvideNavTransition
import gg.hydralauncher.mobile.core.ui.navigateOnce
import gg.hydralauncher.mobile.feature.friends.chat.ConversationScreen
import gg.hydralauncher.mobile.feature.friends.chat.OfficialChatScreen
import kotlinx.serialization.Serializable

/** A direct conversation, with the friend as the previous screen showed them. */
@Serializable
data class ConversationRoute(
    val friendId: String,
    val displayName: String,
    val avatarUrl: String? = null,
    val isCloudSubscriber: Boolean = false,
)

fun NavController.navigateToConversation(friend: UserSummary) =
    navigateOnce(ConversationRoute(friend.id, friend.displayName, friend.avatarUrl, friend.isCloudSubscriber)) {
        // Opening the same conversation again (from a profile it links to) goes back to it.
        launchSingleTop = true
    }

fun NavGraphBuilder.conversationScreen(
    onBack: () -> Unit,
    onProfileClick: (UserSummary) -> Unit,
    onGameClick: (String) -> Unit,
) {
    composable<ConversationRoute> { entry ->
        ProvideNavTransition {
            if (entry.toRoute<ConversationRoute>().friendId == OfficialChatRepository.SENDER_ID) {
                OfficialChatScreen(onBack = onBack)
            } else {
                ConversationScreen(onBack = onBack, onProfileClick = onProfileClick, onGameClick = onGameClick)
            }
        }
    }
}
