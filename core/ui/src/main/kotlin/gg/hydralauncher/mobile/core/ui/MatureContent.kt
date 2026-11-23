package gg.hydralauncher.mobile.core.ui

import android.os.Build
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.window.DialogProperties
import gg.hydralauncher.mobile.core.designsystem.theme.HydraColors

@Composable
fun MatureContentDialog(
    title: String,
    message: String,
    onContinue: () -> Unit,
    onGoBack: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onGoBack,
        properties = DialogProperties(dismissOnClickOutside = false),
        containerColor = HydraColors.SurfaceHigh,
        titleContentColor = HydraColors.Muted,
        textContentColor = HydraColors.Body,
        title = { Text(title) },
        text = { Text(message) },
        confirmButton = {
            TextButton(onClick = onContinue) {
                Text(stringResource(R.string.core_ui_mature_continue), color = HydraColors.Muted)
            }
        },
        dismissButton = {
            TextButton(onClick = onGoBack) {
                Text(stringResource(R.string.core_ui_mature_go_back), color = HydraColors.Body)
            }
        },
    )
}

@Composable
fun MatureGameDialog(gameTitle: String, onContinue: () -> Unit, onGoBack: () -> Unit) {
    MatureContentDialog(
        title = stringResource(R.string.core_ui_mature_game_title),
        message = stringResource(R.string.core_ui_mature_game_message, gameTitle),
        onContinue = onContinue,
        onGoBack = onGoBack,
    )
}

fun Modifier.matureCover(active: Boolean, radius: Dp, dim: Float): Modifier {
    if (!active) return this
    val blurs = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    val scrim = Color.Black.copy(alpha = if (blurs) dim else MATURE_COVER_WITHOUT_BLUR)
    return (if (blurs) blur(radius) else this).drawWithContent {
        drawContent()
        drawRect(scrim)
    }
}

private const val MATURE_COVER_WITHOUT_BLUR = 0.92f
