package app.luminous

import app.luminous.core.auth.CredentialStorage
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.IdentityManager
import app.luminous.core.auth.StoredAuthSession
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.RawHttpResponse
import app.luminous.core.session.SharedSessionPayload
import app.luminous.core.together.PhotoSyncQueue
import app.luminous.core.together.PhotoSyncTaskState
import app.luminous.core.together.TwoHalvesRenderer
import app.luminous.features.together.computeTimeBetween
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.file.Files
import java.util.concurrent.atomic.AtomicInteger

private class BetweenUsCredStore : CredentialStorage {
    private val map = mutableMapOf<String, String>()
    override fun putString(key: String, value: String) {
        map[key] = value
    }

    override fun getString(key: String): String? = map[key]
    override fun remove(key: String) {
        map.remove(key)
    }
}

class Phase8BetweenUsTests {
    @Test
    fun `identity manager refreshes single flight and preserves session when offline`() = runBlocking {
        val store = BetweenUsCredStore()
        val identityStore = DeviceIdentityStore(store)
        identityStore.saveSession(
            StoredAuthSession(
                userId = "u1",
                deviceId = "d1",
                accessToken = "tok-expired",
                refreshToken = "ref-1",
                expiresAt = "2020-01-01T00:00:00Z",
            ),
        )

        val refreshCalls = AtomicInteger(0)
        var failOffline = false
        val transport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                if (failOffline) throw ApiException.Offline(RuntimeException("offline"))
                if (url.endsWith("/api/v1/auth/refresh")) {
                    refreshCalls.incrementAndGet()
                    delay(50)
                    return RawHttpResponse(
                        statusCode = 200,
                        headers = emptyMap(),
                        body = """{"code":0,"data":{"userId":"u1","deviceId":"d1","accessToken":"tok-new","refreshToken":"ref-new","expiresAt":"2099-01-01T00:00:00Z"},"requestId":"r1"}""",
                    )
                }
                return RawHttpResponse(statusCode = 200, headers = emptyMap(), body = "{}")
            }
        }

        val client = ApiClient(ApiConfiguration(ApiEnvironment.STAGING), transport)
        val manager = IdentityManager(client, identityStore, store)

        val d1 = async { manager.validAccessToken() }
        val d2 = async { manager.validAccessToken() }
        assertEquals("tok-new", d1.await())
        assertEquals("tok-new", d2.await())
        assertEquals(1, refreshCalls.get())

        identityStore.saveSession(
            StoredAuthSession("u1", "d1", "tok-expired", "ref-new", "2020-01-01T00:00:00Z"),
        )
        failOffline = true
        var threwOffline = false
        try {
            manager.refreshSingleFlight()
        } catch (_: ApiException.Offline) {
            threwOffline = true
        }
        assertTrue(threwOffline)
        assertNotNull(manager.currentSession())
    }

    @Test
    fun `photo sync queue persists and cancels active tasks`() = runBlocking {
        val dir = Files.createTempDirectory("luminous-p8").toFile()
        try {
            val queue = PhotoSyncQueue(dir)
            val task = queue.enqueue("s1", "cap-1", "jpeg-bytes".toByteArray(), "left", null)
            assertEquals(PhotoSyncTaskState.PENDING, task.state)
            assertEquals("left", task.halfFrameSlot)

            val reloaded = PhotoSyncQueue(dir)
            assertEquals(1, reloaded.allTasks().size)
            assertEquals(task.contentSha256, reloaded.allTasks()[0].contentSha256)

            reloaded.cancelActiveTasks()
            assertEquals(PhotoSyncTaskState.CANCELLED, reloaded.allTasks()[0].state)
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun `time between formatting and exception guard`() {
        assertEquals("17 seconds apart", computeTimeBetween("2026-12-16T08:00:00Z", "2026-12-16T08:00:17Z"))
        assertEquals("1h 14m apart", computeTimeBetween("2026-12-16T08:00:00Z", "2026-12-16T09:14:00Z"))

        val session = SharedSessionPayload(
            sessionId = "s1",
            pairingId = "p1",
            sessionDate = "2026-12-16",
            initiatorUserId = "u1",
            initiatorTimezone = "Asia/Shanghai",
            partnerTimezone = "Asia/Tokyo",
            sharedSeed = 42L,
            promptId = "p1",
            promptTitle = "此刻",
            promptType = "poetry",
            captureFormat = "halfFrame",
            status = "in_progress",
            userAShotAt = "2026-12-16T08:00:00Z",
            userBShotAt = null,
            expiresAt = "2026-12-18T08:00:00Z",
            completedAt = null,
        )
        assertFalse(TwoHalvesRenderer.canResetDayInTimeException("2026-12-16", session, "u1"))
        assertTrue(TwoHalvesRenderer.canResetDayInTimeException("2026-12-16", session, "u2"))
    }
}
