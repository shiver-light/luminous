package app.luminous.core.photosync

import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpMethod
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

@Serializable
data class UploadTicketPayload(
    val ticketId: String,
    val sessionId: String,
    val storageKey: String,
    val maxBytes: Long,
    val uploadPath: String,
    val expiresAt: String,
)

@Serializable
data class SharedPhotoPayload(
    val photoId: String,
    val sessionId: String,
    val pairingId: String,
    val uploaderUserId: String,
    val sizeBytes: Long,
    val contentSha256: String,
    val encryptionAlg: String,
    val encryptionNonce: String,
    val halfFrameSlot: String? = null,
    val renderMeta: String? = null,
    val status: String,
    val downloadAllowed: Boolean,
    val revealAt: String,
    val expiresAt: String,
    val createdAt: String,
)

data class EncryptedPhotoEnvelope(
    val ciphertext: ByteArray,
    val nonceBase64: String,
    val sha256Hex: String,
)

@Serializable
private data class IssueTicketBody(val sessionId: String)

class PhotoSyncService(
    private val client: ApiClient,
    private val identity: DeviceIdentityStore,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    suspend fun issueUploadTicket(sessionId: String): UploadTicketPayload {
        val token = requireAccessToken()
        val body = json.encodeToString(IssueTicketBody(sessionId))
        return client.send<ApiEnvelope<UploadTicketPayload>>(
            ApiEndpoint(path = "/api/v1/photos/upload-ticket", method = HttpMethod.POST, bodyJson = body, bearerToken = token),
        ).value.data
    }

    suspend fun uploadEncryptedPhoto(
        sessionId: String,
        plaintext: ByteArray,
        encryptionKey: SecretKey,
        idempotencyKey: String = UUID.randomUUID().toString().lowercase(),
        halfFrameSlot: String? = null,
        revealDelaySeconds: Int? = null,
        renderMeta: String? = null,
    ): SharedPhotoPayload {
        val token = requireAccessToken()
        val ticket = issueUploadTicket(sessionId)
        val encrypted = encryptAesGcm(plaintext, encryptionKey)

        val headers = buildMap {
            put("Content-Type", "application/octet-stream")
            put("X-Idempotency-Key", idempotencyKey)
            put("X-Content-SHA256", encrypted.sha256Hex)
            put("X-Encryption-Alg", "AES-256-GCM")
            put("X-Encryption-Nonce", encrypted.nonceBase64)
            if (halfFrameSlot != null) {
                put("X-Half-Frame-Slot", halfFrameSlot)
            }
            if (revealDelaySeconds != null && revealDelaySeconds > 0) {
                put("X-Reveal-Delay-Seconds", revealDelaySeconds.toString())
            }
            if (!renderMeta.isNullOrBlank()) {
                put("X-Render-Meta", app.luminous.core.together.TogetherPhotoRenderMeta.encodeAsciiSafe(renderMeta))
            }
        }
        return client.send<ApiEnvelope<SharedPhotoPayload>>(
            ApiEndpoint(
                path = ticket.uploadPath,
                method = HttpMethod.PUT,
                rawBody = encrypted.ciphertext,
                bearerToken = token,
                extraHeaders = headers,
            ),
        ).value.data
    }

    suspend fun listSessionPhotos(sessionId: String): List<SharedPhotoPayload> {
        val token = requireAccessToken()
        return client.send<ApiEnvelope<List<SharedPhotoPayload>>>(
            ApiEndpoint(path = "/api/v1/sessions/$sessionId/photos", method = HttpMethod.GET, bearerToken = token),
        ).value.data
    }

    suspend fun downloadAndDecryptPhoto(photo: SharedPhotoPayload, encryptionKey: SecretKey): ByteArray {
        val token = requireAccessToken()
        val raw = client.sendRaw(
            ApiEndpoint(path = "/api/v1/photos/${photo.photoId}/download", method = HttpMethod.GET, bearerToken = token),
        )
        return decryptAesGcm(raw.value, photo.encryptionNonce, encryptionKey)
    }

    private fun requireAccessToken(): String =
        identity.loadSession()?.accessToken?.takeIf { it.isNotBlank() }
            ?: throw ApiException.HttpStatus(401, 10401, "not_authenticated", null)

    companion object {
        fun generateAes256Key(): SecretKey {
            val gen = KeyGenerator.getInstance("AES")
            gen.init(256)
            return gen.generateKey()
        }

        fun encryptAesGcm(plaintext: ByteArray, key: SecretKey): EncryptedPhotoEnvelope {
            val nonce = ByteArray(12).also { SecureRandom().nextBytes(it) }
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(128, nonce))
            val ciphertext = cipher.doFinal(plaintext)
            val digest = MessageDigest.getInstance("SHA-256").digest(ciphertext)
            val hex = digest.joinToString("") { "%02x".format(it) }
            return EncryptedPhotoEnvelope(
                ciphertext = ciphertext,
                nonceBase64 = Base64.getEncoder().encodeToString(nonce),
                sha256Hex = hex,
            )
        }

        fun decryptAesGcm(ciphertext: ByteArray, nonceBase64: String, key: SecretKey): ByteArray {
            val nonce = Base64.getDecoder().decode(nonceBase64)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, nonce))
            return cipher.doFinal(ciphertext)
        }
    }
}
