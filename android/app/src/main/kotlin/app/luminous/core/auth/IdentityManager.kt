package app.luminous.core.auth

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.security.KeyStore
import java.time.Instant
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlin.io.encoding.Base64
import kotlin.io.encoding.ExperimentalEncodingApi

/**
 * CredentialStorage backed by Android Keystore AES-256-GCM wrapping keys.
 * Long-term EC private keys and refresh tokens are never persisted in plaintext.
 */
@OptIn(ExperimentalEncodingApi::class)
class KeystoreCredentialStorage(context: Context) : CredentialStorage {
    private val prefs = context.getSharedPreferences("luminous_identity_v2", Context.MODE_PRIVATE)
    private val keyAlias = "luminous_identity_master_key"

    override fun putString(key: String, value: String) {
        val secretKey = getOrCreateMasterKey()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey)
        val iv = cipher.iv
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val combined = ByteArray(iv.size + encrypted.size)
        System.arraycopy(iv, 0, combined, 0, iv.size)
        System.arraycopy(encrypted, 0, combined, iv.size, encrypted.size)
        prefs.edit().putString(key, Base64.encode(combined)).apply()
    }

    override fun getString(key: String): String? {
        val encoded = prefs.getString(key, null) ?: return null
        return runCatching {
            val combined = Base64.decode(encoded)
            if (combined.size <= 12) return null
            val iv = combined.copyOfRange(0, 12)
            val ciphertext = combined.copyOfRange(12, combined.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateMasterKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(ciphertext), Charsets.UTF_8)
        }.getOrNull()
    }

    override fun remove(key: String) {
        prefs.edit().remove(key).apply()
    }

    private fun getOrCreateMasterKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(keyAlias, null) as? SecretKey)?.let { return it }
        val keyGen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            keyAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        keyGen.init(spec)
        return keyGen.generateKey()
    }
}

enum class IdentityState {
    UNREGISTERED,
    AUTHENTICATED,
    EXPIRED,
    NETWORK_UNAVAILABLE,
    REVOKED,
}

class IdentityManager(
    client: ApiClient,
    private val identityStore: DeviceIdentityStore,
    private val displayNameStorage: CredentialStorage = identityStoreStorageFallback(identityStore),
) {
    private val authService = AuthService(client, identityStore)
    private val refreshMutex = Mutex()
    private val displayNameKey = "between_us_display_name"

    fun currentState(): IdentityState {
        val session = identityStore.loadSession() ?: return IdentityState.UNREGISTERED
        return if (isExpiringSoon(session.expiresAt)) IdentityState.EXPIRED else IdentityState.AUTHENTICATED
    }

    fun currentSession(): StoredAuthSession? = identityStore.loadSession()

    fun displayName(): String =
        displayNameStorage.getString(displayNameKey)?.trim()?.takeIf { it.isNotEmpty() } ?: "L."

    fun updateDisplayName(name: String) {
        val trimmed = name.trim().take(16)
        if (trimmed.isEmpty()) {
            displayNameStorage.remove(displayNameKey)
        } else {
            displayNameStorage.putString(displayNameKey, trimmed)
        }
    }

    suspend fun ensureAuthenticated(): StoredAuthSession {
        val existing = identityStore.loadSession()
        if (existing != null) {
            if (!isExpiringSoon(existing.expiresAt)) {
                return existing
            }
            return refreshSingleFlight()
        }
        val payload = authService.registerAnonymous(deviceName = displayName())
        return StoredAuthSession(
            userId = payload.userId,
            deviceId = payload.deviceId,
            accessToken = payload.accessToken,
            refreshToken = payload.refreshToken,
            expiresAt = payload.expiresAt,
        )
    }

    suspend fun validAccessToken(): String = ensureAuthenticated().accessToken

    suspend fun forceRefreshAccessToken(): String = refreshMutex.withLock {
        val refreshed = try {
            val res = authService.refreshSession()
            StoredAuthSession(
                userId = res.userId,
                deviceId = res.deviceId,
                accessToken = res.accessToken,
                refreshToken = res.refreshToken,
                expiresAt = res.expiresAt,
            )
        } catch (ex: ApiException) {
            when (ex) {
                is ApiException.Offline, is ApiException.Timeout, is ApiException.TlsError, is ApiException.Transport ->
                    throw ex
                is ApiException.HttpStatus -> {
                    if (ex.statusCode == 401 || ex.statusCode == 404) {
                        val verified = authService.authenticateExistingDevice()
                        StoredAuthSession(
                            userId = verified.userId,
                            deviceId = verified.deviceId,
                            accessToken = verified.accessToken,
                            refreshToken = verified.refreshToken,
                            expiresAt = verified.expiresAt,
                        )
                    } else {
                        throw ex
                    }
                }
                else -> throw ex
            }
        }
        refreshed.accessToken
    }

    suspend fun refreshSingleFlight(): StoredAuthSession = refreshMutex.withLock {
        val latest = identityStore.loadSession()
        if (latest != null && !isExpiringSoon(latest.expiresAt)) {
            return@withLock latest
        }
        try {
            val refreshed = authService.refreshSession()
            StoredAuthSession(
                userId = refreshed.userId,
                deviceId = refreshed.deviceId,
                accessToken = refreshed.accessToken,
                refreshToken = refreshed.refreshToken,
                expiresAt = refreshed.expiresAt,
            )
        } catch (ex: ApiException) {
            when (ex) {
                is ApiException.Offline, is ApiException.Timeout, is ApiException.TlsError, is ApiException.Transport ->
                    throw ex
                is ApiException.HttpStatus -> {
                    if (ex.statusCode == 401 || ex.statusCode == 404) {
                        val verified = authService.authenticateExistingDevice()
                        StoredAuthSession(
                            userId = verified.userId,
                            deviceId = verified.deviceId,
                            accessToken = verified.accessToken,
                            refreshToken = verified.refreshToken,
                            expiresAt = verified.expiresAt,
                        )
                    } else {
                        throw ex
                    }
                }
                else -> throw ex
            }
        }
    }

    suspend fun signOut() {
        runCatching { authService.logout() }
        identityStore.clearSession()
    }

    private fun isExpiringSoon(expiresAt: String): Boolean {
        val expiry = runCatching { Instant.parse(expiresAt) }.getOrNull() ?: return true
        return expiry.minusSeconds(60).isBefore(Instant.now())
    }
}

private fun identityStoreStorageFallback(store: DeviceIdentityStore): CredentialStorage =
    object : CredentialStorage {
        private var cached: String? = null
        override fun putString(key: String, value: String) {
            cached = value
        }
        override fun getString(key: String): String? = cached
        override fun remove(key: String) {
            cached = null
        }
    }
