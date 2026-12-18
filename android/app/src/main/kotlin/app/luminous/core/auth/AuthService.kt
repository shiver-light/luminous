package app.luminous.core.auth

import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpMethod
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

@Serializable
data class AuthSessionPayload(
    val userId: String,
    val deviceId: String,
    val accessToken: String,
    val refreshToken: String,
    val expiresAt: String,
)

@Serializable
data class AuthChallengePayload(
    val challengeId: String,
    val nonce: String,
    val expiresAt: String,
)

@Serializable
data class LogoutPayload(
    val revoked: Boolean,
)

@Serializable
private data class RegisterBody(
    val platform: String,
    val deviceName: String,
    val devicePublicKey: String,
)

@Serializable
private data class ChallengeBody(val deviceId: String)

@Serializable
private data class VerifyBody(
    val deviceId: String,
    val challengeId: String,
    val nonce: String,
    val signature: String,
)

@Serializable
private data class RefreshBody(val refreshToken: String)

class AuthService(
    private val client: ApiClient,
    private val identity: DeviceIdentityStore,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    suspend fun registerAnonymous(deviceName: String = "Android"): StoredAuthSession {
        val body = json.encodeToString(
            RegisterBody(
                platform = "android",
                deviceName = deviceName,
                devicePublicKey = identity.publicKeySpkiBase64(),
            ),
        )
        val res = client.send<ApiEnvelope<AuthSessionPayload>>(
            ApiEndpoint(path = "/api/v1/auth/register", method = HttpMethod.POST, bodyJson = body),
        )
        return res.value.data.toStoredSession().also { identity.saveSession(it) }
    }

    suspend fun authenticateExistingDevice(): StoredAuthSession {
        val existing = identity.loadSession() ?: return registerAnonymous()
        val chRes = try {
            client.send<ApiEnvelope<AuthChallengePayload>>(
                ApiEndpoint(
                    path = "/api/v1/auth/challenge",
                    method = HttpMethod.POST,
                    bodyJson = json.encodeToString(ChallengeBody(existing.deviceId)),
                ),
            )
        } catch (ex: app.luminous.core.network.ApiException.HttpStatus) {
            if (ex.statusCode == 404) {
                identity.clearSession()
                return registerAnonymous()
            }
            throw ex
        }
        val ch = chRes.value.data
        val sig = identity.signNonce(ch.nonce)
        val verRes = client.send<ApiEnvelope<AuthSessionPayload>>(
            ApiEndpoint(
                path = "/api/v1/auth/verify",
                method = HttpMethod.POST,
                bodyJson = json.encodeToString(
                    VerifyBody(
                        deviceId = existing.deviceId,
                        challengeId = ch.challengeId,
                        nonce = ch.nonce,
                        signature = sig,
                    ),
                ),
            ),
        )
        return verRes.value.data.toStoredSession().also { identity.saveSession(it) }
    }

    suspend fun refreshSession(): StoredAuthSession {
        val existing = identity.loadSession()
            ?: throw ApiException.HttpStatus(401, 10401, "missing_local_session", null)
        val res = client.send<ApiEnvelope<AuthSessionPayload>>(
            ApiEndpoint(
                path = "/api/v1/auth/refresh",
                method = HttpMethod.POST,
                bodyJson = json.encodeToString(RefreshBody(existing.refreshToken)),
            ),
        )
        return res.value.data.toStoredSession().also { identity.saveSession(it) }
    }

    suspend fun logout() {
        val token = identity.loadSession()?.accessToken
        if (!token.isNullOrBlank()) {
            runCatching {
                client.send<ApiEnvelope<LogoutPayload>>(
                    ApiEndpoint(path = "/api/v1/auth/logout", method = HttpMethod.POST, bearerToken = token),
                )
            }
        }
        identity.clearSession()
    }

    private fun AuthSessionPayload.toStoredSession(): StoredAuthSession =
        StoredAuthSession(
            userId = userId,
            deviceId = deviceId,
            accessToken = accessToken,
            refreshToken = refreshToken,
            expiresAt = expiresAt,
        )
}
