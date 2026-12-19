package gg.hydralauncher.mobile.feature.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CoverBarcodeTest {
    @Test
    fun `check digit matches a known EAN-13`() {
        // 4006381333931 is a real EAN-13 often used as the textbook example.
        assertEquals(1, ean13CheckDigit("400638133393"))
        assertEquals(8, ean13CheckDigit("200000000000"))
    }

    @Test
    fun `digits start with the in-store prefix and end with a valid check digit`() {
        val digits = coverBarcodeDigits("22376")
        assertEquals("2000000223766", digits)
        assertEquals(13, digits.length)
        assertTrue(digits.startsWith("2"))
        assertEquals(ean13CheckDigit(digits.take(12)), digits.last() - '0')
    }

    @Test
    fun `long ids keep their last eleven digits`() {
        assertEquals("2" + "45678901234", coverBarcodeDigits("12345678901234").take(12))
    }

    @Test
    fun `ids without digits still give thirteen digits`() {
        val digits = coverBarcodeDigits("abc")
        assertEquals(13, digits.length)
        assertTrue(digits.all(Char::isDigit))
    }

    @Test
    fun `modules have guards and the right width`() {
        val modules = ean13Modules("4006381333931")
        assertEquals(95, modules.size)
        val bits = modules.joinToString("") { if (it) "1" else "0" }
        assertEquals("101", bits.take(3))
        assertEquals("01010", bits.substring(45, 50))
        assertEquals("101", bits.takeLast(3))
        // First digit 4 → parity LGLLGG; the second digit (0) is encoded with L.
        assertEquals("0001101", bits.substring(3, 10))
    }
}
