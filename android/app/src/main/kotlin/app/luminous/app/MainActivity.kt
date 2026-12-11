package app.luminous.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import app.luminous.core.storage.SharedAssetLoader
import app.luminous.designsystem.LuminousTheme
import app.luminous.navigation.LuminousNavHost

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val catalogSnapshot = runCatching {
            SharedAssetLoader(applicationContext).loadSnapshot()
        }.getOrNull()

        setContent {
            LuminousTheme {
                LuminousNavHost(catalogSnapshot = catalogSnapshot)
            }
        }
    }
}
