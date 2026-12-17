import CryptoKit
import Foundation

struct UploadTicketPayload: Decodable, Sendable, Equatable {
    let ticketId: String
    let sessionId: String
    let storageKey: String
    let maxBytes: Int64
    let uploadPath: String
    let expiresAt: String
}

struct SharedPhotoPayload: Decodable, Sendable, Equatable {
    let photoId: String
    let sessionId: String
    let pairingId: String
    let uploaderUserId: String
    let sizeBytes: Int64
    let contentSha256: String
    let encryptionAlg: String
    let encryptionNonce: String
    let halfFrameSlot: String?
    let renderMeta: String?
    let status: String
    let downloadAllowed: Bool
    let revealAt: String
    let expiresAt: String
    let createdAt: String
}

struct EncryptedPhotoEnvelope: Sendable {
    let ciphertext: Data
    let nonceBase64: String
    let sha256Hex: String
}

struct PendingPhotoUploadTask: Codable, Sendable, Equatable {
    let idempotencyKey: String
    let sessionId: String
    let halfFrameSlot: String?
    let revealDelaySeconds: Int?
    var attemptCount: Int
    var status: String
}

final class PhotoSyncService: @unchecked Sendable {
    private let client: APIClient
    private let identity: DeviceIdentityService

    init(client: APIClient, identity: DeviceIdentityService = DeviceIdentityService()) {
        self.client = client
        self.identity = identity
    }

    static func encryptAESGCM(plaintext: Data, key: SymmetricKey) throws -> EncryptedPhotoEnvelope {
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else {
            throw APIError.transport("AES-GCM sealing failed")
        }
        let nonceData = Data(sealed.nonce)
        let cipherOnly = combined.dropFirst(nonceData.count)
        let digest = SHA256.hash(data: Data(cipherOnly))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return EncryptedPhotoEnvelope(
            ciphertext: Data(cipherOnly),
            nonceBase64: nonceData.base64EncodedString(),
            sha256Hex: hex
        )
    }

    static func decryptAESGCM(ciphertext: Data, nonceBase64: String, key: SymmetricKey) throws -> Data {
        guard let nonceData = Data(base64Encoded: nonceBase64) else {
            throw APIError.decoding("invalid nonce")
        }
        let nonce = try AES.GCM.Nonce(data: nonceData)
        var combined = Data()
        combined.append(nonceData)
        combined.append(ciphertext)
        let box = try AES.GCM.SealedBox(combined: combined)
        _ = nonce
        return try AES.GCM.open(box, using: key)
    }

    func issueUploadTicket(sessionId: String) async throws -> UploadTicketPayload {
        let token = try requireAccessToken()
        let body = try JSONSerialization.data(withJSONObject: ["sessionId": sessionId])
        let endpoint = APIEndpoint(path: "/api/v1/photos/upload-ticket", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<UploadTicketPayload>.self).value.data
    }

    func uploadEncryptedPhoto(
        sessionId: String,
        plaintext: Data,
        encryptionKey: SymmetricKey,
        idempotencyKey: String = UUID().uuidString.lowercased(),
        halfFrameSlot: String? = nil,
        revealDelaySeconds: Int? = nil,
        revealAt: Date? = nil,
        renderMeta: String? = nil
    ) async throws -> SharedPhotoPayload {
        let token = try requireAccessToken()
        let ticket = try await issueUploadTicket(sessionId: sessionId)
        let encrypted = try Self.encryptAESGCM(plaintext: plaintext, key: encryptionKey)

        var headers: [String: String] = [
            "X-Idempotency-Key": idempotencyKey,
            "X-Content-SHA256": encrypted.sha256Hex,
            "X-Encryption-Alg": "AES-256-GCM",
            "X-Encryption-Nonce": encrypted.nonceBase64
        ]
        if let halfFrameSlot {
            headers["X-Half-Frame-Slot"] = halfFrameSlot
        }
        if let revealAt {
            let f = ISO8601DateFormatter()
            headers["X-Reveal-At"] = f.string(from: revealAt)
        } else if let revealDelaySeconds, revealDelaySeconds > 0 {
            headers["X-Reveal-Delay-Seconds"] = String(revealDelaySeconds)
        }
        if let renderMeta, !renderMeta.isEmpty {
            headers["X-Render-Meta"] = TogetherPhotoRenderMeta.encodeASCIISafe(renderMeta)
        }

        let endpoint = APIEndpoint(
            path: ticket.uploadPath,
            method: .put,
            body: encrypted.ciphertext,
            bearerToken: token,
            extraHeaders: headers,
            contentType: "application/octet-stream"
        )
        return try await client.send(endpoint, as: APIEnvelope<SharedPhotoPayload>.self).value.data
    }

    func listSessionPhotos(sessionId: String) async throws -> [SharedPhotoPayload] {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/photos", method: .get, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<[SharedPhotoPayload]>.self).value.data
    }

    func downloadAndDecryptPhoto(photo: SharedPhotoPayload, encryptionKey: SymmetricKey) async throws -> Data {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/photos/\(photo.photoId)/download", method: .get, bearerToken: token)
        let response = try await client.sendRaw(endpoint)
        return try Self.decryptAESGCM(
            ciphertext: response.value,
            nonceBase64: photo.encryptionNonce,
            key: encryptionKey
        )
    }

    private func requireAccessToken() throws -> String {
        guard let token = identity.loadSession()?.accessToken, !token.isEmpty else {
            throw APIError.httpStatus(statusCode: 401, code: 10401, message: "not_authenticated", requestID: nil)
        }
        return token
    }
}
