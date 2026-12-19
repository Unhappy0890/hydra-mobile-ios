package gg.hydralauncher.mobile.core.data.auth

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.inject.Inject
import javax.inject.Singleton

/** Seals the stored session. */
internal interface SessionCipher {
    fun encrypt(plain: ByteArray): ByteArray

    /** Throws [SessionUnreadableException] when [sealed] can never be opened; other errors may be transient. */
    fun decrypt(sealed: ByteArray): ByteArray
}

internal class SessionUnreadableException(message: String, cause: Throwable? = null) : Exception(message, cause)

/**
 * AES-256-GCM with a key that never leaves the Android Keystore, laid out as
 * `version | iv | ciphertext and tag`. The key needs no user authentication, so the session can
 * refresh in the background. Keys aren't backed up, so a restored copy can't be opened.
 */
@Singleton
internal class KeystoreSessionCipher @Inject constructor() : SessionCipher {

    private val lock = Any()

    override fun encrypt(plain: ByteArray): ByteArray {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        // The Keystore picks the IV; it rejects one supplied by the caller.
        cipher.init(Cipher.ENCRYPT_MODE, synchronized(lock) { existingKey() ?: generateKey() })
        val iv = cipher.iv
        check(iv.size == IV_BYTES) { "Unexpected IV size ${iv.size}" }
        return byteArrayOf(VERSION) + iv + cipher.doFinal(plain)
    }

    override fun decrypt(sealed: ByteArray): ByteArray {
        if (sealed.size <= HEADER_BYTES || sealed[0] != VERSION) throw SessionUnreadableException("Unknown session format")
        val key = synchronized(lock) { existingKey() } ?: throw SessionUnreadableException("No session key")
        try {
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, sealed, 1, IV_BYTES))
            return cipher.doFinal(sealed, HEADER_BYTES, sealed.size - HEADER_BYTES)
        } catch (e: AEADBadTagException) {
            throw SessionUnreadableException("Session was tampered with or sealed by another key", e)
        } catch (e: KeyPermanentlyInvalidatedException) {
            throw SessionUnreadableException("Session key was invalidated", e)
        }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }

    private fun existingKey(): SecretKey? {
        val store = keyStore()
        return try {
            store.getKey(ALIAS, null) as? SecretKey
        } catch (e: UnrecoverableKeyException) {
            store.deleteEntry(ALIAS)
            null
        }
    }

    private fun generateKey(): SecretKey = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        .apply {
            init(
                KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
        }
        .generateKey()

    private companion object {
        const val ANDROID_KEYSTORE = "AndroidKeyStore"
        const val ALIAS = "hydra_session"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val VERSION: Byte = 1
        const val IV_BYTES = 12
        const val HEADER_BYTES = 1 + IV_BYTES
        const val TAG_BITS = 128
    }
}
