package app.luminous.app

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.zIndex
import androidx.core.view.WindowCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.launch
import app.luminous.core.storage.UserSettings
import app.luminous.core.together.PushNotificationManager
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousTheme
import app.luminous.features.prologue.PrologueDisplayState
import app.luminous.features.prologue.PrologueScreen
import app.luminous.features.together.GlobalPartnerBannerOverlay
import app.luminous.navigation.LuminousNavHost

class MainActivity : ComponentActivity() {
    private val container by lazy { LuminousAppContainer(applicationContext) }
    private var isCameraRoute by mutableStateOf(false)

    override fun onStart() {
        super.onStart()
        PushNotificationManager.setAppForeground(true)
        container.togetherCoordinator.setAppForeground(true)
    }

    override fun onStop() {
        super.onStop()
        PushNotificationManager.setAppForeground(false)
        container.togetherCoordinator.setAppForeground(false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra(PushNotificationManager.EXTRA_PUSH_EXTRAS)?.let { extras ->
            PushNotificationManager.handleNotificationOpened(applicationContext, extras)
        }
    }

    override fun onResume() {
        super.onResume()
        lifecycleScope.launch {
            container.togetherCoordinator.refreshOnForeground()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        intent?.getStringExtra(PushNotificationManager.EXTRA_PUSH_EXTRAS)?.let { extras ->
            PushNotificationManager.handleNotificationOpened(applicationContext, extras)
        }
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.auto(
                android.graphics.Color.TRANSPARENT,
                android.graphics.Color.TRANSPARENT,
            ),
            navigationBarStyle = SystemBarStyle.auto(
                android.graphics.Color.TRANSPARENT,
                android.graphics.Color.TRANSPARENT,
            ),
        )

        setContent {
            val settings by container.preferences.settingsFlow.collectAsStateWithLifecycle(
                initialValue = UserSettings(),
            )
            val systemDark = isSystemInDarkTheme()
            val isDarkContent = settings.appearance.isDark ||
                (settings.appearance == LuminousAppearance.EDITORIAL && systemDark)

            val view = LocalView.current
            if (!view.isInEditMode) {
                SideEffect {
                    val controller = WindowCompat.getInsetsController(window, view)
                    val lightBars = !isCameraRoute && !isDarkContent
                    controller.isAppearanceLightStatusBars = lightBars
                    controller.isAppearanceLightNavigationBars = lightBars
                }
            }

            val prologueState by container.prologueCoordinator.displayState.collectAsStateWithLifecycle()
            val togetherState by container.togetherCoordinator.uiState.collectAsStateWithLifecycle()
            LaunchedEffect(Unit) {
                val isSpecialIntent = intent?.data != null ||
                    intent?.action == "app.luminous.ACTION_CAMERA"
                container.prologueCoordinator.evaluateOnLaunch(
                    todayKey = container.dayKeys.key(container.clock.now()),
                    isBlockedBySpecialFlow = isSpecialIntent,
                )
            }

            LuminousTheme(
                appearance = settings.appearance,
                darkTheme = systemDark,
            ) {
                Box(modifier = Modifier.fillMaxSize()) {
                    LuminousNavHost(
                        container = container,
                        onCameraRouteChanged = { isCamera -> isCameraRoute = isCamera },
                    )
                    GlobalPartnerBannerOverlay(
                        event = togetherState.activePartnerBanner,
                        onDismiss = { container.togetherCoordinator.dismissActivePartnerBanner() },
                        modifier = Modifier.zIndex(900f),
                    )
                    if (prologueState != PrologueDisplayState.HIDDEN) {
                        PrologueScreen(
                            onDismissFinished = {
                                container.prologueCoordinator.markDismissed()
                            },
                        )
                    }
                }
            }
        }
    }
}
