import XCTest
@testable import Luminous

private struct MockURLTransport: URLSessionDataTransport {
    let handler: @Sendable (URLRequest) throws -> (Data, URLResponse)

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try handler(request)
    }
}

final class ServerNetworkTests: XCTestCase {
    func testEnvironmentBaseURLs() {
        XCTAssertEqual(APIEnvironment.local.baseURL.absoluteString, "http://127.0.0.1:8080")
        XCTAssertEqual(APIEnvironment.staging.baseURL.absoluteString, "https://dev-api.shiverlight.date")
        XCTAssertEqual(APIEnvironment.production.baseURL.absoluteString, "https://api.shiverlight.date")
    }

    func testAPIClientDecodesPingEnvelopeAndSendsHeaders() async throws {
        let json = """
        {
          "code": 0,
          "data": {
            "message": "pong",
            "serverTime": "2026-12-15T12:00:00Z"
          },
          "requestId": "srv-req-1"
        }
        """.data(using: .utf8)!

        let transport = MockURLTransport { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client-Platform"), "iOS")
            XCTAssertNotNil(request.value(forHTTPHeaderField: "X-Request-Id"))
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["X-Request-Id": "srv-req-1"]
            )!
            return (json, response)
        }

        let config = APIConfiguration(environment: .staging, requestTimeout: 10, appVersion: "1.0.0")
        let client = APIClient(configuration: config, transport: transport)
        let res = try await client.send(.ping, as: APIEnvelope<PingPayload>.self)

        XCTAssertEqual(res.statusCode, 200)
        XCTAssertEqual(res.value.data.message, "pong")
        XCTAssertEqual(res.requestID, "srv-req-1")
    }

    func testAPIClientMapsHTTPErrorAndTimeout() async {
        let errorJSON = """
        {"code": 10503, "message": "not_ready", "requestId": "err-req-9"}
        """.data(using: .utf8)!

        let httpTransport = MockURLTransport { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 503,
                httpVersion: nil,
                headerFields: ["X-Request-Id": "err-req-9"]
            )!
            return (errorJSON, response)
        }

        let config = APIConfiguration(environment: .local, requestTimeout: 10, appVersion: "1.0.0")
        let httpClient = APIClient(configuration: config, transport: httpTransport)
        do {
            _ = try await httpClient.send(.ready, as: ReadyStatusResponse.self)
            XCTFail("Expected HTTP 503 error")
        } catch let error as APIError {
            XCTAssertEqual(error.statusCode, 503)
            XCTAssertEqual(error.requestID, "err-req-9")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let timeoutTransport = MockURLTransport { _ in
            throw URLError(.timedOut)
        }
        let timeoutClient = APIClient(configuration: config, transport: timeoutTransport)
        do {
            _ = try await timeoutClient.send(.ping, as: APIEnvelope<PingPayload>.self)
            XCTFail("Expected timeout error")
        } catch let error as APIError {
            XCTAssertEqual(error, .timeout)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testServerHealthServiceAggregatesReachabilityAndReadiness() async {
        let transport = MockURLTransport { request in
            let path = request.url?.path ?? ""
            let body: String
            switch path {
            case "/api/v1/ping":
                body = #"{"code":0,"data":{"message":"pong","serverTime":"2026-12-15T12:00:00Z"},"requestId":"r1"}"#
            case "/api/v1/version":
                body = #"{"code":0,"data":{"service":"luminous","version":"0.1.0","apiVersion":"v1","serverTime":"2026-12-15T12:00:00Z"},"requestId":"r2"}"#
            case "/ready":
                body = #"{"status":"ready"}"#
            default:
                body = "{}"
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["X-Request-Id": "r1"])!
            return (body.data(using: .utf8)!, response)
        }

        let service = ServerHealthService(
            configuration: APIConfiguration(environment: .staging, requestTimeout: 10, appVersion: "1.0.0"),
            transport: transport
        )
        let report = await service.testConnection()
        XCTAssertTrue(report.isReachable)
        XCTAssertTrue(report.isDatabaseReady)
        XCTAssertEqual(report.serviceVersion, "0.1.0")
        XCTAssertNil(report.errorMessage)
    }
}
