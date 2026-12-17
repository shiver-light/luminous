import Foundation

enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

struct APIEndpoint: Sendable {
    let path: String
    let method: HTTPMethod
    let queryItems: [URLQueryItem]
    let body: Data?
    let bearerToken: String?
    let extraHeaders: [String: String]
    let contentType: String?

    init(
        path: String,
        method: HTTPMethod = .get,
        queryItems: [URLQueryItem] = [],
        body: Data? = nil,
        bearerToken: String? = nil,
        extraHeaders: [String: String] = [:],
        contentType: String? = nil
    ) {
        self.path = path
        self.method = method
        self.queryItems = queryItems
        self.body = body
        self.bearerToken = bearerToken
        self.extraHeaders = extraHeaders
        self.contentType = contentType
    }

    static let health = APIEndpoint(path: "/health")
    static let ready = APIEndpoint(path: "/ready")
    static let version = APIEndpoint(path: "/api/v1/version")
    static let ping = APIEndpoint(path: "/api/v1/ping")
    static let time = APIEndpoint(path: "/api/v1/time")

    func url(relativeTo baseURL: URL) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
        components.path = normalizedPath
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        return components.url
    }
}

struct APIEnvelope<T: Decodable & Sendable>: Decodable, Sendable {
    let code: Int
    let data: T
    let requestId: String?
}

struct APIErrorPayload: Decodable, Sendable {
    let code: Int?
    let message: String?
    let requestId: String?
}

struct APIResponse<T: Sendable>: Sendable {
    let value: T
    let statusCode: Int
    let requestID: String?
    let latencyMs: Int
}

enum APIError: Error, LocalizedError, Equatable, Sendable {
    case invalidURL
    case transport(String)
    case timeout
    case offline
    case tlsError(String)
    case httpStatus(statusCode: Int, code: Int?, message: String?, requestID: String?)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "无效的服务器地址"
        case .transport(let detail):
            return "网络传输异常：\(detail)"
        case .timeout:
            return "请求超时，请检查服务器或网络状态"
        case .offline:
            return "当前设备无网络连接"
        case .tlsError(let detail):
            return "TLS 安全校验失败：\(detail)"
        case .httpStatus(let statusCode, _, let message, _):
            if let message, !message.isEmpty {
                return "服务器返回 HTTP \(statusCode)：\(message)"
            }
            return "服务器返回 HTTP \(statusCode)"
        case .decoding(let detail):
            return "响应解析失败：\(detail)"
        }
    }

    var statusCode: Int? {
        if case .httpStatus(let statusCode, _, _, _) = self {
            return statusCode
        }
        return nil
    }

    var requestID: String? {
        if case .httpStatus(_, _, _, let requestID) = self {
            return requestID
        }
        return nil
    }
}

protocol URLSessionDataTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: URLSessionDataTransport {}

final class APIClient: @unchecked Sendable {
    private let configuration: APIConfiguration
    private let transport: URLSessionDataTransport
    private let decoder: JSONDecoder
    var unauthorizedTokenRefresher: (@Sendable () async throws -> String)?

    init(
        configuration: APIConfiguration,
        transport: URLSessionDataTransport? = nil
    ) {
        self.configuration = configuration
        if let transport {
            self.transport = transport
        } else {
            let sessionConfig = URLSessionConfiguration.ephemeral
            sessionConfig.timeoutIntervalForRequest = configuration.requestTimeout
            sessionConfig.timeoutIntervalForResource = max(configuration.requestTimeout, 60.0)
            sessionConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
            if configuration.environment == .local {
                sessionConfig.connectionProxyDictionary = [:]
            }
            self.transport = URLSession(configuration: sessionConfig)
        }
        let decoder = JSONDecoder()
        self.decoder = decoder
    }

    func sendRaw(_ endpoint: APIEndpoint) async throws -> APIResponse<Data> {
        let (data, httpResponse, latencyMs) = try await performRequest(endpoint)
        return APIResponse(
            value: data,
            statusCode: httpResponse.statusCode,
            requestID: httpResponse.value(forHTTPHeaderField: "X-Request-Id"),
            latencyMs: latencyMs
        )
    }

    func send<T: Decodable & Sendable>(
        _ endpoint: APIEndpoint,
        as type: T.Type
    ) async throws -> APIResponse<T> {
        let (data, httpResponse, latencyMs) = try await performRequest(endpoint)
        let headerRequestID = httpResponse.value(forHTTPHeaderField: "X-Request-Id")
        do {
            let decoded = try decoder.decode(T.self, from: data)
            return APIResponse(
                value: decoded,
                statusCode: httpResponse.statusCode,
                requestID: headerRequestID,
                latencyMs: latencyMs
            )
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
    }

    private func performRequest(_ endpoint: APIEndpoint, allowAuthRetry: Bool = true) async throws -> (Data, HTTPURLResponse, Int) {
        guard let url = endpoint.url(relativeTo: configuration.baseURL) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        let effectiveTimeout = endpoint.path.hasPrefix("/api/v1/photos/")
            ? max(configuration.requestTimeout, 60.0)
            : configuration.requestTimeout
        request.timeoutInterval = effectiveTimeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("iOS", forHTTPHeaderField: "X-Client-Platform")
        request.setValue(configuration.appVersion, forHTTPHeaderField: "X-Client-Version")
        request.setValue(UUID().uuidString.lowercased(), forHTTPHeaderField: "X-Request-Id")
        if let body = endpoint.body {
            request.httpBody = body
            request.setValue(endpoint.contentType ?? "application/json", forHTTPHeaderField: "Content-Type")
        }
        if let bearerToken = endpoint.bearerToken, !bearerToken.isEmpty {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        for (k, v) in endpoint.extraHeaders {
            request.setValue(v, forHTTPHeaderField: k)
        }

        let start = Date()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let urlError as URLError {
            throw mapURLError(urlError)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
        let latencyMs = max(1, Int(Date().timeIntervalSince(start) * 1000.0))

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.transport("非 HTTP 响应")
        }

        let headerRequestID = httpResponse.value(forHTTPHeaderField: "X-Request-Id")
        if httpResponse.statusCode == 401,
           allowAuthRetry,
           endpoint.bearerToken != nil,
           let refresher = unauthorizedTokenRefresher {
            let freshToken = try await refresher()
            let retriedEndpoint = APIEndpoint(
                path: endpoint.path,
                method: endpoint.method,
                queryItems: endpoint.queryItems,
                body: endpoint.body,
                bearerToken: freshToken,
                extraHeaders: endpoint.extraHeaders,
                contentType: endpoint.contentType
            )
            return try await performRequest(retriedEndpoint, allowAuthRetry: false)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            let errorPayload = try? decoder.decode(APIErrorPayload.self, from: data)
            throw APIError.httpStatus(
                statusCode: httpResponse.statusCode,
                code: errorPayload?.code,
                message: errorPayload?.message,
                requestID: errorPayload?.requestId ?? headerRequestID
            )
        }
        return (data, httpResponse, latencyMs)
    }

    private func mapURLError(_ error: URLError) -> APIError {
        switch error.code {
        case .timedOut:
            return .timeout
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return .offline
        case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected:
            return .tlsError(error.localizedDescription)
        default:
            return .transport(error.localizedDescription)
        }
    }
}
