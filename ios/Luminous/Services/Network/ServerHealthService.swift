import Foundation

struct HealthStatusResponse: Decodable, Sendable {
    let status: String
    let service: String?
}

struct ReadyStatusResponse: Decodable, Sendable {
    let status: String
}

struct PingPayload: Decodable, Sendable {
    let message: String
    let serverTime: String
}

struct VersionPayload: Decodable, Sendable {
    let service: String
    let version: String
    let apiVersion: String
    let serverTime: String
}

struct TimePayload: Decodable, Sendable {
    let unixMillis: Int64
    let utc: String
}

struct ServerConnectionReport: Sendable {
    let environment: APIEnvironment
    let baseURLString: String
    let isReachable: Bool
    let isDatabaseReady: Bool
    let statusCode: Int?
    let latencyMs: Int?
    let serviceVersion: String?
    let serverTime: String?
    let requestID: String?
    let errorMessage: String?
}

final class ServerHealthService: Sendable {
    private let client: APIClient
    private let configuration: APIConfiguration

    init(
        configuration: APIConfiguration,
        transport: URLSessionDataTransport? = nil
    ) {
        self.configuration = configuration
        self.client = APIClient(configuration: configuration, transport: transport)
    }

    func testConnection() async -> ServerConnectionReport {
        do {
            let pingResponse = try await client.send(.ping, as: APIEnvelope<PingPayload>.self)
            let versionResponse = try? await client.send(.version, as: APIEnvelope<VersionPayload>.self)
            let readyResponse = try? await client.send(.ready, as: ReadyStatusResponse.self)

            let isReady = readyResponse?.value.status == "ready"
            return ServerConnectionReport(
                environment: configuration.environment,
                baseURLString: configuration.baseURL.absoluteString,
                isReachable: true,
                isDatabaseReady: isReady,
                statusCode: pingResponse.statusCode,
                latencyMs: pingResponse.latencyMs,
                serviceVersion: versionResponse?.value.data.version,
                serverTime: pingResponse.value.data.serverTime,
                requestID: pingResponse.requestID ?? pingResponse.value.requestId,
                errorMessage: isReady ? nil : "服务已连通，但数据库或迁移尚未就绪 (/ready)"
            )
        } catch let apiError as APIError {
            return ServerConnectionReport(
                environment: configuration.environment,
                baseURLString: configuration.baseURL.absoluteString,
                isReachable: false,
                isDatabaseReady: false,
                statusCode: apiError.statusCode,
                latencyMs: nil,
                serviceVersion: nil,
                serverTime: nil,
                requestID: apiError.requestID,
                errorMessage: apiError.localizedDescription
            )
        } catch {
            return ServerConnectionReport(
                environment: configuration.environment,
                baseURLString: configuration.baseURL.absoluteString,
                isReachable: false,
                isDatabaseReady: false,
                statusCode: nil,
                latencyMs: nil,
                serviceVersion: nil,
                serverTime: nil,
                requestID: nil,
                errorMessage: error.localizedDescription
            )
        }
    }
}
