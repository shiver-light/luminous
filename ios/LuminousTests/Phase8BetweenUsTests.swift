import CryptoKit
import XCTest
@testable import Luminous

private final class BetweenUsMemStore: IdentityCredentialStore, @unchecked Sendable {
    private var storage: [String: Data] = [:]
    func saveData(_ data: Data, forKey key: String) throws { storage[key] = data }
    func loadData(forKey key: String) -> Data? { storage[key] }
    func delete(forKey key: String) { storage.removeValue(forKey: key) }
}

private final class SingleFlightMockTransport: URLSessionDataTransport, @unchecked Sendable {
    private let lock = NSLock()
    var refreshCallCount = 0
    var failOffline = false

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        if failOffline {
            throw URLError(.notConnectedToInternet)
        }
        let path = request.url?.path ?? ""
        if path == "/api/v1/auth/refresh" {
            lock.lock()
            refreshCallCount += 1
            lock.unlock()
            try? await Task.sleep(nanoseconds: 50_000_000)
            let json = #"{"code":0,"data":{"userId":"u1","deviceId":"d1","accessToken":"tok-new","refreshToken":"ref-new","expiresAt":"2099-01-01T00:00:00Z"},"requestId":"r1"}"#
            return (json.data(using: .utf8)!, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let json = "{}"
        return (json.data(using: .utf8)!, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

final class Phase8BetweenUsTests: XCTestCase {
    func testIdentityManagerSingleFlightRefreshAndOfflinePreservation() async throws {
        let store = BetweenUsMemStore()
        let identityStore = DeviceIdentityService(store: store)
        try identityStore.saveSession(StoredAuthSession(
            userId: "u1",
            deviceId: "d1",
            accessToken: "tok-expired",
            refreshToken: "ref-1",
            expiresAt: "2020-01-01T00:00:00Z"
        ))

        let transport = SingleFlightMockTransport()
        let client = APIClient(configuration: APIConfiguration(environment: .staging), transport: transport)
        let manager = IdentityManager(client: client, identityStore: identityStore)

        async let t1 = manager.validAccessToken()
        async let t2 = manager.validAccessToken()
        let (a, b) = try await (t1, t2)
        XCTAssertEqual(a, "tok-new")
        XCTAssertEqual(b, "tok-new")
        XCTAssertEqual(transport.refreshCallCount, 1)

        // Offline error must not clear existing session
        try identityStore.saveSession(StoredAuthSession(
            userId: "u1",
            deviceId: "d1",
            accessToken: "tok-expired",
            refreshToken: "ref-new",
            expiresAt: "2020-01-01T00:00:00Z"
        ))
        transport.failOffline = true
        do {
            _ = try await manager.refreshSingleFlight()
            XCTFail("Expected offline error")
        } catch {
            let preserved = await manager.currentSession()
            XCTAssertEqual(preserved?.userId, "u1")
        }
    }

    func testPhotoSyncQueuePersistenceAndCancel() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let queue = PhotoSyncQueue(baseDirectory: tempDir)
        let task = try await queue.enqueue(
            sessionId: "s1",
            localCaptureId: "cap-1",
            sanitizedJPEG: Data("jpeg-bytes".utf8),
            halfFrameSlot: "left",
            revealDelaySeconds: nil
        )
        XCTAssertEqual(task.state, .pending)
        XCTAssertEqual(task.halfFrameSlot, "left")

        let reloaded = PhotoSyncQueue(baseDirectory: tempDir)
        let all = await reloaded.allTasks()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].contentSha256, task.contentSha256)

        await reloaded.cancelActiveTasks()
        let cancelled = await reloaded.allTasks()
        XCTAssertEqual(cancelled[0].state, .cancelled)
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testTimeBetweenUTCIntervalFormattingAndExceptionGuard() {
        XCTAssertEqual(
            TogetherMomentArchiveSection.timeBetweenText(
                lhsISO: "2026-12-16T08:00:00Z",
                rhsISO: "2026-12-16T08:00:17Z"
            ),
            "17 seconds apart"
        )
        XCTAssertEqual(
            TogetherMomentArchiveSection.timeBetweenText(
                lhsISO: "2026-12-16T08:00:00Z",
                rhsISO: "2026-12-16T09:14:00Z"
            ),
            "1h 14m apart"
        )

        let session = SharedSessionPayload(
            sessionId: "s1",
            pairingId: "p1",
            sessionDate: "2026-12-16",
            initiatorUserId: "u1",
            initiatorTimezone: "Asia/Shanghai",
            partnerTimezone: "Asia/Tokyo",
            sharedSeed: 42,
            promptId: "p1",
            promptTitle: "此刻",
            promptType: "poetry",
            captureFormat: "halfFrame",
            status: "in_progress",
            userAShotAt: "2026-12-16T08:00:00Z",
            userBShotAt: nil,
            expiresAt: "2026-12-18T08:00:00Z",
            completedAt: nil
        )
        XCTAssertFalse(TwoHalvesRenderer.canResetDayInTimeException(dayKey: "2026-12-16", session: session, currentUserId: "u1"))
        XCTAssertTrue(TwoHalvesRenderer.canResetDayInTimeException(dayKey: "2026-12-16", session: session, currentUserId: "u2"))
    }
}
