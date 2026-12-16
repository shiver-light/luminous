package app.luminous

import app.luminous.core.auth.CredentialStorage
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.StoredAuthSession
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.RawHttpResponse
import app.luminous.core.session.SharedSessionService
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test

private class SessionCredStore : CredentialStorage {
    private val map = mutableMapOf<String, String>()
    override fun putString(key: String, value: String) {
        map[key] = value
    }

    override fun getString(key: String): String? = map[key]
    override fun remove(key: String) {
        map.remove(key)
    }
}

class Phase4SharedSessionTests {
    @Test
    fun `shared session create join shoot lifecycle works end to end`() = runBlocking {
        val identity = DeviceIdentityStore(SessionCredStore())
        identity.saveSession(
            StoredAuthSession(
                userId = "u1",
                deviceId = "d1",
                accessToken = "tok-session",
                refreshToken = "ref-session",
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
                assertEquals("Bearer tok-session", headers["Authorization"])
                val body = when {
                    url.endsWith("/api/v1/sessions") ->
                        """{"code":0,"data":{"sessionId":"s1","pairingId":"p1","sessionDate":"2026-12-16","initiatorUserId":"u1","initiatorTimezone":"Asia/Shanghai","partnerTimezone":null,"sharedSeed":987654321,"promptId":"poetry_001","promptTitle":"风的形状","promptType":"poetry","captureFormat":"halfFrame","status":"waiting_partner","userAShotAt":null,"userBShotAt":null,"expiresAt":"2026-12-18T12:00:00Z","completedAt":null},"requestId":"r1"}"""
                    url.endsWith("/api/v1/sessions/s1/join") ->
                        """{"code":0,"data":{"sessionId":"s1","pairingId":"p1","sessionDate":"2026-12-16","initiatorUserId":"u1","initiatorTimezone":"Asia/Shanghai","partnerTimezone":"America/New_York","sharedSeed":987654321,"promptId":"poetry_001","promptTitle":"风的形状","promptType":"poetry","captureFormat":"halfFrame","status":"ready","userAShotAt":null,"userBShotAt":null,"expiresAt":"2026-12-18T12:00:00Z","completedAt":null},"requestId":"r2"}"""
                    url.endsWith("/api/v1/sessions/s1/shoot") ->
                        """{"code":0,"data":{"sessionId":"s1","pairingId":"p1","sessionDate":"2026-12-16","initiatorUserId":"u1","initiatorTimezone":"Asia/Shanghai","partnerTimezone":"America/New_York","sharedSeed":987654321,"promptId":"poetry_001","promptTitle":"风的形状","promptType":"poetry","captureFormat":"halfFrame","status":"completed","userAShotAt":"2026-12-16T12:01:00Z","userBShotAt":"2026-12-16T12:02:00Z","expiresAt":"2026-12-18T12:00:00Z","completedAt":"2026-12-16T12:02:00Z"},"requestId":"r3"}"""
                    else -> """{"code":0,"data":null,"requestId":"r0"}"""
                }
                return RawHttpResponse(200, body, mapOf("x-request-id" to "r1"))
            }
        }

        val service = SharedSessionService(
            client = ApiClient(ApiConfiguration(environment = ApiEnvironment.STAGING), transport = transport),
            identity = identity,
        )

        val created = service.createSession(
            sessionDate = "2026-12-16",
            timezone = "Asia/Shanghai",
            promptId = "poetry_001",
            promptTitle = "风的形状",
            promptType = "poetry",
            captureFormat = "halfFrame",
        )
        assertEquals("waiting_partner", created.status)
        assertEquals(987654321L, created.sharedSeed)

        val joined = service.joinSession("s1", "America/New_York")
        assertEquals("ready", joined.status)
        assertEquals("America/New_York", joined.partnerTimezone)

        val completed = service.recordShot("s1", "2026-12-16")
        assertEquals("completed", completed.status)
    }
}
