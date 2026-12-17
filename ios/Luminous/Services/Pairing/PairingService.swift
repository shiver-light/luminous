import Foundation

struct PairingStatusPayload: Codable, Sendable, Equatable {
    let pairingId: String?
    let status: String
    let inviteCode: String?
    let qrPayload: String?
    let partnerUserId: String?
    let expiresAt: String?
    let pairedAt: String?
    let partnerProfile: PartnerProfile?
}

final class PairingService: @unchecked Sendable {
    private let client: APIClient
    private let identity: DeviceIdentityService

    init(client: APIClient, identity: DeviceIdentityService) {
        self.client = client
        self.identity = identity
    }

    static func parseInviteCode(from qrOrCode: String) -> String? {
        let trimmed = qrOrCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("luminous://"),
           let components = URLComponents(string: trimmed),
           let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
           !code.isEmpty {
            return code.uppercased()
        }
        return trimmed.replacingOccurrences(of: "-", with: "").uppercased()
    }

    func fetchStatus() async throws -> PairingStatusPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/pairing/status", method: .get, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<PairingStatusPayload>.self).value.data
    }

    func createInvite() async throws -> PairingStatusPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/pairing/invite", method: .post, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<PairingStatusPayload>.self).value.data
    }

    func join(inviteCodeOrQR: String) async throws -> PairingStatusPayload {
        let token = try requireAccessToken()
        guard let code = Self.parseInviteCode(from: inviteCodeOrQR) else {
            throw APIError.invalidURL
        }
        let body = try JSONSerialization.data(withJSONObject: ["inviteCode": code])
        let endpoint = APIEndpoint(path: "/api/v1/pairing/join", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<PairingStatusPayload>.self).value.data
    }

    func dissolve() async throws -> PairingStatusPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/pairing/dissolve", method: .post, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<PairingStatusPayload>.self).value.data
    }

    private func requireAccessToken() throws -> String {
        guard let token = identity.loadSession()?.accessToken, !token.isEmpty else {
            throw APIError.httpStatus(statusCode: 401, code: 10401, message: "not_authenticated", requestID: nil)
        }
        return token
    }
}
