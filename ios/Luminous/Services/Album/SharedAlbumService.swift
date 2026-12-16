import Foundation

struct SharedArtworkPayload: Decodable, Sendable, Equatable {
    let artworkId: String
    let pairingId: String
    let sessionId: String
    let title: String
    let captureFormat: String
    let filmStockId: String
    let chromaHex: String
    let leftPhotoId: String?
    let rightPhotoId: String?
    let artworkDate: String
    let createdAt: String
    let updatedAt: String
}

struct AlbumSyncPagePayload: Decodable, Sendable, Equatable {
    let items: [SharedArtworkPayload]
    let hasMore: Bool
    let nextCursor: String?
}

struct PhotoLetterPayload: Decodable, Sendable, Equatable {
    let letterId: String
    let artworkId: String
    let senderUserId: String
    let body: String
    let replyPhotoId: String?
    let createdAt: String
}

struct PushTokenStatusPayload: Decodable, Sendable, Equatable {
    let deviceId: String?
    let platform: String?
    let provider: String?
    let environment: String?
    let enabled: Bool
}

final class SharedAlbumService: @unchecked Sendable {
    private let client: APIClient
    private let identity: DeviceIdentityService

    init(client: APIClient, identity: DeviceIdentityService = DeviceIdentityService()) {
        self.client = client
        self.identity = identity
    }

    func upsertArtwork(
        sessionId: String,
        title: String,
        captureFormat: String = "single",
        filmStockId: String = "",
        chromaHex: String = "",
        leftPhotoId: String? = nil,
        rightPhotoId: String? = nil,
        artworkDate: String
    ) async throws -> SharedArtworkPayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = [
            "sessionId": sessionId,
            "title": title,
            "captureFormat": captureFormat,
            "filmStockId": filmStockId,
            "chromaHex": chromaHex,
            "artworkDate": artworkDate
        ]
        if let leftPhotoId { dict["leftPhotoId"] = leftPhotoId }
        if let rightPhotoId { dict["rightPhotoId"] = rightPhotoId }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/album/artworks", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SharedArtworkPayload>.self).value.data
    }

    func syncArtworks(since: String? = nil, limit: Int = 50) async throws -> AlbumSyncPagePayload {
        let token = try requireAccessToken()
        var items = [URLQueryItem(name: "limit", value: String(limit))]
        if let since, !since.isEmpty {
            items.append(URLQueryItem(name: "since", value: since))
        }
        let endpoint = APIEndpoint(path: "/api/v1/album/sync", method: .get, queryItems: items, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<AlbumSyncPagePayload>.self).value.data
    }

    func sendPhotoLetter(artworkId: String, body: String, replyPhotoId: String? = nil) async throws -> PhotoLetterPayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = ["body": body]
        if let replyPhotoId { dict["replyPhotoId"] = replyPhotoId }
        let payload = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/album/artworks/\(artworkId)/letters", method: .post, body: payload, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<PhotoLetterPayload>.self).value.data
    }

    func listPhotoLetters(artworkId: String) async throws -> [PhotoLetterPayload] {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/album/artworks/\(artworkId)/letters", method: .get, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<[PhotoLetterPayload]>.self).value.data
    }

    func registerAPNsToken(_ pushToken: String, environment: String = "sandbox") async throws -> PushTokenStatusPayload {
        let token = try requireAccessToken()
        let body = try JSONSerialization.data(withJSONObject: [
            "platform": "ios",
            "provider": "apns",
            "pushToken": pushToken,
            "environment": environment
        ])
        let endpoint = APIEndpoint(path: "/api/v1/push/register-token", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<PushTokenStatusPayload>.self).value.data
    }

    func disablePushToken() async throws -> PushTokenStatusPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/push/token", method: .delete, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<PushTokenStatusPayload>.self).value.data
    }

    private func requireAccessToken() throws -> String {
        guard let token = identity.loadSession()?.accessToken, !token.isEmpty else {
            throw APIError.httpStatus(statusCode: 401, code: 10401, message: "not_authenticated", requestID: nil)
        }
        return token
    }
}
