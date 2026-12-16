package app.luminous

import app.luminous.core.auth.CredentialStorage
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.StoredAuthSession
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.RawBytesResponse
import app.luminous.core.network.RawHttpResponse
import app.luminous.core.photosync.PhotoSyncService
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

private class PhotoSyncCredStore : CredentialStorage {
    private val map = mutableMapOf<String, String>()
    override fun putString(key: String, value: String) {
        map[key] = value
    }

    override fun getString(key: String): String? = map[key]
    override fun remove(key: String) {
        map.remove(key)
    }
}

class Phase5PhotoSyncTests {
    @Test
    fun `encrypted upload and download round trip succeeds`() = runBlocking {
        val identity = DeviceIdentityStore(PhotoSyncCredStore())
        identity.saveSession(
            StoredAuthSession(
                userId = "u1",
                deviceId = "d1",
                accessToken = "tok-photo",
                refreshToken = "ref-photo",
                expiresAt = "2026-12-16T18:00:00Z",
            ),
        )

        var storedCipher = ByteArray(0)
        val transport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                throw UnsupportedOperationException("executeRaw should be called")
            }

            override suspend fun executeRaw(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyBytes: ByteArray?,
                timeoutMillis: Int,
            ): RawBytesResponse {
                return when {
                    url.endsWith("/api/v1/photos/upload-ticket") -> {
                        val body = """{"code":0,"data":{"ticketId":"t1","sessionId":"s1","storageKey":"sessions/s1/p1.enc","maxBytes":26214400,"uploadPath":"/api/v1/photos/upload/t1","expiresAt":"2026-12-16T18:00:00Z"},"requestId":"r1"}"""
                        RawBytesResponse(201, body.toByteArray(), emptyMap())
                    }
                    url.endsWith("/api/v1/photos/upload/t1") -> {
                        storedCipher = bodyBytes ?: ByteArray(0)
                        val sha = headers["X-Content-SHA256"].orEmpty()
                        val nonce = headers["X-Encryption-Nonce"].orEmpty()
                        val body = """{"code":0,"data":{"photoId":"p1","sessionId":"s1","pairingId":"pair1","uploaderUserId":"u1","sizeBytes":${storedCipher.size},"contentSha256":"$sha","encryptionAlg":"AES-256-GCM","encryptionNonce":"$nonce","halfFrameSlot":"left","status":"revealed","downloadAllowed":true,"revealAt":"2026-12-16T16:00:00Z","expiresAt":"2027-01-15T16:00:00Z","createdAt":"2026-12-16T16:00:00Z"},"requestId":"r2"}"""
                        RawBytesResponse(201, body.toByteArray(), emptyMap())
                    }
                    url.endsWith("/api/v1/photos/p1/download") -> {
                        RawBytesResponse(200, storedCipher, emptyMap())
                    }
                    else -> RawBytesResponse(404, ByteArray(0), emptyMap())
                }
            }
        }

        val service = PhotoSyncService(
            client = ApiClient(ApiConfiguration(environment = ApiEnvironment.STAGING), transport = transport),
            identity = identity,
        )
        val key = PhotoSyncService.generateAes256Key()
        val original = "polaroid-encrypted-bytes-12345".toByteArray(Charsets.UTF_8)

        val uploaded = service.uploadEncryptedPhoto(
            sessionId = "s1",
            plaintext = original,
            encryptionKey = key,
            idempotencyKey = "idem-1",
            halfFrameSlot = "left",
        )
        assertEquals("p1", uploaded.photoId)
        assertEquals("left", uploaded.halfFrameSlot)
        assertFalse(storedCipher.contentEquals(original))

        val decrypted = service.downloadAndDecryptPhoto(uploaded, key)
        assertArrayEquals(original, decrypted)
    }
}
