package app.luminous.features.settings

import android.app.Application
import android.content.Context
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
    val isTesting: Boolean = false,
    val report: ServerConnectionReport? = null,
)

class ServerConnectionViewModel(application: Application) : AndroidViewModel(application) {
    private val prefs = application.getSharedPreferences("luminous_debug_network", Context.MODE_PRIVATE)
    private val _uiState = MutableStateFlow(
        ServerConnectionUiState(
            selectedEnvironment = ApiEnvironment.fromId(prefs.getString("environment", ApiEnvironment.STAGING.id)),
        ),
    )
    val uiState: StateFlow<ServerConnectionUiState> = _uiState.asStateFlow()

    fun selectEnvironment(environment: ApiEnvironment) {
        prefs.edit().putString("environment", environment.id).apply()
        _uiState.update { it.copy(selectedEnvironment = environment, report = null) }
    }

    fun testConnection() {
        if (_uiState.value.isTesting) return
        val env = _uiState.value.selectedEnvironment
        _uiState.update { it.copy(isTesting = true) }
        viewModelScope.launch {
            val service = ServerHealthService(
                configuration = ApiConfiguration(
                    environment = env,
                    requestTimeoutMillis = 10_000,
                    appVersion = BuildConfig.VERSION_NAME,
                ),
            )
            val result = service.testConnection()
            _uiState.update { it.copy(isTesting = false, report = result) }
        }
    }
}
