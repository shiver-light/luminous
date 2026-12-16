import XCTest
@testable import Luminous

private final class SessionMemoryStore: IdentityCredentialStore, @unchecked Sendable {
    private var storage: [String: Data] = [:]
    func saveData(_ data: Data, forKey key: String) throws { storage[key] = data }
    func loadData(forKey key: String) -> Data? { storage[key] }
    func delete(forKey key: String) { storage.removeValue(forKey: key) }
}

private struct Phase4MockTransport: URLSessionDataTransport {
    let handler: @Sendable (URLRequest) throws -> (Data, URLResponse)
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try handler(request)
    }
}

final class Phase4SharedSessionTests: XCTestCase {
    func testSharedSessionLifecycleCreateJoinShoot() async throws {
        let store = SessionMemoryStore()
        let identity = DeviceIdentityService(store: store)
        try identity.saveSession(StoredAuthSession(
            userId: "u1",
            deviceId: "d1",
            accessToken: "tok-session",
            refreshToken: "ref-session",
            expiresAt: "2026-12-16T18:00:00Z"
        ))

        let transport = Phase4MockTransport { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok-session")
            let path = request.url?.path ?? ""
            let body: String
            switch path {
            case "/api/v1/sessions":
                body = #"{"code":0,"data":{"sessionId":"s1","pairingId":"p1","sessionDate":"2026-12-16","initiatorUserId":"u1","initiatorTimezone":"Asia/Shanghai","partnerTimezone":null,"sharedSeed":987654321,"promptId":"poetry_001","promptTitle":"风的形状","promptType":"poetry","captureFormat":"halfFrame","status":"waiting_partner","userAShotAt":null,"userBShotAt":null,"expiresAt":"2026-12-18T12:00:00Z","completedAt":null},"requestId":"r1"}"#
            case "/api/v1/sessions/s1/join":
                body = #"{"code":0,"data":{"sessionId":"s1","pairingId":"p1","sessionDate":"2026-12-16","initiatorUserId":"u1","initiatorTimezone":"Asia/Shanghai","partnerTimezone":"America/New_York","sharedSeed":987654321,"promptId":"poetry_001","promptTitle":"风的形状","promptType":"poetry","captureFormat":"halfFrame","status":"ready","userAShotAt":null,"userBShotAt":null,"expiresAt":"2026-12-18T12:00:00Z","completedAt":null},"requestId":"r2"}"#
            case "/api/v1/sessions/s1/shoot":
                body = #"{"code":0,"data":{"sessionId":"s1","pairingId":"p1","sessionDate":"2026-12-16","initiatorUserId":"u1","initiatorTimezone":"Asia/Shanghai","partnerTimezone":"America/New_York","sharedSeed":987654321,"promptId":"poetry_001","promptTitle":"风的形状","promptType":"poetry","captureFormat":"halfFrame","status":"completed","userAShotAt":"2026-12-16T12:01:00Z","userBShotAt":"2026-12-16T12:02:00Z","expiresAt":"2026-12-18T12:00:00Z","completedAt":"2026-12-16T12:02:00Z"},"requestId":"r3"}"#
            default:
                body = #"{"code":0,"data":null,"requestId":"r0"}"#
            }
            let res = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["X-Request-Id": "r1"])!
            return (body.data(using: .utf8)!, res)
        }

        let client = APIClient(configuration: APIConfiguration(environment: .staging), transport: transport)
        let service = SharedSessionService(client: client, identity: identity)

        let created = try await service.createSession(
            sessionDate: "2026-12-16",
            timezone: "Asia/Shanghai",
            promptId: "poetry_001",
            promptTitle: "风的形状",
            promptType: "poetry",
            captureFormat: "halfFrame"
        )
        XCTAssertEqual(created.status, "waiting_partner")
        XCTAssertEqual(created.sharedSeed, 987654321)

        let joined = try await service.joinSession(sessionId: "s1", timezone: "America/New_York")
        XCTAssertEqual(joined.status, "ready")
        XCTAssertEqual(joined.partnerTimezone, "America/New_York")

        let completed = try await service.recordShot(sessionId: "s1", localDate: "2026-12-16")
        XCTAssertEqual(completed.status, "completed")
    }
}
