package app.luminous

import androidx.test.ext.junit.runners.AndroidJUnit4
import app.luminous.core.auth.AuthService
import app.luminous.core.auth.CredentialStorage
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.RawHttpResponse
import app.luminous.core.network.ServerHealthService
import app.luminous.core.network.UrlConnectionHttpTransport
import app.luminous.core.pairing.PairingService
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

private class EphemeralCredentialStorage : CredentialStorage {
    private val map = mutableMapOf<String, String>()
    override fun putString(key: String, value: String) {
        map[key] = value
    }

    override fun getString(key: String): String? = map[key]
    override fun remove(key: String) {
        map.remove(key)
    }
}

@RunWith(AndroidJUnit4::class)
class LiveServerEndToEndTest {
    @Test
    fun localAdbReverseHealthAndPhase3AuthPairingEndToEnd() = runBlocking {
        // Rewrite 10.0.2.2 -> 127.0.0.1 so physical device via `adb reverse tcp:8080 tcp:8080` hits Mac Docker API.
        val baseTransport = UrlConnectionHttpTransport()
        val adbReverseTransport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                return baseTransport.execute(
                    url = url.replace("http://10.0.2.2:8080", "http://127.0.0.1:8080"),
                    method = method,
                    headers = headers,
                    bodyJson = bodyJson,
                    timeoutMillis = timeoutMillis,
                )
            }
        }

        val config = ApiConfiguration(environment = ApiEnvironment.LOCAL, requestTimeoutMillis = 10_000, appVersion = "1.0-e2e")
        val healthReport = ServerHealthService(configuration = config, transport = adbReverseTransport).testConnection()
        assertTrue("Expected local server reachable, error=${healthReport.errorMessage}", healthReport.isReachable)
        assertTrue("Expected local DB ready, error=${healthReport.errorMessage}", healthReport.isDatabaseReady)
        assertEquals("0.1.0", healthReport.serviceVersion)

        val client = ApiClient(configuration = config, transport = adbReverseTransport)
        val identityA = DeviceIdentityStore(EphemeralCredentialStorage())
        val identityB = DeviceIdentityStore(EphemeralCredentialStorage())
        val authA = AuthService(client, identityA)
        val authB = AuthService(client, identityB)
        val pairingA = PairingService(client, identityA)
        val pairingB = PairingService(client, identityB)

        val regA = authA.registerAnonymous("MEY-AN00-A")
        val verifiedA = authA.authenticateExistingDevice()
        assertEquals(regA.userId, verifiedA.userId)
        val refreshedA = authA.refreshSession()
        assertEquals(regA.userId, refreshedA.userId)

        val regB = authB.registerAnonymous("MEY-AN00-B")
        val invite = pairingA.createInvite()
        assertEquals("pending", invite.status)
        assertNotNull(invite.inviteCode)

        val joined = pairingB.join(invite.qrPayload ?: invite.inviteCode!!)
        assertEquals("active", joined.status)
        assertEquals(regA.userId, joined.partnerUserId)

        val statusA = pairingA.fetchStatus()
        assertEquals("active", statusA.status)
        assertEquals(regB.userId, statusA.partnerUserId)

        val dissolved = pairingB.dissolve()
        assertEquals("dissolved", dissolved.status)

        authA.logout()
        authB.logout()
    }
}
