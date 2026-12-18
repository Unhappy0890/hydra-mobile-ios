package gg.hydralauncher.mobile

import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.PowerManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import dagger.hilt.android.AndroidEntryPoint
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.push.PushIntents
import gg.hydralauncher.mobile.push.PushNotifier
import gg.hydralauncher.mobile.ui.HydraApp
import gg.hydralauncher.mobile.ui.HydraAppViewModel
import gg.hydralauncher.mobile.ui.LaunchState
import javax.inject.Inject

@AndroidEntryPoint
class HydraActivity : ComponentActivity() {
    @Inject lateinit var displayPreferences: DisplayPreferencesRepository
    @Inject lateinit var pushNotifier: PushNotifier
    private val appViewModel: HydraAppViewModel by viewModels()
    private var openedAnotherApp = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // The system splash is a blank #0D0D0D: on first entrance the animated splash
        // draws the logo itself, so a static one here would vanish and redraw.
        installSplashScreen().setKeepOnScreenCondition { appViewModel.launchState.value == LaunchState.Loading }
        // Hydra is dark-only: always use light system bar icons.
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) openPush(intent)
        setContent {
            HydraApp(appViewModel)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        openPush(intent)
    }

    override fun onResume() {
        super.onResume()
        openedAnotherApp = false
    }

    @Suppress("OVERRIDE_DEPRECATION", "DEPRECATION")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        super.startActivityForResult(intent, requestCode, options)
        openedAnotherApp = true
    }

    override fun onStop() {
        super.onStop()
        val userLeft = !isChangingConfigurations && !openedAnotherApp && getSystemService(PowerManager::class.java).isInteractive
        if (userLeft) applyLauncherIcon(displayPreferences.preferences.value.appIcon)
    }

    private fun openPush(intent: Intent?) {
        if (intent == null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        PushIntents.data(intent)?.let(appViewModel::openPush)
        PushIntents.tag(intent)?.let(pushNotifier::refreshSummaries)
    }
}
