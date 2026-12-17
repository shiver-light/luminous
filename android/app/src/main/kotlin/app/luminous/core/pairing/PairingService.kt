package app.luminous.core.pairing

import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.PartnerProfile
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpMethod
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.net.URI

@Serializable
data class PairingStatusPayload(
    val pairingId: String? = null,
    val status: String,
    val inviteCode: String? = null,
    val qrPayload: String? = null,
    val partnerUserId: String? = null,
    val expiresAt: String? = null,
    val pairedAt: String? = null,
    val partnerProfile: PartnerProfile? = null,
)

@Serializable
private data class JoinBody(val inviteCode: String)

class PairingService(
    private val client: ApiClient,
    private val identity: DeviceIdentityStore,
    private val json: Json = Json { ignoreUnknownKeys = true },
) {
    suspend fun fetchStatus(): PairingStatusPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<PairingStatusPayload>>(
            ApiEndpoint(path = "/api/v1/pairing/status", method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun createInvite(): PairingStatusPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<PairingStatusPayload>>(
            ApiEndpoint(path = "/api/v1/pairing/invite", method = HttpMethod.POST, bearerToken = token),
        ).value.data
    }

    suspend fun join(inviteCodeOrQr: String): PairingStatusPayload {
        val token = requireAccessToken()
        val code = parseInviteCode(inviteCodeOrQr)
            ?: throw ApiException.InvalidUrl("inviteCode is empty")
        return client.send<ApiEnvelope<PairingStatusPayload>>(
            ApiEndpoint(
                path = "/api/v1/pairing/join",
                method = HttpMethod.POST,
                bodyJson = json.encodeToString(JoinBody(code)),
                bearerToken = token,
            ),
        ).value.data
    }

    suspend fun dissolve(): PairingStatusPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<PairingStatusPayload>>(
            ApiEndpoint(path = "/api/v1/pairing/dissolve", method = HttpMethod.POST, bearerToken = token),
        ).value.data
    }

    private fun requireAccessToken(): String =
        identity.loadSession()?.accessToken?.takeIf { it.isNotBlank() }
            ?: throw ApiException.HttpStatus(401, 10401, "not_authenticated", null)

    companion object {
        fun parseInviteCode(raw: String): String? {
            val trimmed = raw.trim()
            if (trimmed.isEmpty()) return null
            if (trimmed.lowercase().startsWith("luminous://")) {
                val query = runCatching { URI(trimmed).rawQuery }.getOrNull().orEmpty()
                val codeParam = query.split("&")
                    .mapNotNull { part ->
                        val kv = part.split("=", limit = 2)
                        if (kv.size == 2 && kv[0] == "code") kv[1] else null
                    }
                    .firstOrNull()
                if (!codeParam.isNullOrBlank()) {
                    return codeParam.uppercase()
                }
            }
            return trimmed.replace("-", "").uppercase()
        }
    }
}
