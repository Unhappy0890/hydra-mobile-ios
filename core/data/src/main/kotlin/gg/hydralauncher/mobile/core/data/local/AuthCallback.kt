package gg.hydralauncher.mobile.core.data.local

import gg.hydralauncher.mobile.core.model.AuthSession
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.AuthPayloadDto
import java.net.URLDecoder
import java.util.Base64
import kotlinx.serialization.decodeFromString

/**
 * Reads the hosted auth page's final redirect, `hydralauncher://auth?payload=<base64 JSON>`,
 * the same way the desktop's `HydraApi.handleExternalAuth` does.
 */
internal object AuthCallback {
    const val PREFIX = "hydralauncher://auth"

    /** Refresh a little before the server-side expiry, like the desktop. */
    private const val EXPIRY_MARGIN_MS = 5 * 60 * 1000L

    /** `hydralauncher://auth` exactly, optionally followed by a query; not `hydralauncher://authx`. */
    fun matches(url: String): Boolean =
        url.startsWith(PREFIX) && (url.length == PREFIX.length || url[PREFIX.length] in "/?#")

    fun expiresAt(nowMillis: Long, expiresInSeconds: Long): Long =
        nowMillis + expiresInSeconds * 1000 - EXPIRY_MARGIN_MS

    fun parse(url: String, nowMillis: Long): AuthSession? {
        if (!matches(url)) return null
        val raw = url.substringAfter('?', missingDelimiterValue = "")
            .split('&')
            .firstOrNull { it.startsWith("payload=") }
            ?.removePrefix("payload=")
            ?: return null
        // Keep '+' literal: it's a base64 character here, not an encoded space.
        val encoded = runCatching { URLDecoder.decode(raw.replace("+", "%2B"), "UTF-8") }.getOrNull() ?: return null
        val json = decodeBase64(encoded) ?: return null
        val payload = runCatching { HydraJson.decodeFromString<AuthPayloadDto>(json) }.getOrNull() ?: return null
        if (payload.accessToken.isBlank() || payload.refreshToken.isBlank()) return null
        return AuthSession(
            accessToken = payload.accessToken,
            refreshToken = payload.refreshToken,
            expiresAtMillis = expiresAt(nowMillis, payload.expiresIn),
        )
    }

    private fun decodeBase64(value: String): String? =
        listOf(Base64.getDecoder(), Base64.getUrlDecoder(), Base64.getMimeDecoder())
            .firstNotNullOfOrNull { decoder -> runCatching { String(decoder.decode(value), Charsets.UTF_8) }.getOrNull() }
}
