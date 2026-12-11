package app.luminous.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import app.luminous.designsystem.LuminousTheme
import app.luminous.navigation.LuminousNavHost

class MainActivity : ComponentActivity() {
    private val container by lazy { LuminousAppContainer(applicationContext) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        setContent {
            LuminousTheme {
                LuminousNavHost(container = container)
            }
        }
    }
}
