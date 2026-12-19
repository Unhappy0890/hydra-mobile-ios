package gg.hydralauncher.mobile.core.data.auth

import android.content.Context
import android.content.SharedPreferences
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.model.AuthSession
import java.util.Base64
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** Where the session outlives the process. Blocking; call off the main thread. */
internal interface SessionStore {
    /** The stored session, or null when there's none or it can't be read right now. */
    fun read(): AuthSession?
    fun write(session: AuthSession)
    fun clear()
}

/** The session as one [SessionCipher]-sealed blob in app-private preferences. */
@Singleton
internal class EncryptedSessionStore @Inject constructor(
    @ApplicationContext private val context: Context,
    private val cipher: SessionCipher,
) : SessionStore {

    private val prefs: SharedPreferences by lazy { context.getSharedPreferences(PREFS, Context.MODE_PRIVATE) }

    override fun read(): AuthSession? {
        // Plaintext tokens from builds before the session was encrypted.
        context.deleteSharedPreferences(LEGACY_PREFS)
        val blob = prefs.getString(KEY_SESSION, null) ?: return null
        return when (val opened = openSession(blob, cipher)) {
            is OpenedSession.Readable -> opened.session
            OpenedSession.Unreadable -> null.also { clear() }
            // A Keystore hiccup: signed out for now, but the blob may open next launch.
            OpenedSession.Unavailable -> null
        }
    }

    override fun write(session: AuthSession) {
        prefs.edit().putString(KEY_SESSION, sealSession(session, cipher)).commit()
    }

    override fun clear() {
        prefs.edit().remove(KEY_SESSION).commit()
    }

    private companion object {
        const val PREFS = "hydra_auth"
        const val LEGACY_PREFS = "hydra_session"
        const val KEY_SESSION = "session"
    }
}

internal sealed interface OpenedSession {
    data class Readable(val session: AuthSession) : OpenedSession

    /** Can never be read (lost key, tampering, garbage): drop it. */
    data object Unreadable : OpenedSession

    /** Couldn't be read this time; keep it. */
    data object Unavailable : OpenedSession
}

@Serializable
private data class StoredSession(
    val accessToken: String,
    val refreshToken: String,
    val expiresAtMillis: Long,
)

private val StoreJson = Json { ignoreUnknownKeys = true }

internal fun sealSession(session: AuthSession, cipher: SessionCipher): String {
    val json = StoreJson.encodeToString(
        StoredSession.serializer(),
        StoredSession(session.accessToken, session.refreshToken, session.expiresAtMillis),
    )
    return Base64.getEncoder().encodeToString(cipher.encrypt(json.toByteArray(Charsets.UTF_8)))
}

internal fun openSession(blob: String, cipher: SessionCipher): OpenedSession = try {
    val plain = cipher.decrypt(Base64.getDecoder().decode(blob))
    val stored = StoreJson.decodeFromString(StoredSession.serializer(), plain.toString(Charsets.UTF_8))
    OpenedSession.Readable(AuthSession(stored.accessToken, stored.refreshToken, stored.expiresAtMillis))
} catch (e: SessionUnreadableException) {
    OpenedSession.Unreadable
} catch (e: IllegalArgumentException) {
    // Bad base64 or JSON (SerializationException is one too).
    OpenedSession.Unreadable
} catch (e: Exception) {
    OpenedSession.Unavailable
}
