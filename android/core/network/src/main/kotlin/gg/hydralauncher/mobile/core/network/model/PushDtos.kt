package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

@Serializable
data class RegisterPushTokenRequestDto(val installationId: String, val platform: String, val language: String)
