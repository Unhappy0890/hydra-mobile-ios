package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

/**
 * Base64 JSON carried by the auth page's final redirect, `hydralauncher://auth?payload=…`.
 * [expiresIn] is in seconds. The desktop also reads a `workwondersJwt`, which mobile ignores.
 */
@Serializable
data class AuthPayloadDto(
    val accessToken: String = "",
    val refreshToken: String = "",
    val expiresIn: Long = 0,
)

@Serializable
data class RefreshTokenRequestDto(val refreshToken: String)

/** A new access token for the same session; the refresh token itself doesn't rotate. */
@Serializable
data class RefreshTokenResponseDto(
    val accessToken: String = "",
    val expiresIn: Long = 0,
)
