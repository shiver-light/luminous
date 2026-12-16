import Foundation

struct FilmExchangePayload: Decodable, Sendable, Equatable {
    let exchangeId: String
    let pairingId: String
    let initiatorUserId: String
    let recipientUserId: String
    let initiatorPhotoId: String?
    let recipientPhotoId: String?
    let filmStockId: String
    let status: String
    let expiresAt: String
}

struct SameMomentPayload: Decodable, Sendable, Equatable {
    let momentId: String
    let pairingId: String
    let promptTitle: String
    let status: String
    let expiresAt: String
}

struct SharedPaperBoxPayload: Decodable, Sendable, Equatable {
    let boxId: String
    let pairingId: String
    let paperId: String
    let totalCount: Int
    let remainingCount: Int
}

struct DelayedLetterPayload: Decodable, Sendable, Equatable {
    let letterId: String
    let senderUserId: String
    let recipientUserId: String
    let status: String
    let body: String?
    let photoId: String?
    let deliverAt: String
}

final class ExtendedPlayService: @unchecked Sendable {
    private let client: APIClient
    private let identity: DeviceIdentityService

    init(client: APIClient, identity: DeviceIdentityService = DeviceIdentityService()) {
        self.client = client
        self.identity = identity
    }

    func createFilmExchange(filmStockId: String, photoId: String? = nil) async throws -> FilmExchangePayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = ["filmStockId": filmStockId]
        if let photoId { dict["photoId"] = photoId }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/play/film-exchanges", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<FilmExchangePayload>.self).value.data
    }

    func acceptFilmExchange(exchangeId: String, photoId: String? = nil) async throws -> FilmExchangePayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = [:]
        if let photoId { dict["photoId"] = photoId }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/play/film-exchanges/\(exchangeId)/accept", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<FilmExchangePayload>.self).value.data
    }

    func createSameMoment(promptTitle: String, windowSeconds: Int64) async throws -> SameMomentPayload {
        let token = try requireAccessToken()
        let dict: [String: Any] = ["promptTitle": promptTitle, "windowSeconds": windowSeconds]
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/play/same-moments", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SameMomentPayload>.self).value.data
    }

    func respondSameMoment(momentId: String) async throws -> SameMomentPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/play/same-moments/\(momentId)/respond", method: .post, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SameMomentPayload>.self).value.data
    }

    func createPaperBox(paperId: String, totalCount: Int) async throws -> SharedPaperBoxPayload {
        let token = try requireAccessToken()
        let dict: [String: Any] = ["paperId": paperId, "totalCount": totalCount]
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/play/paper-boxes", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SharedPaperBoxPayload>.self).value.data
    }

    func drawPaperBox(boxId: String) async throws -> SharedPaperBoxPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/play/paper-boxes/\(boxId)/draw", method: .post, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SharedPaperBoxPayload>.self).value.data
    }

    func sendDelayedLetter(body: String, photoId: String? = nil, deliverAt: String) async throws -> DelayedLetterPayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = ["body": body, "deliverAt": deliverAt]
        if let photoId { dict["photoId"] = photoId }
        let payload = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/play/delayed-letters", method: .post, body: payload, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<DelayedLetterPayload>.self).value.data
    }

    func listDelayedLetters() async throws -> [DelayedLetterPayload] {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/play/delayed-letters", method: .get, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<[DelayedLetterPayload]>.self).value.data
    }

    private func requireAccessToken() throws -> String {
        guard let token = identity.loadSession()?.accessToken, !token.isEmpty else {
            throw APIError.httpStatus(statusCode: 401, code: 10401, message: "not_authenticated", requestID: nil)
        }
        return token
    }
}
