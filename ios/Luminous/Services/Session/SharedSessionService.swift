import Foundation

struct SharedSessionPayload: Decodable, Sendable, Equatable {
    let sessionId: String
    let pairingId: String
    let sessionDate: String
    let initiatorUserId: String
    let initiatorTimezone: String
    let partnerTimezone: String?
    let sharedSeed: Int64
    let promptId: String
    let promptTitle: String
    let promptType: String
    let captureFormat: String
    let status: String
    let userAShotAt: String?
    let userBShotAt: String?
    let expiresAt: String
    let completedAt: String?
}

final class SharedSessionService: @unchecked Sendable {
    private let client: APIClient
    private let identity: DeviceIdentityService

    init(client: APIClient, identity: DeviceIdentityService = DeviceIdentityService()) {
        self.client = client
        self.identity = identity
    }

    func fetchCurrent(date: String? = nil) async throws -> SharedSessionPayload? {
        let token = try requireAccessToken()
        let queryItems = date.map { [URLQueryItem(name: "date", value: $0)] } ?? []
        let endpoint = APIEndpoint(
            path: "/api/v1/sessions/current",
            method: .get,
            queryItems: queryItems,
            bearerToken: token
        )
        return try await client.send(endpoint, as: APIEnvelope<SharedSessionPayload?>.self).value.data
    }

    func createSession(
        sessionDate: String,
        timezone: String = TimeZone.current.identifier,
        promptId: String,
        promptTitle: String,
        promptType: String,
        captureFormat: String = "single",
        sharedSeed: Int64? = nil
    ) async throws -> SharedSessionPayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = [
            "sessionDate": sessionDate,
            "timezone": timezone,
            "promptId": promptId,
            "promptTitle": promptTitle,
            "promptType": promptType,
            "captureFormat": captureFormat
        ]
        if let sharedSeed {
            dict["sharedSeed"] = sharedSeed
        }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/sessions", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SharedSessionPayload>.self).value.data
    }

    func joinSession(sessionId: String, timezone: String = TimeZone.current.identifier) async throws -> SharedSessionPayload {
        let token = try requireAccessToken()
        let body = try JSONSerialization.data(withJSONObject: ["timezone": timezone])
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/join", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SharedSessionPayload>.self).value.data
    }

    func recordShot(sessionId: String, localDate: String) async throws -> SharedSessionPayload {
        let token = try requireAccessToken()
        let body = try JSONSerialization.data(withJSONObject: ["localDate": localDate])
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/shoot", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<SharedSessionPayload>.self).value.data
    }

    private func requireAccessToken() throws -> String {
        guard let token = identity.loadSession()?.accessToken, !token.isEmpty else {
            throw APIError.httpStatus(statusCode: 401, code: 10401, message: "not_authenticated", requestID: nil)
        }
        return token
    }
}
