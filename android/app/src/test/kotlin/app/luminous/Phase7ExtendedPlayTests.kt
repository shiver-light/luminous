package app.luminous

import app.luminous.core.auth.CredentialStorage
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.StoredAuthSession
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.RawHttpResponse
import app.luminous.core.play.ExtendedPlayService
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

private class ExtendedPlayCredStore : CredentialStorage {
    private val map = mutableMapOf<String, String>()
    override fun putString(key: String, value: String) {
        map[key] = value
    }

    override fun getString(key: String): String? = map[key]
    override fun remove(key: String) {
        map.remove(key)
    }
}

class Phase7ExtendedPlayTests {
    @Test
    fun `extended play flows work end to end`() = runBlocking {
        val identity = DeviceIdentityStore(ExtendedPlayCredStore())
        identity.saveSession(
            StoredAuthSession(
                userId = "u1",
                deviceId = "d1",
                accessToken = "tok-play",
                refreshToken = "ref-play",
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
                    url.endsWith("/api/v1/play/film-exchanges") ->
                        """{"code":0,"data":{"exchangeId":"ex1","pairingId":"p1","initiatorUserId":"u1","recipientUserId":"u2","initiatorPhotoId":"ph1","recipientPhotoId":null,"filmStockId":"polaroid_600","status":"pending","expiresAt":"2026-12-17T16:00:00Z"},"requestId":"r1"}"""
                    url.endsWith("/api/v1/play/film-exchanges/ex1/accept") ->
                        """{"code":0,"data":{"exchangeId":"ex1","pairingId":"p1","initiatorUserId":"u1","recipientUserId":"u2","initiatorPhotoId":"ph1","recipientPhotoId":"ph2","filmStockId":"polaroid_600","status":"accepted","expiresAt":"2026-12-17T16:00:00Z"},"requestId":"r2"}"""
                    url.endsWith("/api/v1/play/same-moments") ->
                        """{"code":0,"data":{"momentId":"m1","pairingId":"p1","promptTitle":"此刻的窗外","status":"open","expiresAt":"2026-12-16T16:15:00Z"},"requestId":"r3"}"""
                    url.endsWith("/api/v1/play/same-moments/m1/respond") ->
                        """{"code":0,"data":{"momentId":"m1","pairingId":"p1","promptTitle":"此刻的窗外","status":"matched","expiresAt":"2026-12-16T16:15:00Z"},"requestId":"r4"}"""
                    url.endsWith("/api/v1/play/paper-boxes") ->
                        """{"code":0,"data":{"boxId":"b1","pairingId":"p1","paperId":"polaroid_sx70","totalCount":8,"remainingCount":8},"requestId":"r5"}"""
                    url.endsWith("/api/v1/play/paper-boxes/b1/draw") ->
                        """{"code":0,"data":{"boxId":"b1","pairingId":"p1","paperId":"polaroid_sx70","totalCount":8,"remainingCount":7},"requestId":"r6"}"""
                    url.endsWith("/api/v1/play/delayed-letters") ->
                        if (method == "POST") {
                            """{"code":0,"data":{"letterId":"dl1","senderUserId":"u1","recipientUserId":"u2","status":"sealed","body":"明年此时再看。","photoId":"ph1","deliverAt":"2026-12-23T16:00:00Z"},"requestId":"r7"}"""
                        } else {
                            """{"code":0,"data":[{"letterId":"dl1","senderUserId":"u1","recipientUserId":"u2","status":"sealed","body":null,"photoId":"ph1","deliverAt":"2026-12-23T16:00:00Z"}],"requestId":"r8"}"""
                        }
                    else -> "{}"
                }
                return RawHttpResponse(statusCode = 200, headers = emptyMap(), body = body)
            }
        }

        val client = ApiClient(ApiConfiguration(ApiEnvironment.STAGING), transport)
        val service = ExtendedPlayService(client, identity)

        val ex = service.createFilmExchange("polaroid_600", "ph1")
        assertEquals("pending", ex.status)
        val accepted = service.acceptFilmExchange(ex.exchangeId, "ph2")
        assertEquals("accepted", accepted.status)
        assertEquals("ph2", accepted.recipientPhotoId)

        val moment = service.createSameMoment("此刻的窗外", 900)
        assertEquals("open", moment.status)
        val matched = service.respondSameMoment(moment.momentId)
        assertEquals("matched", matched.status)

        val box = service.createPaperBox("polaroid_sx70", 8)
        assertEquals(8, box.remainingCount)
        val drawn = service.drawPaperBox(box.boxId)
        assertEquals(7, drawn.remainingCount)

        val sent = service.sendDelayedLetter("明年此时再看。", "ph1", "2026-12-23T16:00:00Z")
        assertEquals("sealed", sent.status)
        val listed = service.listDelayedLetters()
        assertEquals(1, listed.size)
        assertNull(listed[0].body)
    }
}
