import Foundation

enum IdentityState: String, Sendable, Equatable {
    case unregistered
    case authenticated
    case expired
    case networkUnavailable
    case revoked
}

actor IdentityManager {
    private let authService: AuthService
    private let identityStore: DeviceIdentityService
    private var inFlightRefresh: Task<StoredAuthSession, Error>?

    private let displayNameKey = "between_us_display_name"
    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let fallbackIsoFormatter = ISO8601DateFormatter()

    init(client: APIClient, identityStore: DeviceIdentityService = DeviceIdentityService()) {
        self.identityStore = identityStore
        self.authService = AuthService(client: client, identity: identityStore)
    }

    func currentState() -> IdentityState {
        guard let session = identityStore.loadSession() else {
            return .unregistered
        }
        if isExpiringSoon(session.expiresAt) {
            return .expired
        }
        return .authenticated
    }

    func currentSession() -> StoredAuthSession? {
        identityStore.loadSession()
    }

    func displayName() -> String {
        if let stored = UserDefaults.standard.string(forKey: displayNameKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !stored.isEmpty {
            return stored
        }
        return "L."
    }

    func updateDisplayName(_ name: String) {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: displayNameKey)
        } else {
            UserDefaults.standard.set(trimmed, forKey: displayNameKey)
        }
    }

    /// Ensures the user has an authenticated anonymous device session.
    /// Never silently creates a new anonymous user on transient network failure.
    func ensureAuthenticated() async throws -> StoredAuthSession {
        if let existing = identityStore.loadSession() {
            if !isExpiringSoon(existing.expiresAt) {
                return existing
            }
            return try await refreshSingleFlight()
        }
        let payload = try await authService.registerAnonymous(deviceName: displayName())
        return StoredAuthSession(
            userId: payload.userId,
            deviceId: payload.deviceId,
            accessToken: payload.accessToken,
            refreshToken: payload.refreshToken,
            expiresAt: payload.expiresAt
        )
    }

    func validAccessToken() async throws -> String {
        let session = try await ensureAuthenticated()
        return session.accessToken
    }

    func forceRefreshAccessToken() async throws -> String {
        if let task = inFlightRefresh {
            return try await task.value.accessToken
        }
        let task = Task<StoredAuthSession, Error> {
            defer { inFlightRefresh = nil }
            do {
                let refreshed = try await authService.refreshSession()
                return StoredAuthSession(
                    userId: refreshed.userId,
                    deviceId: refreshed.deviceId,
                    accessToken: refreshed.accessToken,
                    refreshToken: refreshed.refreshToken,
                    expiresAt: refreshed.expiresAt
                )
            } catch let error as APIError {
                switch error {
                case .offline, .timeout, .tlsError, .transport:
                    throw error
                case .httpStatus(let statusCode, _, _, _) where statusCode == 401 || statusCode == 404:
                    let verified = try await authService.authenticateExistingDevice()
                    return StoredAuthSession(
                        userId: verified.userId,
                        deviceId: verified.deviceId,
                        accessToken: verified.accessToken,
                        refreshToken: verified.refreshToken,
                        expiresAt: verified.expiresAt
                    )
                default:
                    throw error
                }
            }
        }
        inFlightRefresh = task
        return try await task.value.accessToken
    }

    func refreshSingleFlight() async throws -> StoredAuthSession {
        if let task = inFlightRefresh {
            return try await task.value
        }
        let task = Task<StoredAuthSession, Error> {
            defer { inFlightRefresh = nil }
            do {
                let refreshed = try await authService.refreshSession()
                return StoredAuthSession(
                    userId: refreshed.userId,
                    deviceId: refreshed.deviceId,
                    accessToken: refreshed.accessToken,
                    refreshToken: refreshed.refreshToken,
                    expiresAt: refreshed.expiresAt
                )
            } catch let error as APIError {
                switch error {
                case .offline, .timeout, .tlsError, .transport:
                    // Preserve existing credentials on transient network error
                    throw error
                case .httpStatus(let statusCode, _, _, _) where statusCode == 401 || statusCode == 404:
                    // Refresh token rejected; try re-authenticating existing device key once
                    let verified = try await authService.authenticateExistingDevice()
                    return StoredAuthSession(
                        userId: verified.userId,
                        deviceId: verified.deviceId,
                        accessToken: verified.accessToken,
                        refreshToken: verified.refreshToken,
                        expiresAt: verified.expiresAt
                    )
                default:
                    throw error
                }
            }
        }
        inFlightRefresh = task
        return try await task.value
    }

    func signOut() async {
        _ = try? await authService.logout()
        identityStore.clearSession()
    }

    private func isExpiringSoon(_ expiresAt: String) -> Bool {
        let date = isoFormatter.date(from: expiresAt) ?? fallbackIsoFormatter.date(from: expiresAt)
        guard let date else { return true }
        return date.timeIntervalSinceNow < 60
    }
}
