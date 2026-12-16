package app.luminous.features.settings

import android.app.Application
import android.content.Context
import android.os.Build
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import app.luminous.BuildConfig
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.ServerConnectionReport
import app.luminous.core.network.ServerHealthService
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class ServerConnectionUiState(
    val selectedEnvironment: ApiEnvironment = ApiEnvironment.STAGING,
    val customLocalUrl: String = defaultLocalUrl(),
    val isTesting: Boolean = false,
    val report: ServerConnectionReport? = null,
) {
    val effectiveBaseUrl: String
        get() = ApiConfiguration(environment = selectedEnvironment, customBaseUrl = customLocalUrl).baseUrl
}

fun defaultLocalUrl(): String {
    val isEmulator = Build.FINGERPRINT.contains("generic", ignoreCase = true) ||
        Build.MODEL.contains("Emulator", ignoreCase = true) ||
        Build.MODEL.contains("Android SDK built for", ignoreCase = true)
    return if (isEmulator) "http://10.0.2.2:8080" else "http://192.168.55.177:8080"
}

class ServerConnectionViewModel(application: Application) : AndroidViewModel(application) {
    private val prefs = application.getSharedPreferences("luminous_debug_network", Context.MODE_PRIVATE)
    private val _uiState = MutableStateFlow(
        ServerConnectionUiState(
            selectedEnvironment = ApiEnvironment.fromId(prefs.getString("environment", ApiEnvironment.STAGING.id)),
            customLocalUrl = prefs.getString("local_custom_url", defaultLocalUrl()) ?: defaultLocalUrl(),
        ),
    )
    val uiState: StateFlow<ServerConnectionUiState> = _uiState.asStateFlow()

    fun selectEnvironment(environment: ApiEnvironment) {
        prefs.edit().putString("environment", environment.id).apply()
        _uiState.update { it.copy(selectedEnvironment = environment, report = null) }
    }

    fun updateCustomLocalUrl(url: String) {
        prefs.edit().putString("local_custom_url", url).apply()
        _uiState.update { it.copy(customLocalUrl = url, report = null) }
    }

    fun testConnection() {
        if (_uiState.value.isTesting) return
        val current = _uiState.value
        _uiState.update { it.copy(isTesting = true) }
        viewModelScope.launch {
            val service = ServerHealthService(
                configuration = ApiConfiguration(
                    environment = current.selectedEnvironment,
                    customBaseUrl = current.customLocalUrl,
                    requestTimeoutMillis = 10_000,
                    appVersion = BuildConfig.VERSION_NAME,
                ),
            )
            val result = service.testConnection()
            _uiState.update { it.copy(isTesting = false, report = result) }
        }
    }
}
