package gg.hydralauncher.mobile.core.model

/**
 * Tokens from Hydra's hosted sign-in page (same payload the desktop receives).
 * [expiresAtMillis] already has a safety margin taken off.
 */
data class AuthSession(
    val accessToken: String,
    val refreshToken: String,
    val expiresAtMillis: Long,
)

enum class AccountPage(val path: String) {
    Email("/update-email"),
    Password("/update-password"),
    Delete("/delete-account"),
}
