package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.model.GameRegion
import gg.hydralauncher.mobile.core.model.SystemRequirements
import gg.hydralauncher.mobile.core.network.model.SteamAppDetailsDto
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

private val SONY_PREFIXES = mapOf(
    GameRegion.Usa to setOf("SCUS", "SLUS", "SCUD", "SLUD", "BCUS", "BLUS", "BCUD", "NPUA", "NPUB"),
    GameRegion.Europe to setOf("SCES", "SLES", "SCED", "SLED", "BCES", "BLES", "BCED", "NPEA", "NPEB"),
    GameRegion.Japan to setOf("SCPS", "SLPS", "SLPM", "SIPS", "PAPX", "PCPX", "SRPM", "BCJS", "BLJS", "BLJM", "NPJA", "NPJB", "NPJD"),
    GameRegion.Korea to setOf("SCKA", "SLKA", "BCKS", "BLKS", "BCKD"),
    GameRegion.Asia to setOf("BCAS", "BLAS", "NPHA", "NPHB"),
)

private val PSP_SERIAL = Regex("^(?:UL|UC|NP)([A-Z])[A-Z][-_ .]?\\d{5}$")
private val DOLPHIN_ID = Regex("^[A-Z0-9]{6}$")

private val DOLPHIN_PLATFORMS = listOf("gamecube", "wii")

private fun regionOf(sku: String, dolphin: Boolean): GameRegion? {
    val code = sku.trim().uppercase()
    SONY_PREFIXES.entries.firstOrNull { (_, prefixes) -> code.take(4) in prefixes }?.let { return it.key }
    PSP_SERIAL.find(code)?.let { match ->
        return when (match.groupValues[1]) {
            "U" -> GameRegion.Usa
            "E" -> GameRegion.Europe
            "J" -> GameRegion.Japan
            "K" -> GameRegion.Korea
            "A", "H" -> GameRegion.Asia
            else -> null
        }
    }
    if (dolphin && DOLPHIN_ID.matches(code)) {
        return when (code[3]) {
            'B', 'E', 'N' -> GameRegion.Usa
            'D', 'F', 'H', 'I', 'L', 'M', 'P', 'R', 'S', 'U', 'V', 'X', 'Y', 'Z' -> GameRegion.Europe
            'J' -> GameRegion.Japan
            'K', 'Q', 'T' -> GameRegion.Korea
            'W' -> GameRegion.Asia
            else -> null
        }
    }
    return null
}

internal fun regionsOf(skus: List<String>, platform: String?): List<GameRegion> {
    val dolphin = platform?.lowercase()?.let { name -> DOLPHIN_PLATFORMS.any { it in name } } == true
    return skus.mapNotNullTo(mutableSetOf()) { regionOf(it, dolphin) }.sortedBy { it.ordinal }
}

internal fun SteamAppDetailsDto.requirements(): SystemRequirements? {
    val requirements = pcRequirements as? JsonObject ?: return null
    fun html(key: String) = (requirements[key] as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }
    val minimum = html("minimum")
    val recommended = html("recommended")
    if (minimum == null && recommended == null) return null
    return SystemRequirements(minimum, recommended)
}
