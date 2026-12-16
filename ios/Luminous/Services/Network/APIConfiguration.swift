import Foundation

enum APIEnvironment: String, CaseIterable, Identifiable, Sendable {
    case local
    case staging
    case production

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .local:
            return "Local"
        case .staging:
            return "Staging"
        case .production:
            return "Production"
        }
    }

    var chineseDescription: String {
        switch self {
        case .local:
            return "本地 Mac 服务 (127.0.0.1:8080)"
        case .staging:
            return "Cloudflare Tunnel 测试环境"
        case .production:
            return "正式环境（预留）"
        }
    }

    var baseURL: URL {
        switch self {
        case .local:
            return URL(string: "http://127.0.0.1:8080")!
        case .staging:
            return URL(string: "https://dev-api.shiverlight.date")!
        case .production:
            return URL(string: "https://api.shiverlight.date")!
        }
    }

    static var selectableDebugEnvironments: [APIEnvironment] {
        [.local, .staging]
    }
}

struct APIConfiguration: Sendable {
    let environment: APIEnvironment
    let requestTimeout: TimeInterval
    let appVersion: String

    var baseURL: URL {
        environment.baseURL
    }

    static func `default`(
        environment: APIEnvironment = .staging,
        requestTimeout: TimeInterval = 10.0,
        bundle: Bundle = .main
    ) -> APIConfiguration {
        let shortVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return APIConfiguration(
            environment: environment,
            requestTimeout: requestTimeout,
            appVersion: shortVersion
        )
    }
}
