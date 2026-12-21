package gg.hydralauncher.mobile.feature.settings

import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppLanguageTest {
    private fun name(vararg tags: String) = appLanguageName(tags.map(Locale::forLanguageTag))

    @Test
    fun languageRowNamesTheAppLanguageInItself() {
        assertEquals("English", name("en"))
        assertEquals("Português (Brasil)", name("pt-BR"))
        assertEquals("Русский", name("ru"))
        assertEquals("Español", name("es"))
    }

    @Test
    fun aLanguageTheAppDoesNotShipFallsBackToEnglish() {
        assertEquals("English", name("de-DE"))
        assertEquals("Русский", name("de-DE", "ru-RU"))
    }

    @Test
    fun regionsMatchTheShippedLanguage() {
        assertEquals("Português (Brasil)", name("pt-PT"))
        assertEquals("English", name("en-GB"))
        assertEquals("Español", name("es-MX"))
    }

    @Test
    fun languageRowNeedsAndroid13() {
        assertFalse(languageRowSupported(26))
        assertFalse(languageRowSupported(32))
        assertTrue(languageRowSupported(33))
        assertTrue(languageRowSupported(37))
    }
}
