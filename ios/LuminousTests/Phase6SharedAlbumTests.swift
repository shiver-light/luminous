import XCTest
@testable import Luminous

private final class AlbumMemStore: IdentityCredentialStore, @unchecked Sendable {
    private var storage: [String: Data] = [:]
    func saveData(_ data: Data, forKey key: String) throws { storage[key] = data }
    func loadData(forKey key: String) -> Data? { storage[key] }
    func delete(forKey key: String) { storage.removeValue(forKey: key) }
}

private struct Phase6MockTransport: URLSessionDataTransport {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let path = request.url?.path ?? ""
        let json: String
        switch path {
        case "/api/v1/push/register-token":
            json = #"{"code":0,"data":{"deviceId":"d1","platform":"ios","provider":"apns","environment":"sandbox","enabled":true},"requestId":"r1"}"#
        case "/api/v1/album/artworks":
            json = ##"{"code":0,"data":{"artworkId":"a1","pairingId":"p1","sessionId":"s1","title":"距离","captureFormat":"halfFrame","filmStockId":"polaroid_600","chromaHex":"#344B41","leftPhotoId":"ph1","rightPhotoId":"ph2","artworkDate":"2026-12-16","createdAt":"2026-12-16T16:00:00Z","updatedAt":"2026-12-16T16:00:00Z"},"requestId":"r2"}"##
        case "/api/v1/album/sync":
            json = ##"{"code":0,"data":{"items":[{"artworkId":"a1","pairingId":"p1","sessionId":"s1","title":"距离","captureFormat":"halfFrame","filmStockId":"polaroid_600","chromaHex":"#344B41","leftPhotoId":"ph1","rightPhotoId":"ph2","artworkDate":"2026-12-16","createdAt":"2026-12-16T16:00:00Z","updatedAt":"2026-12-16T16:00:00Z"}],"hasMore":false,"nextCursor":"2026-12-16T16:00:00Z"},"requestId":"r3"}"##
        case "/api/v1/album/artworks/a1/letters":
            json = request.httpMethod == "POST"
                ? #"{"code":0,"data":{"letterId":"l1","artworkId":"a1","senderUserId":"u1","body":"这一天的风很轻。","replyPhotoId":null,"createdAt":"2026-12-16T16:05:00Z"},"requestId":"r4"}"#
                : #"{"code":0,"data":[{"letterId":"l1","artworkId":"a1","senderUserId":"u1","body":"这一天的风很轻。","replyPhotoId":null,"createdAt":"2026-12-16T16:05:00Z"}],"requestId":"r5"}"#
        case "/api/v1/push/token":
            json = #"{"code":0,"data":{"deviceId":null,"platform":null,"provider":null,"environment":null,"enabled":false},"requestId":"r6"}"#
        default:
            json = "{}"
        }
        return (json.data(using: .utf8)!, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

final class Phase6SharedAlbumTests: XCTestCase {
    func testAlbumSyncLettersAndPushTokenLifecycle() async throws {
        let store = AlbumMemStore()
        let identity = DeviceIdentityService(store: store)
        try identity.saveSession(StoredAuthSession(
            userId: "u1",
            deviceId: "d1",
            accessToken: "tok-album",
            refreshToken: "ref-album",
            expiresAt: "2026-12-16T18:00:00Z"
        ))

        let client = APIClient(configuration: APIConfiguration(environment: .staging), transport: Phase6MockTransport())
        let service = SharedAlbumService(client: client, identity: identity)

        let pushReg = try await service.registerAPNsToken("apns-hex-token")
        XCTAssertTrue(pushReg.enabled)

        let art = try await service.upsertArtwork(
            sessionId: "s1",
            title: "距离",
            captureFormat: "halfFrame",
            filmStockId: "polaroid_600",
            chromaHex: "#344B41",
            artworkDate: "2026-12-16"
        )
        XCTAssertEqual(art.artworkId, "a1")

        let page = try await service.syncArtworks()
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.nextCursor, "2026-12-16T16:00:00Z")

        let letter = try await service.sendPhotoLetter(artworkId: "a1", body: "这一天的风很轻。")
        XCTAssertEqual(letter.letterId, "l1")

        let letters = try await service.listPhotoLetters(artworkId: "a1")
        XCTAssertEqual(letters.count, 1)

        let disabled = try await service.disablePushToken()
        XCTAssertFalse(disabled.enabled)
    }
}
