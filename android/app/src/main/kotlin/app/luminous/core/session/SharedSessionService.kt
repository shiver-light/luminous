package app.luminous.core.session

import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpMethod
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.ZoneId

@Serializable
data class SharedSessionPayload(
    val sessionId: String,
    val pairingId: String,
    val sessionDate: String,
    val initiatorUserId: String,
    val initiatorTimezone: String,
    val partnerTimezone: String? = null,
    val sharedSeed: Long,
    val promptId: String,
    val promptTitle: String,
    val promptType: String,
    val captureFormat: String,
    val status: String,
    val userAShotAt: String? = null,
    val userBShotAt: String? = null,
    val expiresAt: String,
    val completedAt: String? = null,
)

@Serializable
private data class CreateSessionBody(
    val sessionDate: String,
    val timezone: String,
    val promptId: String,
    val promptTitle: String,
    val promptType: String,
    val captureFormat: String,
    val sharedSeed: Long? = null,
)

@Serializable
private data class JoinSessionBody(val timezone: String)

@Serializable
private data class ShootSessionBody(val localDate: String)

class SharedSessionService(
    private val client: ApiClient,
    private val identity: DeviceIdentityStore,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    suspend fun fetchCurrent(date: String? = null): SharedSessionPayload? {
        val token = requireAccessToken()
        val path = if (date.isNullOrBlank()) "/api/v1/sessions/current" else "/api/v1/sessions/current?date=$date"
        return client.send<ApiEnvelope<SharedSessionPayload?>>(
            ApiEndpoint(path = path, method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun createSession(
        sessionDate: String,
        timezone: String = ZoneId.systemDefault().id,
        promptId: String,
        promptTitle: String,
        promptType: String,
        captureFormat: String = "single",
        sharedSeed: Long? = null,
    ): SharedSessionPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(
            CreateSessionBody(
                sessionDate = sessionDate,
                timezone = timezone,
                promptId = promptId,
                promptTitle = promptTitle,
                promptType = promptType,
                captureFormat = captureFormat,
                sharedSeed = sharedSeed,
            ),
        )
        return client.send<ApiEnvelope<SharedSessionPayload>>(
            ApiEndpoint(path = "/api/v1/sessions", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun joinSession(
        sessionId: String,
        timezone: String = ZoneId.systemDefault().id,
    ): SharedSessionPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<SharedSessionPayload>>(
            ApiEndpoint(
                path = "/api/v1/sessions/$sessionId/join",
                method = HttpMethod.POST,
                bodyJson = json.encodeToString(JoinSessionBody(timezone)),
                bearerToken = token,
            ),
        ).value.data
    }

    suspend fun recordShot(sessionId: String, localDate: String): SharedSessionPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<SharedSessionPayload>>(
            ApiEndpoint(
                path = "/api/v1/sessions/$sessionId/shoot",
                method = HttpMethod.POST,
                bodyJson = json.encodeToString(ShootSessionBody(localDate)),
                bearerToken = token,
            ),
        ).value.data
    }

    private fun requireAccessToken(): String =
        identity.loadSession()?.accessToken?.takeIf { it.isNotBlank() }
            ?: throw ApiException.HttpStatus(401, 10401, "not_authenticated", null)
}
