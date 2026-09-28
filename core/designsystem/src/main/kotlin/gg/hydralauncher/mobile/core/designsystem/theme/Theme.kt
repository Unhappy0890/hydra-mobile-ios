package gg.hydralauncher.mobile.core.designsystem.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp

val HydraColorScheme = darkColorScheme(
    primary = HydraColors.Muted,
    onPrimary = HydraColors.Background,
    primaryContainer = HydraColors.Muted,
    onPrimaryContainer = HydraColors.Background,
    inversePrimary = HydraColors.BrandBlue,
    secondary = HydraColors.Body,
    onSecondary = HydraColors.Background,
    secondaryContainer = HydraColors.Indicator,
    onSecondaryContainer = HydraColors.Muted,
    tertiary = HydraColors.BrandTeal,
    onTertiary = HydraColors.SurfaceLowest,
    background = HydraColors.Background,
    onBackground = HydraColors.Muted,
    surface = HydraColors.Background,
    onSurface = HydraColors.Muted,
    surfaceVariant = HydraColors.SurfaceLow,
    onSurfaceVariant = HydraColors.Body,
    surfaceContainerLowest = HydraColors.SurfaceLowest,
    surfaceContainerLow = HydraColors.SurfaceLow,
    surfaceContainer = HydraColors.NavigationBar,
    surfaceContainerHigh = HydraColors.SurfaceHigh,
    surfaceContainerHighest = HydraColors.SurfaceHighest,
    surfaceTint = HydraColors.Background,
    inverseSurface = HydraColors.Muted,
    inverseOnSurface = HydraColors.Background,
    outline = HydraColors.Secondary,
    outlineVariant = HydraColors.Border,
    error = HydraColors.ErrorText,
    onError = HydraColors.Background,
    errorContainer = HydraColors.Error,
    onErrorContainer = HydraColors.Muted,
    scrim = HydraColors.Scrim,
)

/** Hydra components use 8dp; Material chrome (sheets, dialogs) keeps its own shapes. */
val HydraShapes = Shapes(
    extraSmall = RoundedCornerShape(4.dp),
    small = RoundedCornerShape(6.dp),
    medium = RoundedCornerShape(8.dp),
    large = RoundedCornerShape(16.dp),
    extraLarge = RoundedCornerShape(28.dp),
)

@Composable
fun HydraTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = HydraColorScheme,
        typography = HydraTypography,
        shapes = HydraShapes,
        content = content,
    )
}
