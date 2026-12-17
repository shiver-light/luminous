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

struct TogetherPromptCandidate: Codable, Sendable, Equatable, Identifiable {
    var id: String { promptId }
    let promptId: String
    let promptTitle: String
    let englishTitle: String?
    let promptType: String
    var hint: String? = nil
    let visualSeed: Int64
    let catalogVersion: String
    let fromLabel: String?
    let colorHexA: String?
    let colorHexB: String?
    var colorNameA: String? = nil
    var colorNameB: String? = nil
    let firstPrompt: String?
    let secondPrompt: String?
    var isSpecial: Bool? = nil
}

struct ParticipantAssignmentPayload: Codable, Sendable, Equatable {
    let userId: String
    let assignmentIndex: Int
    let frameIndex: Int
    let exposureIndex: Int
    let assignedPrompt: String?
    let assignedColorHex: String?
    let scheduledDay: String?
}

struct TogetherPreferencesPayload: Codable, Sendable, Equatable {
    let inspirationMode: String
    var captureFormat: String? = nil
    var pendingInspirationMode: String? = nil
    var pendingCaptureFormat: String? = nil
    var pendingEffectiveDate: String? = nil
    let roleTurn: String
    var nextRoleTurn: String? = nil
}

struct TogetherCadencePayload: Codable, Sendable, Equatable {
    let cadenceMode: String
    let cadenceWeekday: Int?
    let pendingCadenceMode: String?
    let pendingCadenceWeekday: Int?
    let pendingByUserId: String?
    let deciderTurn: String
}

struct TogetherSessionPayload: Codable, Sendable, Equatable {
    let sessionId: String
    let pairingId: String
    let sessionDate: String
    let initiatorUserId: String
    let userAId: String
    let userBId: String
    let captureFormat: String
    var confirmedCaptureFormat: String? = nil
    var promptLocked: Bool? = nil
    var captureFormatLocked: Bool? = nil
    var selectionLocked: Bool? = nil
    let captureSchedule: String?
    let selectionMode: String
    let scheduleKind: String
    let status: String
    let lifecycleState: String?
    let revision: Int64
    let startsAt: String
    let expiresAt: String
    let sharedSeed: Int64
    let myCandidates: [TogetherPromptCandidate]?
    let myChoiceId: String?
    let selectedByUserId: String?
    let alreadyConfirmed: Bool?
    let assignments: [ParticipantAssignmentPayload]?
    let roleTurn: String?
    let partnerHasChosen: Bool
    let partnerEligible: Bool?
    let eligibilitySummary: String
    let selectionLockedAt: String?
    let myResolvedPrompt: TogetherPromptCandidate?
    let conflictResolvedBy: String?
    let deciderTurn: String
    let userAShotAt: String?
    let userBShotAt: String?
    let completedAt: String?
    var myStatus: TogetherParticipantServerStatus? = nil
    var partnerStatus: TogetherParticipantServerStatus? = nil
    var revealStatus: TogetherRevealServerStatus? = nil
}

struct TogetherParticipantServerStatus: Codable, Sendable, Equatable {
    let shutterConsumed: Bool
    let photoUploaded: Bool
    let captureFailed: Bool
}

struct TogetherRevealServerStatus: Codable, Sendable, Equatable {
    let ready: Bool
    let finalRevealAt: String?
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
        var queryItems: [URLQueryItem] = []
        if let date, !date.isEmpty {
            queryItems.append(URLQueryItem(name: "date", value: date))
        }
        let endpoint = APIEndpoint(path: "/api/v1/sessions/current", method: .get, queryItems: queryItems, bearerToken: token)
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
        var payloadDict: [String: Any] = [
            "sessionDate": sessionDate,
            "timezone": timezone,
            "promptId": promptId,
            "promptTitle": promptTitle,
            "promptType": promptType,
            "captureFormat": captureFormat
        ]
        if let sharedSeed {
            payloadDict["sharedSeed"] = sharedSeed
        }
        let body = try JSONSerialization.data(withJSONObject: payloadDict)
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

    // MARK: - Phase 9 Together Selection, Eligibility & Cadence

    func getCadence() async throws -> TogetherCadencePayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/together/cadence", method: .get, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherCadencePayload>.self).value.data
    }

    func updateCadence(cadenceMode: String, weekday: Int? = nil, confirm: Bool = false) async throws -> TogetherCadencePayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = ["cadenceMode": cadenceMode, "confirm": confirm]
        if let weekday { dict["cadenceWeekday"] = weekday }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/together/cadence", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherCadencePayload>.self).value.data
    }

    func getPreferences() async throws -> TogetherPreferencesPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/together/preferences", method: .get, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherPreferencesPayload>.self).value.data
    }

    func updatePreferences(inspirationMode: String) async throws -> TogetherPreferencesPayload {
        let token = try requireAccessToken()
        let body = try JSONSerialization.data(withJSONObject: ["inspirationMode": inspirationMode])
        let endpoint = APIEndpoint(path: "/api/v1/together/preferences", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherPreferencesPayload>.self).value.data
    }

    func getOrCreateDayContext(
        date: String? = nil,
        timezone: String = TimeZone.current.identifier,
        format: String = "halfFrame",
        schedule: String = "sameDay"
    ) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        var items = [
            URLQueryItem(name: "timezone", value: timezone),
            URLQueryItem(name: "format", value: format),
            URLQueryItem(name: "schedule", value: schedule)
        ]
        if let date, !date.isEmpty {
            items.append(URLQueryItem(name: "date", value: date))
        }
        let endpoint = APIEndpoint(path: "/api/v1/sessions/together/context", method: .get, queryItems: items, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func confirmFirstWins(
        sessionId: String,
        choiceId: String?,
        format: String,
        schedule: String = "sameDay",
        expectedRevision: Int64? = nil,
        idempotencyKey: String? = nil
    ) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = [
            "captureFormat": format,
            "format": format,
            "schedule": schedule
        ]
        if let choiceId { dict["choiceId"] = choiceId }
        if let expectedRevision { dict["expectedRevision"] = expectedRevision }
        if let idempotencyKey { dict["idempotencyKey"] = idempotencyKey }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/confirm", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func fetchCurrentTogether(date: String? = nil) async throws -> TogetherSessionPayload? {
        let token = try requireAccessToken()
        var queryItems: [URLQueryItem] = []
        if let date, !date.isEmpty {
            queryItems.append(URLQueryItem(name: "date", value: date))
        }
        let endpoint = APIEndpoint(path: "/api/v1/sessions/together/current", method: .get, queryItems: queryItems, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload?>.self).value.data
    }

    func createTogetherSession(
        sessionDate: String,
        timezone: String = TimeZone.current.identifier,
        captureFormat: String = "halfFrame",
        selectionMode: String = "threeChoice",
        scheduleKind: String = "today",
        eligible: Bool? = nil
    ) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = [
            "sessionDate": sessionDate,
            "timezone": timezone,
            "captureFormat": captureFormat,
            "selectionMode": selectionMode,
            "scheduleKind": scheduleKind
        ]
        if let eligible { dict["eligible"] = eligible }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/sessions/together", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func reportEligibility(sessionId: String, eligible: Bool) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        let body = try JSONSerialization.data(withJSONObject: ["eligible": eligible])
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/eligibility", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func submitSelection(sessionId: String, choiceId: String, expectedRevision: Int64? = nil) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        var dict: [String: Any] = ["choiceId": choiceId]
        if let expectedRevision { dict["expectedRevision"] = expectedRevision }
        let body = try JSONSerialization.data(withJSONObject: dict)
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/selection", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func cancelTogetherSession(sessionId: String) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/cancel", method: .post, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func withdrawTogetherSession(sessionId: String) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/withdraw", method: .post, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func shootTogether(
        sessionId: String,
        captureFormat: String? = nil,
        operationId: String? = nil,
        captureFailed: Bool = false
    ) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        var payload: [String: Any] = [:]
        if let captureFormat { payload["captureFormat"] = captureFormat }
        if let operationId { payload["operationId"] = operationId }
        if captureFailed { payload["captureFailed"] = true }
        let body: Data? = payload.isEmpty ? nil : (try? JSONSerialization.data(withJSONObject: payload))
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/together-shoot", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func resetTogetherShutter(
        sessionId: String,
        operationId: String? = nil,
        expectedRevision: Int64? = nil
    ) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        var payload: [String: Any] = [:]
        if let operationId { payload["operationId"] = operationId }
        if let expectedRevision, expectedRevision > 0 { payload["expectedRevision"] = expectedRevision }
        let body: Data? = payload.isEmpty ? nil : (try? JSONSerialization.data(withJSONObject: payload))
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/together-reset-shutter", method: .post, body: body, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    func resetTogetherPrompt(sessionId: String) async throws -> TogetherSessionPayload {
        let token = try requireAccessToken()
        let endpoint = APIEndpoint(path: "/api/v1/sessions/\(sessionId)/together-reset-prompt", method: .post, bearerToken: token)
        return try await client.send(endpoint, as: APIEnvelope<TogetherSessionPayload>.self).value.data
    }

    private func requireAccessToken() throws -> String {
        guard let token = identity.loadSession()?.accessToken, !token.isEmpty else {
            throw APIError.httpStatus(statusCode: 401, code: 10401, message: "not_authenticated", requestID: nil)
        }
        return token
    }
}
