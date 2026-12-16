package app.luminous.core.network

import kotlinx.serialization.Serializable

@Serializable
data class HealthStatusResponse(
    val status: String,
    val service: String? = null,
)

@Serializable
data class ReadyStatusResponse(
    val status: String,
)

@Serializable
data class PingPayload(
    val message: String,
    val serverTime: String,
)

@Serializable
data class VersionPayload(
    val service: String,
    val version: String,
    val apiVersion: String,
    val serverTime: String,
)

@Serializable
data class TimePayload(
    val unixMillis: Long,
    val utc: String,
)

data class ServerConnectionReport(
    val environment: ApiEnvironment,
    val baseUrl: String,
    val isReachable: Boolean,
    val isDatabaseReady: Boolean,
    val statusCode: Int?,
    val latencyMs: Long?,
    val serviceVersion: String?,
    val serverTime: String?,
    val requestId: String?,
    val errorMessage: String?,
)

class ServerHealthService(
    private val configuration: ApiConfiguration,
    private val transport: HttpTransport = UrlConnectionHttpTransport(),
) {
    private val client = ApiClient(configuration = configuration, transport = transport)

    suspend fun testConnection(): ServerConnectionReport {
        return try {
            val pingResponse = client.send<ApiEnvelope<PingPayload>>(ApiEndpoint.Ping)
            val versionResponse = runCatching {
                client.send<ApiEnvelope<VersionPayload>>(ApiEndpoint.Version)
            }.getOrNull()
            val readyResponse = runCatching {
                client.send<ReadyStatusResponse>(ApiEndpoint.Ready)
            }.getOrNull()

            val isReady = readyResponse?.value?.status == "ready"
            ServerConnectionReport(
                environment = configuration.environment,
                baseUrl = configuration.baseUrl,
                isReachable = true,
                isDatabaseReady = isReady,
                statusCode = pingResponse.statusCode,
                latencyMs = pingResponse.latencyMs,
                serviceVersion = versionResponse?.value?.data?.version,
                serverTime = pingResponse.value.data.serverTime,
                requestId = pingResponse.requestId ?: pingResponse.value.requestId,
                errorMessage = if (isReady) null else "服务已连通，但数据库或迁移尚未就绪 (/ready)",
            )
        } catch (e: ApiException.HttpStatus) {
            ServerConnectionReport(
                environment = configuration.environment,
                baseUrl = configuration.baseUrl,
                isReachable = false,
                isDatabaseReady = false,
                statusCode = e.statusCode,
                latencyMs = null,
                serviceVersion = null,
                serverTime = null,
                requestId = e.requestId,
                errorMessage = e.message,
            )
        } catch (e: Exception) {
            ServerConnectionReport(
                environment = configuration.environment,
                baseUrl = configuration.baseUrl,
                isReachable = false,
                isDatabaseReady = false,
                statusCode = null,
                latencyMs = null,
                serviceVersion = null,
                serverTime = null,
                requestId = null,
                errorMessage = e.message ?: "连接失败",
            )
        }
    }
}
