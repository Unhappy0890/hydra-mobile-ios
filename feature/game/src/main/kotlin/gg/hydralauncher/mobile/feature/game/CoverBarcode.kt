package gg.hydralauncher.mobile.feature.game

/**
 * The 13 digits printed under the barcode on the back of a classic's cover. They're made from the
 * game's LaunchBox id and start with 2, the EAN prefix for in-store numbers, so they never spell a
 * real product's code. The last digit is the EAN-13 check digit.
 */
internal fun coverBarcodeDigits(objectId: String): String {
    val idDigits = objectId.filter(Char::isDigit).ifEmpty { objectId.hashCode().toUInt().toString() }
    val body = "2" + idDigits.takeLast(11).padStart(11, '0')
    return body + ean13CheckDigit(body)
}

internal fun ean13CheckDigit(first12: String): Int {
    require(first12.length == 12 && first12.all(Char::isDigit)) { "EAN-13 needs 12 digits, got \"$first12\"" }
    val sum = first12.mapIndexed { index, char -> (char - '0') * if (index % 2 == 0) 1 else 3 }.sum()
    return (10 - sum % 10) % 10
}

/** The 95 modules (true = bar) of an EAN-13 barcode for [digits], guards included. */
internal fun ean13Modules(digits: String): BooleanArray {
    require(digits.length == 13 && digits.all(Char::isDigit)) { "EAN-13 needs 13 digits, got \"$digits\"" }
    val parity = Ean13Parity[digits[0] - '0']
    val pattern = buildString {
        append("101")
        for (i in 1..6) {
            val digit = digits[i] - '0'
            append(if (parity[i - 1] == 'L') Ean13L[digit] else Ean13G[digit])
        }
        append("01010")
        for (i in 7..12) append(Ean13R[digits[i] - '0'])
        append("101")
    }
    return BooleanArray(pattern.length) { pattern[it] == '1' }
}

private val Ean13L = listOf("0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011")
private val Ean13G = listOf("0100111", "0110011", "0011011", "0100001", "0011101", "0111001", "0000101", "0010001", "0001001", "0010111")
private val Ean13R = listOf("1110010", "1100110", "1101100", "1000010", "1011100", "1001110", "1010000", "1000100", "1001000", "1110100")
private val Ean13Parity = listOf("LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL")
