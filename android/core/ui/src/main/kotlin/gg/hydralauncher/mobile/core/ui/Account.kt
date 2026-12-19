package gg.hydralauncher.mobile.core.ui

import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import gg.hydralauncher.mobile.core.designsystem.component.EmptyState
import gg.hydralauncher.mobile.core.designsystem.component.HydraButton
import gg.hydralauncher.mobile.core.designsystem.icon.HydraIcons
import kotlinx.coroutines.launch

/** Whether a Hydra account is signed in, and how to start signing in (back to onboarding). */
@Immutable
class AccountAccess(val signedIn: Boolean, val signIn: () -> Unit)

/** App-wide account state provided by the app shell; signed in by default so previews behave as before. */
val LocalAccountAccess = compositionLocalOf { AccountAccess(signedIn = true, signIn = {}) }

/** Stands in for an account-only screen while signed out. */
@Composable
fun SignInPrompt(
    icon: ImageVector,
    title: String,
    message: String,
    modifier: Modifier = Modifier,
) {
    val account = LocalAccountAccess.current
    EmptyState(
        icon = icon,
        title = title,
        message = message,
        modifier = modifier,
        action = {
            HydraButton(
                text = stringResource(R.string.core_ui_sign_in),
                onClick = account.signIn,
                leadingIcon = HydraIcons.LogIn,
            )
        },
    )
}

/** Shows a snackbar for an account-only action a guest tried, with a Sign in action. */
@Composable
fun rememberSignInSnackbar(): (message: String) -> Unit {
    val account = LocalAccountAccess.current
    val snackbar = LocalSnackbarHostState.current
    val scope = rememberCoroutineScope()
    val actionLabel = stringResource(R.string.core_ui_sign_in)
    return { message ->
        scope.launch {
            if (snackbar.showSnackbar(message, actionLabel = actionLabel) == SnackbarResult.ActionPerformed) {
                account.signIn()
            }
        }
    }
}
