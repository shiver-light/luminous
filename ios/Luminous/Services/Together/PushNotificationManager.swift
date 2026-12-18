import Foundation
import Observation
import UIKit
import UserNotifications

enum PushRoute: Equatable {
    case partner(pairingId: String?)
    case prompt(sessionId: String?, dayKey: String?)
    case promptSelect(sessionId: String?, dayKey: String?)
    case home(sessionId: String?, dayKey: String?)
    case artwork(dayKey: String?, sessionId: String?, artworkId: String?)
    case letter(artworkId: String?, dayKey: String?)
}

enum PushRegistrationState: Equatable {
    case idle
    case registering
    case registered(Date)
    case failed(String)

    var summaryText: String {
        switch self {
        case .idle:
            return "未注册"
        case .registering:
            return "注册中"
        case .registered:
            return "已注册"
        case .failed(let reason):
            return "失败：\(reason)"
        }
    }
}

@MainActor
@Observable
final class PushNotificationManager: NSObject {
    static let shared = PushNotificationManager()

    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    private(set) var cachedToken: String?
    private(set) var registrationState: PushRegistrationState = .idle
    private(set) var lastRegisteredAt: Date?
    private(set) var lastFailureReason: String?
    private(set) var lastEventType: String?
    private(set) var lastEventAt: Date?
    var pendingDeepLinkRoute: PushRoute?

    private let tokenKey = "luminous_apns_device_token"
    private let uploadedSignatureKey = "luminous_apns_uploaded_signature"
    private let consumedEventsKey = "luminous_push_consumed_event_ids"
    private var consumedEventIDs: [String] = []
    private var isUploading = false

    private override init() {
        self.cachedToken = UserDefaults.standard.string(forKey: tokenKey)
        self.consumedEventIDs = UserDefaults.standard.stringArray(forKey: consumedEventsKey) ?? []
        super.init()
    }

    var apnsEnvironment: String {
        Self.detectAPNsEnvironment()
    }

    var maskedTokenSummary: String {
        guard let token = cachedToken, !token.isEmpty else { return "未获取" }
        if token.count <= 12 { return "****" }
        return "\(token.prefix(6))...\(token.suffix(6))"
    }

    static func detectAPNsEnvironment() -> String {
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url),
           let raw = String(data: data, encoding: .isoLatin1) {
            if let range = raw.range(of: "<key>aps-environment</key>") {
                let tail = String(raw[range.upperBound...])
                if let start = tail.range(of: "<string>"), let end = tail.range(of: "</string>") {
                    let env = String(tail[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if env == "production" {
                        return "production"
                    }
                    if env == "development" {
                        return "sandbox"
                    }
                }
            }
        }
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }

    func bootstrap() {
        Task {
            await refreshAuthorizationStatus()
            await ensureRegisteredIfEnabled()
        }
    }

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func requestPermissionAndRegister() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus

        let granted: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            granted = true
        case .notDetermined:
            do {
                granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            } catch {
                lastFailureReason = error.localizedDescription
                registrationState = .failed(error.localizedDescription)
                granted = false
            }
            await refreshAuthorizationStatus()
        case .denied:
            granted = false
        @unknown default:
            granted = false
        }

        if granted {
            UIApplication.shared.registerForRemoteNotifications()
            await uploadCachedTokenIfNeeded(force: true)
        }
        return granted
    }

    func ensureRegisteredIfEnabled() async {
        let coordinator = TogetherCoordinator.shared
        guard coordinator.privacySettings.sharedReminderEnabled else { return }
        await refreshAuthorizationStatus()
        guard authorizationStatus == .authorized || authorizationStatus == .provisional || authorizationStatus == .ephemeral else {
            return
        }
        UIApplication.shared.registerForRemoteNotifications()
        await uploadCachedTokenIfNeeded(force: false)
    }

    func forceReregister() async {
        await refreshAuthorizationStatus()
        if authorizationStatus == .authorized || authorizationStatus == .provisional || authorizationStatus == .ephemeral {
            UIApplication.shared.registerForRemoteNotifications()
            await uploadCachedTokenIfNeeded(force: true)
        }
    }

    func didRegisterDeviceToken(_ deviceToken: Data) {
        let hexToken = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        let changed = hexToken != cachedToken
        cachedToken = hexToken
        UserDefaults.standard.set(hexToken, forKey: tokenKey)
        Task {
            await uploadCachedTokenIfNeeded(force: changed)
        }
    }

    func didFailToRegisterForRemoteNotifications(_ error: Error) {
        lastFailureReason = error.localizedDescription
        registrationState = .failed(error.localizedDescription)
    }

    func disableRemoteRegistration() async {
        UserDefaults.standard.removeObject(forKey: uploadedSignatureKey)
        guard let session = await TogetherCoordinator.shared.identityManager.currentSession() else {
            registrationState = .idle
            return
        }
        _ = session
        do {
            _ = try await TogetherCoordinator.shared.identityManager.validAccessToken()
            _ = try await TogetherCoordinator.shared.albumService.disablePushToken()
            registrationState = .idle
            lastFailureReason = nil
        } catch {
            lastFailureReason = error.localizedDescription
            registrationState = .failed(error.localizedDescription)
        }
    }

    private func uploadCachedTokenIfNeeded(force: Bool) async {
        guard !isUploading else { return }
        let coordinator = TogetherCoordinator.shared
        guard coordinator.privacySettings.sharedReminderEnabled else { return }
        guard let token = cachedToken, !token.isEmpty else { return }
        guard let session = await coordinator.identityManager.currentSession() else { return }

        let env = apnsEnvironment
        let signature = "\(session.userId)|\(token)|\(env)"
        if !force, UserDefaults.standard.string(forKey: uploadedSignatureKey) == signature,
           case .registered = registrationState {
            return
        }

        isUploading = true
        registrationState = .registering
        defer { isUploading = false }

        do {
            _ = try await coordinator.identityManager.validAccessToken()
            _ = try await coordinator.albumService.registerAPNsToken(token, environment: env)
            let now = Date()
            lastRegisteredAt = now
            lastFailureReason = nil
            registrationState = .registered(now)
            UserDefaults.standard.set(signature, forKey: uploadedSignatureKey)
        } catch {
            lastFailureReason = error.localizedDescription
            registrationState = .failed(error.localizedDescription)
        }
    }

    func hasConsumedEvent(_ eventId: String) -> Bool {
        !eventId.isEmpty && consumedEventIDs.contains(eventId)
    }

    func markEventConsumed(_ eventId: String) {
        guard !eventId.isEmpty, !consumedEventIDs.contains(eventId) else { return }
        consumedEventIDs.append(eventId)
        if consumedEventIDs.count > 100 {
            consumedEventIDs.removeFirst(consumedEventIDs.count - 100)
        }
        UserDefaults.standard.set(consumedEventIDs, forKey: consumedEventsKey)
    }

    func handleForegroundNotification(userInfo: [AnyHashable: Any]) async -> UNNotificationPresentationOptions {
        let parsed = parseLuminousPayload(userInfo)
        if let eventType = parsed.eventType {
            lastEventType = eventType
            lastEventAt = Date()
        }
        if let eventId = parsed.eventId {
            markEventConsumed(eventId)
        }
        await TogetherCoordinator.shared.refreshOnForeground()
        if UIApplication.shared.applicationState == .active {
            // Suppress system banner in foreground; PartnerEventTracker + GlobalPartnerBannerOverlay handle display.
            return []
        }
        return [.banner, .sound]
    }

    func handleNotificationTap(userInfo: [AnyHashable: Any]) async {
        let parsed = parseLuminousPayload(userInfo)
        if let eventType = parsed.eventType {
            lastEventType = eventType
            lastEventAt = Date()
        }
        if let eventId = parsed.eventId {
            markEventConsumed(eventId)
        }
        await TogetherCoordinator.shared.refreshOnForeground()
        if let route = parsed.route {
            pendingDeepLinkRoute = route
        }
    }

    func openSystemNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func parseLuminousPayload(_ userInfo: [AnyHashable: Any]) -> (eventId: String?, eventType: String?, route: PushRoute?) {
        let payload = (userInfo["luminous"] as? [AnyHashable: Any]) ?? userInfo
        let eventId = payload["eventId"] as? String
        let eventType = payload["eventType"] as? String
        let pairingId = payload["pairingId"] as? String
        let sessionId = payload["sessionId"] as? String
        let dayKey = payload["dayKey"] as? String
        let artworkId = payload["artworkId"] as? String

        let route: PushRoute?
        switch eventType {
        case "pairing_established":
            route = .partner(pairingId: pairingId)
        case "pairing_dissolved":
            route = .partner(pairingId: nil)
        case "prompt_selected":
            route = .prompt(sessionId: sessionId, dayKey: dayKey)
        case "prompt_reset":
            route = .promptSelect(sessionId: sessionId, dayKey: dayKey)
        case "partner_captured", "partner_shutter_reset":
            route = .home(sessionId: sessionId, dayKey: dayKey)
        case "artwork_ready", "half_frame_ready", "double_exposure_ready":
            route = .artwork(dayKey: dayKey, sessionId: sessionId, artworkId: artworkId)
        case "reply_received":
            route = .letter(artworkId: artworkId, dayKey: dayKey)
        default:
            route = nil
        }
        return (eventId, eventType, route)
    }
}
