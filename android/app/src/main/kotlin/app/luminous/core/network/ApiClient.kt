package app.luminous.core.network

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.IOException
import java.net.HttpURLConnection
import java.net.Proxy
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import java.util.UUID
import javax.net.ssl.SSLException

enum class HttpMethod(val rawValue: String) {
    GET("GET"),
    POST("POST"),
    PUT("PUT"),
    PATCH("PATCH"),
    DELETE("DELETE"),
}

data class ApiEndpoint(
    val path: String,
    val method: HttpMethod = HttpMethod.GET,
    val bodyJson: String? = null,
    val rawBody: ByteArray? = null,
    val bearerToken: String? = null,
    val extraHeaders: Map<String, String> = emptyMap(),
) {
    fun resolveUrl(baseUrl: String): String {
        val trimmedBase = baseUrl.trimEnd('/')
        val normalizedPath = if (path.startsWith("/")) path else "/$path"
        return "$trimmedBase$normalizedPath"
    }

    companion object {
        val Health = ApiEndpoint("/health")
        val Ready = ApiEndpoint("/ready")
        val Version = ApiEndpoint("/api/v1/version")
        val Ping = ApiEndpoint("/api/v1/ping")
        val Time = ApiEndpoint("/api/v1/time")
    }
}

@Serializable
data class ApiEnvelope<T>(
    val code: Int,
    val data: T,
    val requestId: String? = null,
)

@Serializable
data class ApiErrorPayload(
    val code: Int? = null,
    val message: String? = null,
    val requestId: String? = null,
)

data class ApiResponse<T>(
    val value: T,
    val statusCode: Int,
    val requestId: String?,
    val latencyMs: Long,
)

sealed class ApiException(message: String, cause: Throwable? = null) : Exception(message, cause) {
    class InvalidUrl(detail: String) : ApiException("无效的服务器地址：$detail")
    class Timeout(cause: Throwable) : ApiException("请求超时，请检查服务器或网络状态", cause)
    class Offline(cause: Throwable) : ApiException("当前设备无网络连接", cause)
    class TlsError(detail: String, cause: Throwable) : ApiException("TLS 安全校验失败：$detail", cause)
    class Transport(detail: String, cause: Throwable) : ApiException("网络传输异常：$detail", cause)
    class HttpStatus(
        val statusCode: Int,
        val errorCode: Int?,
        val serverMessage: String?,
        val requestId: String?,
    ) : ApiException(
        if (!serverMessage.isNullOrBlank()) {
            "服务器返回 HTTP $statusCode：$serverMessage"
        } else {
            "服务器返回 HTTP $statusCode"
        },
    )
    class Decoding(detail: String, cause: Throwable) : ApiException("响应解析失败：$detail", cause)
}

data class RawBytesResponse(
    val statusCode: Int,
    val body: ByteArray,
    val headers: Map<String, String>,
)

interface HttpTransport {
    suspend fun execute(
        url: String,
        method: String,
        headers: Map<String, String>,
        bodyJson: String?,
        timeoutMillis: Int,
    ): RawHttpResponse

    suspend fun executeRaw(
        url: String,
        method: String,
        headers: Map<String, String>,
        bodyBytes: ByteArray?,
        timeoutMillis: Int,
    ): RawBytesResponse {
        val textRes = execute(url, method, headers, bodyBytes?.toString(Charsets.UTF_8), timeoutMillis)
        return RawBytesResponse(textRes.statusCode, textRes.body.toByteArray(Charsets.UTF_8), textRes.headers)
    }
}

data class RawHttpResponse(
    val statusCode: Int,
    val body: String,
    val headers: Map<String, String>,
)

class UrlConnectionHttpTransport : HttpTransport {
    override suspend fun execute(
        url: String,
        method: String,
        headers: Map<String, String>,
        bodyJson: String?,
        timeoutMillis: Int,
    ): RawHttpResponse {
        val res = executeRaw(url, method, headers, bodyJson?.toByteArray(Charsets.UTF_8), timeoutMillis)
        return RawHttpResponse(res.statusCode, res.body.toString(Charsets.UTF_8), res.headers)
    }

    override suspend fun executeRaw(
        url: String,
        method: String,
        headers: Map<String, String>,
        bodyBytes: ByteArray?,
        timeoutMillis: Int,
    ): RawBytesResponse = withContext(Dispatchers.IO) {
        val parsedUrl = try {
            URL(url)
        } catch (e: Exception) {
            throw ApiException.InvalidUrl(url)
        }
        val host = parsedUrl.host.orEmpty()
        val isLocalHost = host == "127.0.0.1" || host == "localhost" || host == "10.0.2.2" ||
            host.startsWith("192.168.") || host.startsWith("10.")
        val conn = ((if (isLocalHost) parsedUrl.openConnection(Proxy.NO_PROXY) else parsedUrl.openConnection()) as? HttpURLConnection)
            ?: throw ApiException.InvalidUrl(url)
        try {
            conn.requestMethod = method
            conn.connectTimeout = timeoutMillis
            conn.readTimeout = timeoutMillis
            conn.useCaches = false
            headers.forEach { (key, value) -> conn.setRequestProperty(key, value) }
            if (bodyBytes != null) {
                conn.doOutput = true
                if (!headers.containsKey("Content-Type")) {
                    conn.setRequestProperty("Content-Type", "application/json")
                }
                conn.outputStream.use { it.write(bodyBytes) }
            }

            val statusCode = conn.responseCode
            val stream = if (statusCode in 200..299) conn.inputStream else conn.errorStream
            val body = stream?.readBytes() ?: ByteArray(0)
            val responseHeaders = mutableMapOf<String, String>()
            conn.headerFields.forEach { (k, v) ->
                if (k != null && !v.isNullOrEmpty()) {
                    responseHeaders[k.lowercase()] = v.first()
                }
            }
            RawBytesResponse(statusCode = statusCode, body = body, headers = responseHeaders)
        } catch (e: SocketTimeoutException) {
            throw ApiException.Timeout(e)
        } catch (e: UnknownHostException) {
            throw ApiException.Offline(e)
        } catch (e: SSLException) {
            throw ApiException.TlsError(e.message ?: "SSL error", e)
        } catch (e: IOException) {
            throw ApiException.Transport(e.message ?: "I/O error", e)
        } finally {
            conn.disconnect()
        }
    }
}

class ApiClient(
    val configuration: ApiConfiguration,
    val transport: HttpTransport = UrlConnectionHttpTransport(),
    val json: Json = Json { ignoreUnknownKeys = true },
) {
    @Volatile
    var unauthorizedTokenRefresher: (suspend () -> String)? = null

    suspend fun sendRaw(endpoint: ApiEndpoint, allowAuthRetry: Boolean = true): ApiResponse<ByteArray> {
        val url = endpoint.resolveUrl(configuration.baseUrl)
        val headers = buildMap {
            put("Accept", "application/json")
            put("X-Client-Platform", "Android")
            put("X-Client-Version", configuration.appVersion)
            put("X-Request-Id", UUID.randomUUID().toString().lowercase())
            if (!endpoint.bearerToken.isNullOrBlank()) {
                put("Authorization", "Bearer ${endpoint.bearerToken}")
            }
            putAll(endpoint.extraHeaders)
        }
        val bodyBytes = endpoint.rawBody ?: endpoint.bodyJson?.toByteArray(Charsets.UTF_8)
        val started = System.nanoTime()
        val effectiveTimeoutMillis = if (endpoint.path.startsWith("/api/v1/photos/")) {
            maxOf(configuration.requestTimeoutMillis, 60_000)
        } else {
            configuration.requestTimeoutMillis
        }
        val raw = transport.executeRaw(
            url = url,
            method = endpoint.method.rawValue,
            headers = headers,
            bodyBytes = bodyBytes,
            timeoutMillis = effectiveTimeoutMillis,
        )
        val latencyMs = ((System.nanoTime() - started) / 1_000_000L).coerceAtLeast(1L)
        val headerRequestId = raw.headers["x-request-id"]

        if (raw.statusCode == 401 && allowAuthRetry && !endpoint.bearerToken.isNullOrBlank()) {
            val refresher = unauthorizedTokenRefresher
            if (refresher != null) {
                val freshToken = refresher()
                if (freshToken.isNotBlank()) {
                    return sendRaw(endpoint.copy(bearerToken = freshToken), allowAuthRetry = false)
                }
            }
        }

        if (raw.statusCode !in 200..299) {
            val bodyText = raw.body.toString(Charsets.UTF_8)
            val payload = runCatching { json.decodeFromString<ApiErrorPayload>(bodyText) }.getOrNull()
            throw ApiException.HttpStatus(
                statusCode = raw.statusCode,
                errorCode = payload?.code,
                serverMessage = payload?.message,
                requestId = payload?.requestId ?: headerRequestId,
            )
        }

        return ApiResponse(
            value = raw.body,
            statusCode = raw.statusCode,
            requestId = headerRequestId,
            latencyMs = latencyMs,
        )
    }

    suspend inline fun <reified T> send(endpoint: ApiEndpoint): ApiResponse<T> {
        val raw = sendRaw(endpoint)
        val decoded = try {
            json.decodeFromString<T>(raw.value.toString(Charsets.UTF_8))
        } catch (e: Exception) {
            throw ApiException.Decoding(e.message ?: "JSON decode error", e)
        }

        return ApiResponse(
            value = decoded,
            statusCode = raw.statusCode,
            requestId = raw.requestId,
            latencyMs = raw.latencyMs,
        )
    }
}
