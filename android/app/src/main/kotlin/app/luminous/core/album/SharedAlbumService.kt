package app.luminous.core.album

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
data class SharedArtworkPayload(
    val artworkId: String,
    val pairingId: String,
    val sessionId: String,
    val title: String,
    val captureFormat: String,
    val filmStockId: String,
    val chromaHex: String,
    val leftPhotoId: String? = null,
    val rightPhotoId: String? = null,
    val artworkDate: String,
    val createdAt: String,
    val updatedAt: String,
)

@Serializable
data class AlbumSyncPagePayload(
    val items: List<SharedArtworkPayload>,
    val hasMore: Boolean,
    val nextCursor: String? = null,
)

@Serializable
data class PhotoLetterPayload(
    val letterId: String,
    val artworkId: String,
    val senderUserId: String,
    val body: String,
    val replyPhotoId: String? = null,
    val createdAt: String,
)

@Serializable
data class PushTokenStatusPayload(
    val deviceId: String? = null,
    val platform: String? = null,
    val provider: String? = null,
    val environment: String? = null,
    val enabled: Boolean,
)

@Serializable
private data class UpsertArtworkBody(
    val sessionId: String,
    val title: String,
    val captureFormat: String,
    val filmStockId: String,
    val chromaHex: String,
    val leftPhotoId: String? = null,
    val rightPhotoId: String? = null,
    val artworkDate: String,
)

@Serializable
private data class AddLetterBody(
    val body: String,
    val replyPhotoId: String? = null,
)

@Serializable
private data class RegisterPushTokenBody(
    val platform: String = "android",
    val provider: String = "fcm",
    val pushToken: String,
    val environment: String = "production",
)

class SharedAlbumService(
    private val client: ApiClient,
    private val identity: DeviceIdentityStore,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    suspend fun upsertArtwork(
        sessionId: String,
        title: String,
        captureFormat: String = "single",
        filmStockId: String = "",
        chromaHex: String = "",
        leftPhotoId: String? = null,
        rightPhotoId: String? = null,
        artworkDate: String,
    ): SharedArtworkPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(
            UpsertArtworkBody(
                sessionId = sessionId,
                title = title,
                captureFormat = captureFormat,
                filmStockId = filmStockId,
                chromaHex = chromaHex,
                leftPhotoId = leftPhotoId,
                rightPhotoId = rightPhotoId,
                artworkDate = artworkDate,
            ),
        )
        return client.send<ApiEnvelope<SharedArtworkPayload>>(
            ApiEndpoint(path = "/api/v1/album/artworks", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun syncArtworks(since: String? = null, limit: Int = 50): AlbumSyncPagePayload {
        val token = requireAccessToken()
        val path = if (since.isNullOrBlank()) {
            "/api/v1/album/sync?limit=$limit"
        } else {
            "/api/v1/album/sync?limit=$limit&since=$since"
        }
        return client.send<ApiEnvelope<AlbumSyncPagePayload>>(
            ApiEndpoint(path = path, method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun sendPhotoLetter(artworkId: String, body: String, replyPhotoId: String? = null): PhotoLetterPayload {
        val token = requireAccessToken()
        val jsonBody = json.encodeToString(AddLetterBody(body = body, replyPhotoId = replyPhotoId))
        return client.send<ApiEnvelope<PhotoLetterPayload>>(
            ApiEndpoint(
                path = "/api/v1/album/artworks/$artworkId/letters",
                method = HttpMethod.POST,
                bodyJson = jsonBody,
                bearerToken = token,
            ),
        ).value.data
    }

    suspend fun listPhotoLetters(artworkId: String): List<PhotoLetterPayload> {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<List<PhotoLetterPayload>>>(
            ApiEndpoint(path = "/api/v1/album/artworks/$artworkId/letters", method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun registerJPushToken(pushToken: String, environment: String = "production"): PushTokenStatusPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(
            RegisterPushTokenBody(
                platform = "android",
                provider = "jpush",
                pushToken = pushToken,
                environment = environment,
            ),
        )
        return client.send<ApiEnvelope<PushTokenStatusPayload>>(
            ApiEndpoint(path = "/api/v1/push/register-token", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun registerFcmToken(pushToken: String, environment: String = "production"): PushTokenStatusPayload =
        registerJPushToken(pushToken, environment)

    suspend fun disablePushToken(): PushTokenStatusPayload {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<PushTokenStatusPayload>>(
            ApiEndpoint(path = "/api/v1/push/token", method = HttpMethod.DELETE, bearerToken = token),
        ).value.data
    }

    private fun requireAccessToken(): String =
        identity.loadSession()?.accessToken?.takeIf { it.isNotBlank() }
            ?: throw ApiException.HttpStatus(401, 10401, "not_authenticated", null)
}
