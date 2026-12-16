import XCTest
@testable import Luminous

private final class ExtendedPlayMemStore: IdentityCredentialStore, @unchecked Sendable {
    private var storage: [String: Data] = [:]
    func saveData(_ data: Data, forKey key: String) throws { storage[key] = data }
    func loadData(forKey key: String) -> Data? { storage[key] }
    func delete(forKey key: String) { storage.removeValue(forKey: key) }
}

private struct Phase7MockTransport: URLSessionDataTransport {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let path = request.url?.path ?? ""
        let json: String
        switch path {
        case "/api/v1/play/film-exchanges":
            json = #"{"code":0,"data":{"exchangeId":"ex1","pairingId":"p1","initiatorUserId":"u1","recipientUserId":"u2","initiatorPhotoId":"ph1","recipientPhotoId":null,"filmStockId":"polaroid_600","status":"pending","expiresAt":"2026-12-17T16:00:00Z"},"requestId":"r1"}"#
        case "/api/v1/play/film-exchanges/ex1/accept":
            json = #"{"code":0,"data":{"exchangeId":"ex1","pairingId":"p1","initiatorUserId":"u1","recipientUserId":"u2","initiatorPhotoId":"ph1","recipientPhotoId":"ph2","filmStockId":"polaroid_600","status":"accepted","expiresAt":"2026-12-17T16:00:00Z"},"requestId":"r2"}"#
        case "/api/v1/play/same-moments":
            json = #"{"code":0,"data":{"momentId":"m1","pairingId":"p1","promptTitle":"此刻的窗外","status":"open","expiresAt":"2026-12-16T16:15:00Z"},"requestId":"r3"}"#
        case "/api/v1/play/same-moments/m1/respond":
            json = #"{"code":0,"data":{"momentId":"m1","pairingId":"p1","promptTitle":"此刻的窗外","status":"matched","expiresAt":"2026-12-16T16:15:00Z"},"requestId":"r4"}"#
        case "/api/v1/play/paper-boxes":
            json = #"{"code":0,"data":{"boxId":"b1","pairingId":"p1","paperId":"polaroid_sx70","totalCount":8,"remainingCount":8},"requestId":"r5"}"#
        case "/api/v1/play/paper-boxes/b1/draw":
            json = #"{"code":0,"data":{"boxId":"b1","pairingId":"p1","paperId":"polaroid_sx70","totalCount":8,"remainingCount":7},"requestId":"r6"}"#
        case "/api/v1/play/delayed-letters":
            json = request.httpMethod == "POST"
                ? #"{"code":0,"data":{"letterId":"dl1","senderUserId":"u1","recipientUserId":"u2","status":"sealed","body":"明年此时再看。","photoId":"ph1","deliverAt":"2026-12-23T16:00:00Z"},"requestId":"r7"}"#
                : #"{"code":0,"data":[{"letterId":"dl1","senderUserId":"u1","recipientUserId":"u2","status":"sealed","body":null,"photoId":"ph1","deliverAt":"2026-12-23T16:00:00Z"}],"requestId":"r8"}"#
        default:
            json = "{}"
        }
        return (json.data(using: .utf8)!, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

final class Phase7ExtendedPlayTests: XCTestCase {
    func testExtendedPlayFlowsEndToEnd() async throws {
        let store = ExtendedPlayMemStore()
        let identity = DeviceIdentityService(store: store)
        try identity.saveSession(StoredAuthSession(
            userId: "u1",
            deviceId: "d1",
            accessToken: "tok-play",
            refreshToken: "ref-play",
            expiresAt: "2026-12-16T18:00:00Z"
        ))

        let client = APIClient(configuration: APIConfiguration(environment: .staging), transport: Phase7MockTransport())
        let service = ExtendedPlayService(client: client, identity: identity)

        let ex = try await service.createFilmExchange(filmStockId: "polaroid_600", photoId: "ph1")
        XCTAssertEqual(ex.status, "pending")
        let accepted = try await service.acceptFilmExchange(exchangeId: ex.exchangeId, photoId: "ph2")
        XCTAssertEqual(accepted.status, "accepted")
        XCTAssertEqual(accepted.recipientPhotoId, "ph2")

        let moment = try await service.createSameMoment(promptTitle: "此刻的窗外", windowSeconds: 900)
        XCTAssertEqual(moment.status, "open")
        let matched = try await service.respondSameMoment(momentId: moment.momentId)
        XCTAssertEqual(matched.status, "matched")

        let box = try await service.createPaperBox(paperId: "polaroid_sx70", totalCount: 8)
        XCTAssertEqual(box.remainingCount, 8)
        let drawn = try await service.drawPaperBox(boxId: box.boxId)
        XCTAssertEqual(drawn.remainingCount, 7)

        let sent = try await service.sendDelayedLetter(body: "明年此时再看。", photoId: "ph1", deliverAt: "2026-12-23T16:00:00Z")
        XCTAssertEqual(sent.status, "sealed")
        let listed = try await service.listDelayedLetters()
        XCTAssertEqual(listed.count, 1)
        XCTAssertNil(listed[0].body)
    }
}
