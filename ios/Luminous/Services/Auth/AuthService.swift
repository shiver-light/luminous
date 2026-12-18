import Foundation

struct AuthSessionPayload: Decodable, Sendable {
    let userId: String
    let deviceId: String
    let accessToken: String
    let refreshToken: String
    let expiresAt: String
}

struct AuthChallengePayload: Decodable, Sendable {
    let challengeId: String
    let nonce: String
    let expiresAt: String
}

struct AuthMePayload: Decodable, Sendable {
    let userId: String
    let deviceId: String
    let platform: String
}

struct LogoutPayload: Decodable, Sendable {
    let revoked: Bool
}

final class AuthService: @unchecked Sendable {
    private let client: APIClient
    private let identity: DeviceIdentityService

    init(client: APIClient, identity: DeviceIdentityService = DeviceIdentityService()) {
        self.client = client
        self.identity = identity
    }

    func registerAnonymous(deviceName: String = "iPhone") async throws -> StoredAuthSession {
        let pubKey = try identity.publicKeySPKIBase64()
        let body = try JSONSerialization.data(withJSONObject: [
            "platform": "ios",
            "deviceName": deviceName,
            "devicePublicKey": pubKey
        ])
        let endpoint = APIEndpoint(path: "/api/v1/auth/register", method: .post, body: body)
        let response = try await client.send(endpoint, as: APIEnvelope<AuthSessionPayload>.self)
        let p = response.value.data
        let session = StoredAuthSession(
            userId: p.userId,
            deviceId: p.deviceId,
            accessToken: p.accessToken,
            refreshToken: p.refreshToken,
            expiresAt: p.expiresAt
        )
        try identity.saveSession(session)
        return session
    }

    func authenticateExistingDevice() async throws -> StoredAuthSession {
        guard let existing = identity.loadSession() else {
            return try await registerAnonymous()
        }
        let chBody = try JSONSerialization.data(withJSONObject: ["deviceId": existing.deviceId])
        let chEndpoint = APIEndpoint(path: "/api/v1/auth/challenge", method: .post, body: chBody)
        let chRes: APIResponse<APIEnvelope<AuthChallengePayload>>
        do {
            chRes = try await client.send(chEndpoint, as: APIEnvelope<AuthChallengePayload>.self)
        } catch APIError.httpStatus(let statusCode, _, _, _) where statusCode == 404 {
            identity.clearSession()
            return try await registerAnonymous()
        }
        let ch = chRes.value.data

        let signature = try identity.signNonce(ch.nonce)
        let verBody = try JSONSerialization.data(withJSONObject: [
            "deviceId": existing.deviceId,
            "challengeId": ch.challengeId,
            "nonce": ch.nonce,
            "signature": signature
        ])
        let verEndpoint = APIEndpoint(path: "/api/v1/auth/verify", method: .post, body: verBody)
        let verRes = try await client.send(verEndpoint, as: APIEnvelope<AuthSessionPayload>.self)
        let p = verRes.value.data
        let updated = StoredAuthSession(
            userId: p.userId,
            deviceId: p.deviceId,
            accessToken: p.accessToken,
            refreshToken: p.refreshToken,
            expiresAt: p.expiresAt
        )
        try identity.saveSession(updated)
        return updated
    }

    func refreshSession() async throws -> StoredAuthSession {
        guard let existing = identity.loadSession() else {
            throw APIError.httpStatus(statusCode: 401, code: 10401, message: "missing_local_session", requestID: nil)
        }
        let body = try JSONSerialization.data(withJSONObject: ["refreshToken": existing.refreshToken])
        let endpoint = APIEndpoint(path: "/api/v1/auth/refresh", method: .post, body: body)
        let response = try await client.send(endpoint, as: APIEnvelope<AuthSessionPayload>.self)
        let p = response.value.data
        let updated = StoredAuthSession(
            userId: p.userId,
            deviceId: p.deviceId,
            accessToken: p.accessToken,
            refreshToken: p.refreshToken,
            expiresAt: p.expiresAt
        )
        try identity.saveSession(updated)
        return updated
    }

    func logout() async throws {
        if let token = identity.loadSession()?.accessToken {
            let endpoint = APIEndpoint(path: "/api/v1/auth/logout", method: .post, bearerToken: token)
            _ = try? await client.send(endpoint, as: APIEnvelope<LogoutPayload>.self)
        }
        identity.clearSession()
    }
}
