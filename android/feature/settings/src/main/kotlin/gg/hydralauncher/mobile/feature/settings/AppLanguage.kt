package gg.hydralauncher.mobile.feature.settings

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.annotation.ChecksSdkIntAtLeast
import androidx.annotation.RequiresApi
import java.util.Locale

internal val AppLanguageTags = listOf("en", "pt-BR", "ru", "es")

internal fun languageRowSupported(sdk: Int): Boolean = sdk >= Build.VERSION_CODES.TIRAMISU

@ChecksSdkIntAtLeast(api = Build.VERSION_CODES.TIRAMISU)
internal fun showsLanguageRow(): Boolean = languageRowSupported(Build.VERSION.SDK_INT)

internal fun appLanguageName(preferences: List<Locale>, shipped: List<String> = AppLanguageTags): String {
    val tag = preferences.firstNotNullOfOrNull { preferred ->
        shipped.firstOrNull { Locale.forLanguageTag(it).language == preferred.language }
    } ?: shipped.first()
    val locale = Locale.forLanguageTag(tag)
    return locale.getDisplayName(locale).replaceFirstChar { it.titlecase(locale) }
}

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
internal fun openAppLanguageSettings(context: Context) {
    runCatching {
        context.startActivity(Intent(Settings.ACTION_APP_LOCALE_SETTINGS, Uri.fromParts("package", context.packageName, null)))
    }
}
