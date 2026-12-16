import CryptoKit
import XCTest
@testable import Luminous

private final class InMemoryCredentialStore: IdentityCredentialStore, @unchecked Sendable {
    private var storage: [String: Data] = [:]

    func saveData(_ data: Data, forKey key: String) throws {
        storage[key] = data
    }

    func loadData(forKey key: String) -> Data? {
        storage[key]
    }

    func delete(forKey key: String) {
        storage.removeValue(forKey: key)
    }
}

private struct Phase3MockTransport: URLSessionDataTransport {
    let handler: @Sendable (URLRequest) throws -> (Data, URLResponse)

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try handler(request)
    }
}

final class Phase3AuthPairingTests: XCTestCase {
    func testDeviceIdentityGeneratesP256SPKIAndValidSignature() throws {
        let store = InMemoryCredentialStore()
        let identity = DeviceIdentityService(store: store)

        let spki1 = try identity.publicKeySPKIBase64()
        let spki2 = try identity.publicKeySPKIBase64()
        XCTAssertEqual(spki1, spki2)

        let spkiData = try XCTUnwrap(Data(base64Encoded: spki1))
        let pubKey = try P256.Signing.PublicKey(derRepresentation: spkiData)

        let nonce = "test-nonce-xyz"
        let sigB64 = try identity.signNonce(nonce)
        let sigData = try XCTUnwrap(Data(base64Encoded: sigB64))
        let signature = try P256.Signing.ECDSASignature(derRepresentation: sigData)
        XCTAssertTrue(pubKey.isValidSignature(signature, for: Data(nonce.utf8)))
    }

    func testAuthRegisterRefreshAndPairingInviteJoinDissolve() async throws {
        let store = InMemoryCredentialStore()
        let identity = DeviceIdentityService(store: store)

        let transport = Phase3MockTransport { request in
            let path = request.url?.path ?? ""
            let json: String
            switch path {
            case "/api/v1/auth/register":
                json = #"{"code":0,"data":{"userId":"u1","deviceId":"d1","accessToken":"tok1","refreshToken":"ref1","expiresAt":"2026-12-16T15:00:00Z"},"requestId":"r1"}"#
            case "/api/v1/auth/refresh":
                json = #"{"code":0,"data":{"userId":"u1","deviceId":"d1","accessToken":"tok2","refreshToken":"ref2","expiresAt":"2026-12-16T15:15:00Z"},"requestId":"r2"}"#
            case "/api/v1/pairing/invite":
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok2")
                json = #"{"code":0,"data":{"pairingId":"p1","status":"pending","inviteCode":"ABCD2345","qrPayload":"luminous://pair?code=ABCD2345","partnerUserId":null,"expiresAt":"2026-12-17T15:00:00Z","pairedAt":null},"requestId":"r3"}"#
            case "/api/v1/pairing/join":
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok2")
                json = #"{"code":0,"data":{"pairingId":"p1","status":"active","inviteCode":"ABCD2345","qrPayload":"luminous://pair?code=ABCD2345","partnerUserId":"u2","expiresAt":"2026-12-17T15:00:00Z","pairedAt":"2026-12-16T15:01:00Z"},"requestId":"r4"}"#
            case "/api/v1/pairing/dissolve":
                json = #"{"code":0,"data":{"pairingId":"p1","status":"dissolved","inviteCode":"ABCD2345","qrPayload":"luminous://pair?code=ABCD2345","partnerUserId":"u2","expiresAt":"2026-12-17T15:00:00Z","pairedAt":"2026-12-16T15:01:00Z"},"requestId":"r5"}"#
            default:
                json = "{}"
            }
            let res = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["X-Request-Id": "r1"])!
            return (json.data(using: .utf8)!, res)
        }

        let client = APIClient(
            configuration: APIConfiguration(environment: .staging, requestTimeout: 10, appVersion: "1.0.0"),
            transport: transport
        )
        let authService = AuthService(client: client, identity: identity)
        let pairingService = PairingService(client: client, identity: identity)

        let s1 = try await authService.registerAnonymous(deviceName: "iPhone")
        XCTAssertEqual(s1.accessToken, "tok1")

        let s2 = try await authService.refreshSession()
        XCTAssertEqual(s2.accessToken, "tok2")
        XCTAssertEqual(s2.refreshToken, "ref2")

        let inv = try await pairingService.createInvite()
        XCTAssertEqual(inv.status, "pending")
        XCTAssertEqual(PairingService.parseInviteCode(from: inv.qrPayload ?? ""), "ABCD2345")

        let joined = try await pairingService.join(inviteCodeOrQR: "luminous://pair?code=abcd2345")
        XCTAssertEqual(joined.status, "active")
        XCTAssertEqual(joined.partnerUserId, "u2")

        let dissolved = try await pairingService.dissolve()
        XCTAssertEqual(dissolved.status, "dissolved")
    }
}
