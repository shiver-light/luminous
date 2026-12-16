import CryptoKit
import XCTest
@testable import Luminous

private final class PhotoSyncMemStore: IdentityCredentialStore, @unchecked Sendable {
    private var storage: [String: Data] = [:]
    func saveData(_ data: Data, forKey key: String) throws { storage[key] = data }
    func loadData(forKey key: String) -> Data? { storage[key] }
    func delete(forKey key: String) { storage.removeValue(forKey: key) }
}

private final class Phase5MockTransport: URLSessionDataTransport, @unchecked Sendable {
    var uploadedCiphertext = Data()
    var uploadedSHA = ""
    var uploadedNonce = ""

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let path = request.url?.path ?? ""
        if path == "/api/v1/photos/upload-ticket" {
            let json = #"{"code":0,"data":{"ticketId":"t1","sessionId":"s1","storageKey":"sessions/s1/p1.enc","maxBytes":26214400,"uploadPath":"/api/v1/photos/upload/t1","expiresAt":"2026-12-16T18:00:00Z"},"requestId":"r1"}"#
            return (json.data(using: .utf8)!, HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!)
        }
        if path == "/api/v1/photos/upload/t1" {
            uploadedCiphertext = request.httpBody ?? Data()
            uploadedSHA = request.value(forHTTPHeaderField: "X-Content-SHA256") ?? ""
            uploadedNonce = request.value(forHTTPHeaderField: "X-Encryption-Nonce") ?? ""
            let json = """
            {"code":0,"data":{"photoId":"p1","sessionId":"s1","pairingId":"pair1","uploaderUserId":"u1","sizeBytes":\(uploadedCiphertext.count),"contentSha256":"\(uploadedSHA)","encryptionAlg":"AES-256-GCM","encryptionNonce":"\(uploadedNonce)","halfFrameSlot":"left","status":"revealed","downloadAllowed":true,"revealAt":"2026-12-16T16:00:00Z","expiresAt":"2027-01-15T16:00:00Z","createdAt":"2026-12-16T16:00:00Z"},"requestId":"r2"}
            """
            return (json.data(using: .utf8)!, HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!)
        }
        if path == "/api/v1/photos/p1/download" {
            return (uploadedCiphertext, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        return (Data(), HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!)
    }
}

final class Phase5PhotoSyncTests: XCTestCase {
    func testEncryptedUploadAndDownloadRoundTrip() async throws {
        let store = PhotoSyncMemStore()
        let identity = DeviceIdentityService(store: store)
        try identity.saveSession(StoredAuthSession(
            userId: "u1",
            deviceId: "d1",
            accessToken: "tok-photo",
            refreshToken: "ref-photo",
            expiresAt: "2026-12-16T18:00:00Z"
        ))

        let transport = Phase5MockTransport()
        let client = APIClient(configuration: APIConfiguration(environment: .staging), transport: transport)
        let service = PhotoSyncService(client: client, identity: identity)

        let key = SymmetricKey(size: .bits256)
        let original = Data("polaroid-encrypted-bytes-12345".utf8)

        let uploaded = try await service.uploadEncryptedPhoto(
            sessionId: "s1",
            plaintext: original,
            encryptionKey: key,
            idempotencyKey: "idem-1",
            halfFrameSlot: "left"
        )
        XCTAssertEqual(uploaded.photoId, "p1")
        XCTAssertEqual(uploaded.halfFrameSlot, "left")
        XCTAssertNotEqual(transport.uploadedCiphertext, original)

        let decrypted = try await service.downloadAndDecryptPhoto(photo: uploaded, encryptionKey: key)
        XCTAssertEqual(decrypted, original)
    }
}
