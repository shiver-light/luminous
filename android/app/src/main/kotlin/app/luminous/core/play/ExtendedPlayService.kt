package app.luminous.core.play

import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpMethod
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

@Serializable
data class FilmExchangePayload(
    val exchangeId: String,
    val pairingId: String,
    val initiatorUserId: String,
    val recipientUserId: String,
    val initiatorPhotoId: String? = null,
    val recipientPhotoId: String? = null,
    val filmStockId: String,
    val status: String,
    val expiresAt: String,
)

@Serializable
data class SameMomentPayload(
    val momentId: String,
    val pairingId: String,
    val promptTitle: String,
    val status: String,
    val expiresAt: String,
)

@Serializable
data class SharedPaperBoxPayload(
    val boxId: String,
    val pairingId: String,
    val paperId: String,
    val totalCount: Int,
    val remainingCount: Int,
)

@Serializable
data class DelayedLetterPayload(
    val letterId: String,
    val senderUserId: String,
    val recipientUserId: String,
    val status: String,
    val body: String? = null,
    val photoId: String? = null,
    val deliverAt: String,
)

@Serializable
private data class CreateFilmExchangeBody(
    val filmStockId: String,
    val photoId: String? = null,
)

@Serializable
private data class AcceptFilmExchangeBody(
    val photoId: String? = null,
)

@Serializable
private data class CreateSameMomentBody(
    val promptTitle: String,
    val windowSeconds: Long,
)

@Serializable
private data class CreatePaperBoxBody(
    val paperId: String,
    val totalCount: Int,
)

@Serializable
private data class SendDelayedLetterBody(
    val body: String,
    val photoId: String? = null,
    val deliverAt: String,
)

class ExtendedPlayService(
    private val client: ApiClient,
    private val identity: DeviceIdentityStore,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    suspend fun createFilmExchange(filmStockId: String, photoId: String? = null): FilmExchangePayload {
        val token = requireAccessToken()
        val body = json.encodeToString(CreateFilmExchangeBody(filmStockId = filmStockId, photoId = photoId))
        return client.send<ApiEnvelope<FilmExchangePayload>>(
            ApiEndpoint(path = "/api/v1/play/film-exchanges", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun acceptFilmExchange(exchangeId: String, photoId: String? = null): FilmExchangePayload {
        val token = requireAccessToken()
        val body = json.encodeToString(AcceptFilmExchangeBody(photoId = photoId))
        return client.send<ApiEnvelope<FilmExchangePayload>>(
            ApiEndpoint(path = "/api/v1/play/film-exchanges/$exchangeId/accept", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun createSameMoment(promptTitle: String, windowSeconds: Long): SameMomentPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(CreateSameMomentBody(promptTitle = promptTitle, windowSeconds = windowSeconds))
        return client.send<ApiEnvelope<SameMomentPayload>>(
            ApiEndpoint(path = "/api/v1/play/same-moments", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun respondSameMoment(momentId: String): SameMomentPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<SameMomentPayload>>(
            ApiEndpoint(path = "/api/v1/play/same-moments/$momentId/respond", method = HttpMethod.POST, bearerToken = token),
        ).value.data
    }

    suspend fun createPaperBox(paperId: String, totalCount: Int): SharedPaperBoxPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(CreatePaperBoxBody(paperId = paperId, totalCount = totalCount))
        return client.send<ApiEnvelope<SharedPaperBoxPayload>>(
            ApiEndpoint(path = "/api/v1/play/paper-boxes", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun drawPaperBox(boxId: String): SharedPaperBoxPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<SharedPaperBoxPayload>>(
            ApiEndpoint(path = "/api/v1/play/paper-boxes/$boxId/draw", method = HttpMethod.POST, bearerToken = token),
        ).value.data
    }

    suspend fun sendDelayedLetter(body: String, photoId: String? = null, deliverAt: String): DelayedLetterPayload {
        val token = requireAccessToken()
        val payload = json.encodeToString(SendDelayedLetterBody(body = body, photoId = photoId, deliverAt = deliverAt))
        return client.send<ApiEnvelope<DelayedLetterPayload>>(
            ApiEndpoint(path = "/api/v1/play/delayed-letters", method = HttpMethod.POST, bodyJson = payload, bearerToken = token),
        ).value.data
    }

    suspend fun listDelayedLetters(): List<DelayedLetterPayload> {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<List<DelayedLetterPayload>>>(
            ApiEndpoint(path = "/api/v1/play/delayed-letters", method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    private fun requireAccessToken(): String =
        identity.loadSession()?.accessToken?.takeIf { it.isNotBlank() }
            ?: throw ApiException.HttpStatus(401, 10401, "not_authenticated", null)
}
