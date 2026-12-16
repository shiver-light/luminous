package app.luminous

import app.luminous.core.album.SharedAlbumService
import app.luminous.core.auth.CredentialStorage
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.StoredAuthSession
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.RawHttpResponse
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

private class AlbumCredStore : CredentialStorage {
    private val map = mutableMapOf<String, String>()
    override fun putString(key: String, value: String) {
        map[key] = value
    }

    override fun getString(key: String): String? = map[key]
    override fun remove(key: String) {
        map.remove(key)
    }
}

class Phase6SharedAlbumTests {
    @Test
    fun `shared album sync letters and push token lifecycle work end to end`() = runBlocking {
        val identity = DeviceIdentityStore(AlbumCredStore())
        identity.saveSession(
            StoredAuthSession(
                userId = "u1",
                deviceId = "d1",
                accessToken = "tok-album",
                refreshToken = "ref-album",
                expiresAt = "2026-12-16T18:00:00Z",
            ),
        )

        val transport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                val body = when {
                    url.endsWith("/api/v1/push/register-token") ->
                        """{"code":0,"data":{"deviceId":"d1","platform":"android","provider":"fcm","environment":"production","enabled":true},"requestId":"r1"}"""
                    url.endsWith("/api/v1/album/artworks") ->
                        """{"code":0,"data":{"artworkId":"a1","pairingId":"p1","sessionId":"s1","title":"距离","captureFormat":"halfFrame","filmStockId":"polaroid_600","chromaHex":"#344B41","leftPhotoId":"ph1","rightPhotoId":"ph2","artworkDate":"2026-12-16","createdAt":"2026-12-16T16:00:00Z","updatedAt":"2026-12-16T16:00:00Z"},"requestId":"r2"}"""
                    url.contains("/api/v1/album/sync") ->
                        """{"code":0,"data":{"items":[{"artworkId":"a1","pairingId":"p1","sessionId":"s1","title":"距离","captureFormat":"halfFrame","filmStockId":"polaroid_600","chromaHex":"#344B41","leftPhotoId":"ph1","rightPhotoId":"ph2","artworkDate":"2026-12-16","createdAt":"2026-12-16T16:00:00Z","updatedAt":"2026-12-16T16:00:00Z"}],"hasMore":false,"nextCursor":"2026-12-16T16:00:00Z"},"requestId":"r3"}"""
                    url.endsWith("/api/v1/album/artworks/a1/letters") ->
                        if (method == "POST") {
                            """{"code":0,"data":{"letterId":"l1","artworkId":"a1","senderUserId":"u1","body":"这一天的风很轻。","replyPhotoId":null,"createdAt":"2026-12-16T16:05:00Z"},"requestId":"r4"}"""
                        } else {
                            """{"code":0,"data":[{"letterId":"l1","artworkId":"a1","senderUserId":"u1","body":"这一天的风很轻。","replyPhotoId":null,"createdAt":"2026-12-16T16:05:00Z"}],"requestId":"r5"}"""
                        }
                    url.endsWith("/api/v1/push/token") ->
                        """{"code":0,"data":{"enabled":false},"requestId":"r6"}"""
                    else -> "{}"
                }
                return RawHttpResponse(200, body, emptyMap())
            }
        }

        val service = SharedAlbumService(
            client = ApiClient(ApiConfiguration(environment = ApiEnvironment.STAGING), transport = transport),
            identity = identity,
        )

        val pushReg = service.registerFcmToken("fcm-token-xyz")
        assertTrue(pushReg.enabled)

        val art = service.upsertArtwork(
            sessionId = "s1",
            title = "距离",
            captureFormat = "halfFrame",
            filmStockId = "polaroid_600",
            chromaHex = "#344B41",
            artworkDate = "2026-12-16",
        )
        assertEquals("a1", art.artworkId)

        val page = service.syncArtworks()
        assertEquals(1, page.items.size)
        assertEquals("2026-12-16T16:00:00Z", page.nextCursor)

        val letter = service.sendPhotoLetter("a1", "这一天的风很轻。")
        assertEquals("l1", letter.letterId)

        val letters = service.listPhotoLetters("a1")
        assertEquals(1, letters.size)

        val disabled = service.disablePushToken()
        assertFalse(disabled.enabled)
    }
}
