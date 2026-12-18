package gg.hydralauncher.mobile.push

import android.content.Context
import androidx.core.content.edit
import dagger.hilt.android.qualifiers.ApplicationContext
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class PushPreferences @Inject constructor(@ApplicationContext context: Context) {
    private val prefs by lazy { context.getSharedPreferences(PREFS, Context.MODE_PRIVATE) }

    var registered: Boolean
        get() = prefs.getBoolean(KEY_REGISTERED, false)
        set(value) = prefs.edit { putBoolean(KEY_REGISTERED, value) }

    var permissionAsked: Boolean
        get() = prefs.getBoolean(KEY_PERMISSION_ASKED, false)
        set(value) = prefs.edit { putBoolean(KEY_PERMISSION_ASKED, value) }

    var channelsVersion: Int
        get() = prefs.getInt(KEY_CHANNELS_VERSION, 0)
        set(value) = prefs.edit { putInt(KEY_CHANNELS_VERSION, value) }

    private companion object {
        const val PREFS = "hydra_push"
        const val KEY_REGISTERED = "registered"
        const val KEY_PERMISSION_ASKED = "permission_asked"
        const val KEY_CHANNELS_VERSION = "channels_version"
    }
}
