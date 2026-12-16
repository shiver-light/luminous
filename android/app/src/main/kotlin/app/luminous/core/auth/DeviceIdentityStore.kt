package app.luminous.core.auth

import android.content.Context
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.security.spec.PKCS8EncodedKeySpec
import java.security.spec.X509EncodedKeySpec
import java.util.Base64

@Serializable
data class StoredAuthSession(
    val userId: String,
    val deviceId: String,
    val accessToken: String,
    val refreshToken: String,
    val expiresAt: String,
)

interface CredentialStorage {
    fun putString(key: String, value: String)
    fun getString(key: String): String?
    fun remove(key: String)
}

class SharedPrefsCredentialStorage(context: Context) : CredentialStorage {
    private val prefs = context.getSharedPreferences("luminous_identity", Context.MODE_PRIVATE)

    override fun putString(key: String, value: String) {
        prefs.edit().putString(key, value).apply()
    }

    override fun getString(key: String): String? = prefs.getString(key, null)

    override fun remove(key: String) {
        prefs.edit().remove(key).apply()
    }
}

class DeviceIdentityStore(
    private val storage: CredentialStorage,
    private val json: Json = Json { ignoreUnknownKeys = true },
) {
    fun loadOrCreateKeyPair(): KeyPair {
        val privB64 = storage.getString(KEY_PRIVATE)
        val pubB64 = storage.getString(KEY_PUBLIC)
        if (!privB64.isNullOrBlank() && !pubB64.isNullOrBlank()) {
            val kf = KeyFactory.getInstance("EC")
            val priv = kf.generatePrivate(PKCS8EncodedKeySpec(Base64.getDecoder().decode(privB64)))
            val pub = kf.generatePublic(X509EncodedKeySpec(Base64.getDecoder().decode(pubB64)))
            return KeyPair(pub, priv)
        }
        val gen = KeyPairGenerator.getInstance("EC")
        gen.initialize(ECGenParameterSpec("secp256r1"))
        val kp = gen.generateKeyPair()
        storage.putString(KEY_PRIVATE, Base64.getEncoder().encodeToString(kp.private.encoded))
        storage.putString(KEY_PUBLIC, Base64.getEncoder().encodeToString(kp.public.encoded))
        return kp
    }

    fun publicKeySpkiBase64(): String {
        val kp = loadOrCreateKeyPair()
        return Base64.getEncoder().encodeToString(kp.public.encoded)
    }

    fun signNonce(nonce: String): String {
        val kp = loadOrCreateKeyPair()
        val sig = Signature.getInstance("SHA256withECDSA")
        sig.initSign(kp.private)
        sig.update(nonce.toByteArray(Charsets.UTF_8))
        return Base64.getEncoder().encodeToString(sig.sign())
    }

    fun saveSession(session: StoredAuthSession) {
        storage.putString(KEY_SESSION, json.encodeToString(session))
    }

    fun loadSession(): StoredAuthSession? {
        val raw = storage.getString(KEY_SESSION) ?: return null
        return runCatching { json.decodeFromString<StoredAuthSession>(raw) }.getOrNull()
    }

    fun clearSession() {
        storage.remove(KEY_SESSION)
    }

    companion object {
        private const val KEY_PRIVATE = "device_ec_private_pkcs8"
        private const val KEY_PUBLIC = "device_ec_public_spki"
        private const val KEY_SESSION = "auth_session_json"
    }
}
