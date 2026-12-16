package app.luminous

import app.luminous.core.auth.AuthService
import app.luminous.core.auth.CredentialStorage
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.RawHttpResponse
import app.luminous.core.pairing.PairingService
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.security.KeyFactory
import java.security.Signature
import java.security.spec.X509EncodedKeySpec
import java.util.Base64

private class InMemoryCredentialStorage : CredentialStorage {
    private val map = mutableMapOf<String, String>()
    override fun putString(key: String, value: String) {
        map[key] = value
    }

    override fun getString(key: String): String? = map[key]
    override fun remove(key: String) {
        map.remove(key)
    }
}

class Phase3AuthPairingTests {
    @Test
    fun `device identity generates valid secp256r1 SPKI and SHA256withECDSA signature`() {
        val identity = DeviceIdentityStore(InMemoryCredentialStorage())
        val spki1 = identity.publicKeySpkiBase64()
        val spki2 = identity.publicKeySpkiBase64()
        assertEquals(spki1, spki2)

        val pubKey = KeyFactory.getInstance("EC")
            .generatePublic(X509EncodedKeySpec(Base64.getDecoder().decode(spki1)))
        val nonce = "android-nonce-123"
        val sigBytes = Base64.getDecoder().decode(identity.signNonce(nonce))

        val verifier = Signature.getInstance("SHA256withECDSA")
        verifier.initVerify(pubKey)
        verifier.update(nonce.toByteArray(Charsets.UTF_8))
        assertTrue(verifier.verify(sigBytes))
    }

    @Test
    fun `auth register refresh and pairing invite join dissolve work end to end`() = runBlocking {
        val identity = DeviceIdentityStore(InMemoryCredentialStorage())
        val transport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                val body = when {
                    url.endsWith("/api/v1/auth/register") ->
                        """{"code":0,"data":{"userId":"u1","deviceId":"d1","accessToken":"tok1","refreshToken":"ref1","expiresAt":"2026-12-16T15:00:00Z"},"requestId":"r1"}"""
                    url.endsWith("/api/v1/auth/refresh") ->
                        """{"code":0,"data":{"userId":"u1","deviceId":"d1","accessToken":"tok2","refreshToken":"ref2","expiresAt":"2026-12-16T15:15:00Z"},"requestId":"r2"}"""
                    url.endsWith("/api/v1/pairing/invite") -> {
                        assertEquals("Bearer tok2", headers["Authorization"])
                        """{"code":0,"data":{"pairingId":"p1","status":"pending","inviteCode":"ABCD2345","qrPayload":"luminous://pair?code=ABCD2345","partnerUserId":null,"expiresAt":"2026-12-17T15:00:00Z","pairedAt":null},"requestId":"r3"}"""
                    }
                    url.endsWith("/api/v1/pairing/join") -> {
                        assertEquals("Bearer tok2", headers["Authorization"])
                        """{"code":0,"data":{"pairingId":"p1","status":"active","inviteCode":"ABCD2345","qrPayload":"luminous://pair?code=ABCD2345","partnerUserId":"u2","expiresAt":"2026-12-17T15:00:00Z","pairedAt":"2026-12-16T15:01:00Z"},"requestId":"r4"}"""
                    }
                    url.endsWith("/api/v1/pairing/dissolve") ->
                        """{"code":0,"data":{"pairingId":"p1","status":"dissolved","inviteCode":"ABCD2345","qrPayload":"luminous://pair?code=ABCD2345","partnerUserId":"u2","expiresAt":"2026-12-17T15:00:00Z","pairedAt":"2026-12-16T15:01:00Z"},"requestId":"r5"}"""
                    else -> "{}"
                }
                return RawHttpResponse(200, body, mapOf("x-request-id" to "r1"))
            }
        }

        val client = ApiClient(ApiConfiguration(environment = ApiEnvironment.STAGING), transport = transport)
        val authService = AuthService(client, identity)
        val pairingService = PairingService(client, identity)

        val s1 = authService.registerAnonymous("Pixel")
        assertEquals("tok1", s1.accessToken)

        val s2 = authService.refreshSession()
        assertEquals("tok2", s2.accessToken)
        assertEquals("ref2", s2.refreshToken)

        val inv = pairingService.createInvite()
        assertEquals("pending", inv.status)
        assertEquals("ABCD2345", PairingService.parseInviteCode(inv.qrPayload.orEmpty()))

        val joined = pairingService.join("luminous://pair?code=abcd2345")
        assertEquals("active", joined.status)
        assertEquals("u2", joined.partnerUserId)

        val dissolved = pairingService.dissolve()
        assertEquals("dissolved", dissolved.status)
    }
}
