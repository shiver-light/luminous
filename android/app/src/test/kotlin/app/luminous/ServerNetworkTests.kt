package app.luminous

import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEndpoint
import app.luminous.core.network.ApiEnvelope
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.network.ApiException
import app.luminous.core.network.HttpTransport
import app.luminous.core.network.PingPayload
import app.luminous.core.network.RawHttpResponse
import app.luminous.core.network.ReadyStatusResponse
import app.luminous.core.network.ServerHealthService
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.SocketTimeoutException

class ServerNetworkTests {
    @Test
    fun `environment base URLs match specification`() {
        assertEquals("http://10.0.2.2:8080", ApiEnvironment.LOCAL.baseUrl)
        assertEquals("https://dev-api.shiverlight.date", ApiEnvironment.STAGING.baseUrl)
        assertEquals("https://api.shiverlight.date", ApiEnvironment.PRODUCTION.baseUrl)
    }

    @Test
    fun `api client decodes ping envelope and attaches headers`() = runBlocking {
        val transport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                assertEquals("https://dev-api.shiverlight.date/api/v1/ping", url)
                assertEquals("GET", method)
                assertEquals("Android", headers["X-Client-Platform"])
                assertTrue(!headers["X-Request-Id"].isNullOrBlank())
                return RawHttpResponse(
                    statusCode = 200,
                    body = """{"code":0,"data":{"message":"pong","serverTime":"2026-12-15T12:00:00Z"},"requestId":"srv-1"}""",
                    headers = mapOf("x-request-id" to "srv-1"),
                )
            }
        }

        val client = ApiClient(
            configuration = ApiConfiguration(environment = ApiEnvironment.STAGING, appVersion = "1.0.0"),
            transport = transport,
        )
        val res = client.send<ApiEnvelope<PingPayload>>(ApiEndpoint.Ping)
        assertEquals(200, res.statusCode)
        assertEquals("pong", res.value.data.message)
        assertEquals("srv-1", res.requestId)
    }

    @Test
    fun `api client maps http status and timeout errors`() = runBlocking {
        val httpErrorTransport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                return RawHttpResponse(
                    statusCode = 503,
                    body = """{"code":10503,"message":"not_ready","requestId":"req-503"}""",
                    headers = mapOf("x-request-id" to "req-503"),
                )
            }
        }
        val httpClient = ApiClient(ApiConfiguration(environment = ApiEnvironment.LOCAL), transport = httpErrorTransport)
        var caughtStatus: ApiException.HttpStatus? = null
        try {
            httpClient.send<ReadyStatusResponse>(ApiEndpoint.Ready)
        } catch (e: ApiException.HttpStatus) {
            caughtStatus = e
        }
        assertEquals(503, caughtStatus?.statusCode)
        assertEquals("req-503", caughtStatus?.requestId)

        val timeoutTransport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                throw ApiException.Timeout(SocketTimeoutException("timeout"))
            }
        }
        val timeoutClient = ApiClient(ApiConfiguration(environment = ApiEnvironment.LOCAL), transport = timeoutTransport)
        var caughtTimeout = false
        try {
            timeoutClient.send<ApiEnvelope<PingPayload>>(ApiEndpoint.Ping)
        } catch (_: ApiException.Timeout) {
            caughtTimeout = true
        }
        assertTrue(caughtTimeout)
    }

    @Test
    fun `server health service aggregates ping version and readiness`() = runBlocking {
        val transport = object : HttpTransport {
            override suspend fun execute(
                url: String,
                method: String,
                headers: Map<String, String>,
                bodyJson: String?,
                timeoutMillis: Int,
            ): RawHttpResponse {
                val body = when {
                    url.endsWith("/api/v1/ping") -> """{"code":0,"data":{"message":"pong","serverTime":"2026-12-15T12:00:00Z"},"requestId":"r1"}"""
                    url.endsWith("/api/v1/version") -> """{"code":0,"data":{"service":"luminous","version":"0.1.0","apiVersion":"v1","serverTime":"2026-12-15T12:00:00Z"},"requestId":"r2"}"""
                    url.endsWith("/ready") -> """{"status":"ready"}"""
                    else -> "{}"
                }
                return RawHttpResponse(statusCode = 200, body = body, headers = mapOf("x-request-id" to "r1"))
            }
        }
        val service = ServerHealthService(
            configuration = ApiConfiguration(environment = ApiEnvironment.STAGING),
            transport = transport,
        )
        val report = service.testConnection()
        assertTrue(report.isReachable)
        assertTrue(report.isDatabaseReady)
        assertEquals("0.1.0", report.serviceVersion)
        assertNull(report.errorMessage)

        val failingService = ServerHealthService(
            configuration = ApiConfiguration(environment = ApiEnvironment.STAGING),
            transport = object : HttpTransport {
                override suspend fun execute(url: String, method: String, headers: Map<String, String>, bodyJson: String?, timeoutMillis: Int): RawHttpResponse {
                    throw ApiException.Offline(RuntimeException("offline"))
                }
            },
        )
        val failedReport = failingService.testConnection()
        assertFalse(failedReport.isReachable)
        assertFalse(failedReport.isDatabaseReady)
    }
}
