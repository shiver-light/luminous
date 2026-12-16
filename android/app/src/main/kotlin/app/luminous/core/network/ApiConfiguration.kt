package app.luminous.core.network

import app.luminous.BuildConfig

enum class ApiEnvironment(
    val id: String,
    val displayName: String,
    val chineseDescription: String,
    val baseUrl: String,
) {
    LOCAL(
        id = "local",
        displayName = "Local",
        chineseDescription = "本地 Mac 服务 (Android 模拟器 10.0.2.2:8080)",
        baseUrl = "http://10.0.2.2:8080",
    ),
    STAGING(
        id = "staging",
        displayName = "Staging",
        chineseDescription = "Cloudflare Tunnel 测试环境",
        baseUrl = "https://dev-api.shiverlight.date",
    ),
    PRODUCTION(
        id = "production",
        displayName = "Production",
        chineseDescription = "正式环境（预留）",
        baseUrl = "https://api.shiverlight.date",
    );

    companion object {
        val selectableDebugEnvironments: List<ApiEnvironment> = listOf(LOCAL, STAGING)

        fun fromId(id: String?): ApiEnvironment =
            entries.firstOrNull { it.id == id } ?: STAGING
    }
}

data class ApiConfiguration(
    val environment: ApiEnvironment = ApiEnvironment.fromId(BuildConfig.API_ENV),
    val customBaseUrl: String? = null,
    val requestTimeoutMillis: Int = 10_000,
    val appVersion: String = "1.0",
) {
    val baseUrl: String
        get() = if (environment == ApiEnvironment.LOCAL && !customBaseUrl.isNullOrBlank()) {
            customBaseUrl.trim().trimEnd('/')
        } else {
            environment.baseUrl
        }
}
