package gg.hydralauncher.mobile.core.ui

import java.util.Locale

object LegalLinks {
    private const val BASE = "https://legal.hydralauncher.gg"
    private const val PORTUGUESE = "pt"
    private const val PORTUGUESE_PATH = "/pt-BR"

    fun privacyPolicy(locale: Locale = Locale.getDefault()): String = page("privacy-policy.html", locale)

    fun termsOfUse(locale: Locale = Locale.getDefault()): String = page("terms-of-use.html", locale)

    private fun page(name: String, locale: Locale): String {
        val prefix = if (locale.language == PORTUGUESE) PORTUGUESE_PATH else ""
        return "$BASE$prefix/$name"
    }
}
