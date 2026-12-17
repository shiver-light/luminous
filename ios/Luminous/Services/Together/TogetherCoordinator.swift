import CryptoKit
import Foundation
import Network
import SwiftData
import SwiftUI
import UserNotifications

enum TogetherShutterSyncPhase: String, Codable, Sendable {
    case unconsumed
    case consumed
    case withdrawn
}

struct TogetherShutterSyncRecord: Codable, Sendable, Equatable {
    let dayKey: String
    var sessionId: String?
    var phase: TogetherShutterSyncPhase
    var needsSync: Bool
    var updatedAtEpochMillis: Int64
}

@MainActor
final class TogetherCoordinator: ObservableObject {
    static let shared = TogetherCoordinator()
    @Published private(set) var relationshipState: BetweenUsRelationshipState = .unregistered
    @Published private(set) var pairingStatus: PairingStatusPayload?
    @Published private(set) var currentSession: SharedSessionPayload?
    @Published private(set) var togetherSession: TogetherSessionPayload?
    @Published private(set) var cadenceState: TogetherCadencePayload?
    @Published private(set) var togetherPreferences: TogetherPreferencesPayload?
    @Published private(set) var sessionPhotos: [SharedPhotoPayload] = []
    @Published private(set) var partnerPhotoData: Data?
    @Published private(set) var composedManifest: TogetherComposedManifest?
    @Published private(set) var lastArtworkRestoreToken: UUID = UUID()
    private var downloadedPartnerPhotoId: String?
    private var isComposingSessionId: String?
    private weak var attachedContainer: ModelContainer?
    private var attachedStorage: PhotoStorageService?
    @Published private(set) var sharedArtworks: [SharedArtworkPayload] = []
    @Published private(set) var syncTasks: [PhotoSyncTask] = []
    @Published var privacySettings: TogetherPrivacySettings = TogetherPrivacySettings()
    @Published var isTogetherScope: Bool = false
    @Published var draftCaptureFormat: TogetherCaptureMode = .samePrompt
    @Published var selectedMode: TogetherCaptureMode = .samePrompt
    @Published var captureSchedule: CaptureSchedule = .sameDay

    var isCaptureFormatLocked: Bool {
        togetherSession?.captureFormatLocked == true
    }

    var confirmedCaptureFormat: TogetherCaptureMode? {
        guard isCaptureFormatLocked, let raw = togetherSession?.confirmedCaptureFormat ?? togetherSession?.captureFormat else {
            return nil
        }
        return Self.modeFromWire(raw)
    }

    var effectiveCaptureFormat: TogetherCaptureMode {
        confirmedCaptureFormat ?? draftCaptureFormat
    }

    private static func modeFromWire(_ raw: String) -> TogetherCaptureMode {
        switch raw {
        case "halfFrame": return .twoHalves
        case "doubleExposure": return .doubleExposure
        default: return .samePrompt
        }
    }
    @Published var togetherInspirationMode: TogetherInspirationMode = .chooseOneOfThree
    @Published var selectionMode: TogetherSelectionMode = .threeChoice
    @Published var statusBanner: String?
    @Published var displayName: String = "L."
    @Published var isBusy: Bool = false
    @Published var errorMessage: String?

    let apiClient: APIClient
    let identityManager: IdentityManager
    let pairingService: PairingService
    let sessionService: SharedSessionService
    let photoSyncService: PhotoSyncService
    let albumService: SharedAlbumService
    let syncQueue: PhotoSyncQueue

    private let pairingCacheKey = "between_us_cached_pairing_json"
    private let togetherSessionCacheKey = "between_us_cached_together_session_json"
    private let shutterSyncRecordKey = "between_us_shutter_sync_record_json"
    private let privacyKey = "between_us_privacy_settings_json"
    private let sessionKeySeedPrefix = "between_us_session_key_"
    private let pendingShootSessionKey = "between_us_pending_shoot_session_id"
    private let pendingResetSessionKey = "between_us_pending_reset_session_id"
    private var pathMonitor: NWPathMonitor?
    private var lastNetworkSatisfied: Bool?
    @Published private(set) var shutterSyncRecord: TogetherShutterSyncRecord?
    private let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let isoFallback = ISO8601DateFormatter()

    init(configuration: APIConfiguration = .default()) {
        let client = APIClient(configuration: configuration)
        let identityStore = DeviceIdentityService()
        self.apiClient = client
        let identityMgr = IdentityManager(client: client, identityStore: identityStore)
        self.identityManager = identityMgr
        client.unauthorizedTokenRefresher = {
            try await identityMgr.forceRefreshAccessToken()
        }
        self.pairingService = PairingService(client: client, identity: identityStore)
        self.sessionService = SharedSessionService(client: client, identity: identityStore)
        self.photoSyncService = PhotoSyncService(client: client, identity: identityStore)
        self.albumService = SharedAlbumService(client: client, identity: identityStore)
        self.syncQueue = PhotoSyncQueue()
        loadCachedState()
        startNetworkMonitor()
    }

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = (path.status == .satisfied)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasSatisfied = self.lastNetworkSatisfied
                self.lastNetworkSatisfied = satisfied
                if satisfied && wasSatisfied == false {
                    await self.syncPendingShutterAndRefreshIfNeeded()
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.ray.Luminous.network-monitor"))
        self.pathMonitor = monitor
    }

    private func syncPendingShutterAndRefreshIfNeeded() async {
        guard await identityManager.currentSession() != nil else { return }
        if isPaired {
            await retryPendingResetIfNeeded()
            await retryPendingShootIfNeeded()
            await refreshAll()
        }
    }

    private func saveShutterSyncRecord(_ record: TogetherShutterSyncRecord?) {
        self.shutterSyncRecord = record
        if let record, let data = try? JSONEncoder().encode(record) {
            UserDefaults.standard.set(data, forKey: shutterSyncRecordKey)
        } else {
            UserDefaults.standard.removeObject(forKey: shutterSyncRecordKey)
        }
    }

    var isPaired: Bool {
        relationshipState == .paired && pairingStatus?.status == "active"
    }

    var currentUserId: String? {
        nil // Resolved asynchronously via identityManager when needed; use cachedUserId below
    }

    @Published private(set) var cachedUserId: String?

    var partnerDisplayInitial: String {
        guard let partnerId = pairingStatus?.partnerUserId, !partnerId.isEmpty else {
            return "R."
        }
        return "R."
    }

    func loadCachedState() {
        if let data = UserDefaults.standard.data(forKey: pairingCacheKey),
           let cached = try? JSONDecoder().decode(PairingStatusPayload.self, from: data) {
            self.pairingStatus = cached
            switch cached.status {
            case "active": self.relationshipState = .paired
            case "pending": self.relationshipState = .invitationPending
            case "dissolved": self.relationshipState = .unpaired
            default: self.relationshipState = .unpaired
            }
        }
        if let data = UserDefaults.standard.data(forKey: togetherSessionCacheKey),
           let cachedSession = try? JSONDecoder().decode(TogetherSessionPayload.self, from: data) {
            let today = Self.todayDayKey()
            if cachedSession.sessionDate == today || cachedSession.captureSchedule == "acrossDays" {
                self.togetherSession = cachedSession
                if cachedSession.captureFormatLocked == true {
                    self.selectedMode = Self.modeFromWire(cachedSession.confirmedCaptureFormat ?? cachedSession.captureFormat)
                }
            } else {
                UserDefaults.standard.removeObject(forKey: togetherSessionCacheKey)
            }
        }
        if let data = UserDefaults.standard.data(forKey: shutterSyncRecordKey),
           let record = try? JSONDecoder().decode(TogetherShutterSyncRecord.self, from: data) {
            let today = Self.todayDayKey()
            if record.dayKey == today {
                self.shutterSyncRecord = record
            } else {
                UserDefaults.standard.removeObject(forKey: shutterSyncRecordKey)
            }
        }
        if let data = UserDefaults.standard.data(forKey: privacyKey),
           let decoded = try? JSONDecoder().decode(TogetherPrivacySettings.self, from: data) {
            self.privacySettings = decoded
        }
        Task {
            let session = await identityManager.currentSession()
            self.cachedUserId = session?.userId
            self.displayName = await identityManager.displayName()
            self.syncTasks = await syncQueue.allTasks()
            if session != nil && self.relationshipState == .unregistered {
                self.relationshipState = .unpaired
            }
            if session != nil && self.isPaired &&
                (self.shutterSyncRecord?.needsSync == true ||
                 UserDefaults.standard.string(forKey: self.pendingResetSessionKey) != nil ||
                 UserDefaults.standard.string(forKey: self.pendingShootSessionKey) != nil) {
                await self.refreshOnForeground()
            }
        }
    }

    func updateDisplayName(_ newName: String) {
        Task {
            await identityManager.updateDisplayName(newName)
            self.displayName = await identityManager.displayName()
        }
    }

    func savePrivacySettings(_ updated: TogetherPrivacySettings) {
        self.privacySettings = updated
        if let data = try? JSONEncoder().encode(updated) {
            UserDefaults.standard.set(data, forKey: privacyKey)
        }
    }

    func toggleSharedReminder(_ enabled: Bool) async {
        var next = privacySettings
        if enabled {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            next.sharedReminderEnabled = granted
            savePrivacySettings(next)
            if granted {
                // Register push token if APNs device token was cached by AppDelegate; otherwise foreground sync remains active
                if let cachedToken = UserDefaults.standard.string(forKey: "luminous_apns_device_token"), !cachedToken.isEmpty {
                    _ = try? await identityManager.validAccessToken()
                    _ = try? await albumService.registerAPNsToken(cachedToken)
                }
            }
        } else {
            next.sharedReminderEnabled = false
            savePrivacySettings(next)
            if await identityManager.currentSession() != nil {
                _ = try? await identityManager.validAccessToken()
                _ = try? await albumService.disablePushToken()
            }
        }
    }

    /// Only runs automatically when user has already enabled BETWEEN US (Local First).
    func refreshOnForeground() async {
        guard await identityManager.currentSession() != nil else { return }
        await refreshAll()
    }

    func enableBetweenUsAndRefresh() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let auth = try await identityManager.ensureAuthenticated()
            self.cachedUserId = auth.userId
            self.displayName = await identityManager.displayName()
            await refreshAll()
        } catch {
            self.errorMessage = error.localizedDescription
            if relationshipState == .unregistered {
                self.relationshipState = .recoverableError
            }
        }
    }

    func refreshAll() async {
        do {
            let auth = try await identityManager.ensureAuthenticated()
            self.cachedUserId = auth.userId
            let status = try await pairingService.fetchStatus()
            applyPairingStatus(status)

            if status.status == "active" {
                await retryPendingResetIfNeeded()
                await retryPendingShootIfNeeded()
                let today = Self.todayDayKey()
                let session = try await sessionService.fetchCurrent(date: today)
                self.currentSession = session
                if let session {
                    self.sessionPhotos = (try? await photoSyncService.listSessionPhotos(sessionId: session.sessionId)) ?? []
                    let key = sessionSymmetricKey(sessionId: session.sessionId, pairingId: session.pairingId)
                    self.syncTasks = await syncQueue.processPending(using: photoSyncService, encryptionKey: key)
                } else {
                    self.sessionPhotos = []
                }
                if let page = try? await albumService.syncArtworks(since: nil, limit: 50) {
                    self.sharedArtworks = page.items
                }
                if let pref = try? await sessionService.getPreferences() {
                    self.togetherPreferences = pref
                    self.togetherInspirationMode = TogetherInspirationMode(rawValue: pref.inspirationMode) ?? .chooseOneOfThree
                }
                if let ctx = try? await sessionService.getOrCreateDayContext(
                    date: today,
                    timezone: TimeZone.current.identifier,
                    format: selectedMode.wireCaptureFormat,
                    schedule: captureSchedule.rawValue
                ) {
                    applyTogetherSessionIfNewer(ctx)
                    await syncTogetherSessionPhotos(ctx)
                } else if let ts = try? await sessionService.fetchCurrentTogether(date: today) {
                    applyTogetherSessionIfNewer(ts)
                    await syncTogetherSessionPhotos(ts)
                }
            } else {
                self.currentSession = nil
                self.sessionPhotos = []
            }
        } catch let error as APIError {
            switch error {
            case .offline, .timeout, .tlsError, .transport:
                // Never demote paired -> unpaired on transient offline error
                self.errorMessage = "当前离线，已保留本地状态"
            default:
                self.errorMessage = error.localizedDescription
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func createInvitation() async {
        isBusy = true
        errorMessage = nil
        relationshipState = .creatingInvitation
        defer { isBusy = false }
        do {
            let auth = try await identityManager.ensureAuthenticated()
            self.cachedUserId = auth.userId
            let invite = try await pairingService.createInvite()
            applyPairingStatus(invite)
        } catch {
            self.errorMessage = error.localizedDescription
            relationshipState = .unpaired
        }
    }

    func acceptInvitation(codeOrQR: String) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let auth = try await identityManager.ensureAuthenticated()
            self.cachedUserId = auth.userId
            let joined = try await pairingService.join(inviteCodeOrQR: codeOrQR)
            applyPairingStatus(joined)
            await refreshAll()
            return joined.status == "active"
        } catch {
            self.errorMessage = error.localizedDescription
            return false
        }
    }

    func dissolvePairing() async -> Bool {
        isBusy = true
        errorMessage = nil
        relationshipState = .unpairing
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            let dissolved = try await pairingService.dissolve()
            await syncQueue.cancelActiveTasks()
            self.syncTasks = await syncQueue.allTasks()
            self.currentSession = nil
            self.togetherSession = nil
            self.partnerPhotoData = nil
            self.downloadedPartnerPhotoId = nil
            self.sessionPhotos = []
            self.statusBanner = nil
            applyPairingStatus(dissolved)
            return true
        } catch {
            // Do not fake unpairing on network failure
            self.relationshipState = .paired
            self.errorMessage = "解除绑定未能完成：\(error.localizedDescription)"
            return false
        }
    }

    func ensureTodaySession(promptId: String, promptTitle: String, promptType: String, sharedSeed: Int64) async throws -> SharedSessionPayload {
        _ = try await identityManager.validAccessToken()
        let today = Self.todayDayKey()
        if let existing = try await sessionService.fetchCurrent(date: today) {
            if existing.status == "waiting_partner", existing.initiatorUserId != cachedUserId {
                let joined = try await sessionService.joinSession(
                    sessionId: existing.sessionId,
                    timezone: TimeZone.current.identifier
                )
                self.currentSession = joined
                return joined
            }
            self.currentSession = existing
            return existing
        }
        let created = try await sessionService.createSession(
            sessionDate: today,
            timezone: TimeZone.current.identifier,
            promptId: promptId,
            promptTitle: promptTitle,
            promptType: promptType,
            captureFormat: selectedMode.wireCaptureFormat,
            sharedSeed: sharedSeed
        )
        self.currentSession = created
        return created
    }

    func recordLocalTogetherShot(
        session: SharedSessionPayload,
        localCaptureId: String,
        sanitizedJPEG: Data,
        revealDelaySeconds: Int?
    ) async {
        let slot: String? = if session.captureFormat == "halfFrame" {
            (session.initiatorUserId == cachedUserId) ? "left" : "right"
        } else {
            nil
        }
        if let task = try? await syncQueue.enqueue(
            sessionId: session.sessionId,
            localCaptureId: localCaptureId,
            sanitizedJPEG: sanitizedJPEG,
            halfFrameSlot: slot,
            revealDelaySeconds: revealDelaySeconds
        ) {
            self.syncTasks = await syncQueue.allTasks()
            _ = task
        }

        // Best-effort remote shoot + upload; if offline, queue will retry automatically
        if let updated = try? await sessionService.recordShot(sessionId: session.sessionId, localDate: Self.todayDayKey()) {
            self.currentSession = updated
        }
        let key = sessionSymmetricKey(sessionId: session.sessionId, pairingId: session.pairingId)
        self.syncTasks = await syncQueue.processPending(using: photoSyncService, encryptionKey: key)
        if let photos = try? await photoSyncService.listSessionPhotos(sessionId: session.sessionId) {
            self.sessionPhotos = photos
        }
    }

    func isRevealAllowed(session: SharedSessionPayload, now: Date = Date()) -> Bool {
        guard session.userAShotAt != nil && session.userBShotAt != nil else { return false }
        guard !sessionPhotos.isEmpty else { return false }
        return sessionPhotos.allSatisfy { photo in
            guard photo.downloadAllowed else { return false }
            let revealDate = isoFractional.date(from: photo.revealAt) ?? isoFallback.date(from: photo.revealAt)
            return (revealDate ?? .distantFuture) <= now
        }
    }

    func sessionUIState() -> TogetherSessionUIState {
        guard let session = currentSession else { return .idle }
        if session.status == "expired" { return .cancelled }
        let isInitiator = (session.initiatorUserId == cachedUserId)
        let myShot = isInitiator ? session.userAShotAt : session.userBShotAt
        let partnerShot = isInitiator ? session.userBShotAt : session.userAShotAt
        let hasPendingUpload = syncTasks.contains { $0.sessionId == session.sessionId && $0.state != .completed && $0.state != .cancelled }
        let hasFailedUpload = syncTasks.contains { $0.sessionId == session.sessionId && ($0.state == .failed || $0.state == .retryScheduled) }

        if hasFailedUpload { return .syncFailed }
        if hasPendingUpload { return .uploading }
        if myShot != nil && partnerShot == nil { return .waitingForPartner }
        if myShot != nil && partnerShot != nil {
            return isRevealAllowed(session: session) ? .readyToReveal : .developing
        }
        return session.status == "waiting_partner" ? .awaitingPartner : .active
    }

    // MARK: - Phase 9 Same-Day Join, Selection & Cadence

    static func isLocallyEligibleToday(
        hasShotToday: Bool,
        hasConfirmedPersonalPrompt: Bool,
        hasActiveAcrossTimeWork: Bool
    ) -> Bool {
        !hasShotToday && !hasConfirmedPersonalPrompt && !hasActiveAcrossTimeWork
    }

    func availableSelectionModes() -> [TogetherSelectionMode] {
        selectedMode == .twoHalves
            ? [.threeChoice, .random, .free, .pickForPartner]
            : [.threeChoice, .random, .free]
    }

    func selectCaptureMode(_ mode: TogetherCaptureMode) {
        if isCaptureFormatLocked {
            statusBanner = "今日摄影形式已确定。"
            return
        }
        draftCaptureFormat = mode
        selectedMode = mode
        captureSchedule = .sameDay
        if selectionMode == .pickForPartner && mode == .samePrompt {
            selectionMode = .threeChoice
        }
    }

    func selectCaptureSchedule(_ schedule: CaptureSchedule) {
        guard selectedMode != .samePrompt else {
            captureSchedule = .sameDay
            return
        }
        captureSchedule = schedule
    }

    func loadOrCreateDayContext() async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            await retryPendingResetIfNeeded()
            await retryPendingShootIfNeeded()
            let ctx = try await sessionService.getOrCreateDayContext(
                date: Self.todayDayKey(),
                timezone: TimeZone.current.identifier,
                format: selectedMode.wireCaptureFormat,
                schedule: captureSchedule.rawValue
            )
            applyTogetherSessionIfNewer(ctx)
            await syncTogetherSessionPhotos(ctx)
        } catch let apiError as APIError {
            if case .httpStatus(let statusCode, _, _, _) = apiError,
               statusCode == 409 {
                if let latestPairing = try? await pairingService.fetchStatus() {
                    applyPairingStatus(latestPairing)
                }
            }
            errorMessage = apiError.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func canShootTogether(for dayKey: String) -> Bool {
        guard isPaired, let ts = togetherSession, ts.sessionDate == dayKey else { return false }
        if ts.status == "expired" || ts.status == "cancelled" { return false }
        let myIsA = (ts.userAId == cachedUserId)
        let myShotAt = myIsA ? ts.userAShotAt : ts.userBShotAt
        let syncRec = (shutterSyncRecord?.dayKey == dayKey) ? shutterSyncRecord : nil
        if syncRec?.needsSync == true && syncRec?.phase == .withdrawn {
            // Locally withdrawn and waiting to sync with server; allow local re-shoot.
        } else if syncRec?.needsSync == true && syncRec?.phase == .consumed {
            return false
        } else {
            let pendingResetMatches = UserDefaults.standard.string(forKey: pendingResetSessionKey) == ts.sessionId
            let pendingShootMatches = UserDefaults.standard.string(forKey: pendingShootSessionKey) == ts.sessionId
            if myShotAt != nil && (!pendingResetMatches || pendingShootMatches) { return false }
        }
        if ts.selectionMode == "chooseOneOfThree" && ts.selectionLockedAt == nil {
            return false
        }
        return true
    }

    func makeCaptureContextSnapshot(
        dayKey: String,
        captureFormat: String,
        capturedAt: Date,
        personalRevealAt: Date
    ) -> CaptureContextSnapshot? {
        guard isPaired, let ts = togetherSession, ts.sessionDate == dayKey else { return nil }
        guard let resolved = ts.myResolvedPrompt else { return nil }
        let assignment = currentAssignment()
        let myIsA = (ts.userAId == cachedUserId)
        let myAssign = ts.assignments?.first(where: { $0.userId == cachedUserId })
        let idx = myAssign?.assignmentIndex ?? (myIsA ? 0 : 1)
        return CaptureContextSnapshot(
            schemaVersion: 1,
            dayKey: dayKey,
            scope: "together",
            promptId: resolved.promptId,
            promptTitle: resolved.promptTitle,
            englishTitle: resolved.englishTitle,
            promptType: resolved.promptType,
            catalogVersion: resolved.catalogVersion,
            visualSeed: resolved.visualSeed,
            firstPrompt: resolved.firstPrompt,
            secondPrompt: resolved.secondPrompt,
            colorHexA: resolved.colorHexA,
            colorHexB: resolved.colorHexB,
            captureFormat: ts.captureFormat,
            captureSchedule: ts.captureSchedule ?? "sameDay",
            inspirationMode: ts.selectionMode,
            pairingId: ts.pairingId,
            sessionId: ts.sessionId,
            assignmentIndex: idx,
            assignedPrompt: assignment?.myPrompt ?? resolved.promptTitle,
            assignedColor: assignment?.myColorHex ?? resolved.colorHexA,
            frameIndex: myAssign?.frameIndex ?? idx,
            exposureIndex: myAssign?.exposureIndex ?? idx,
            capturedAt: capturedAt,
            personalRevealAt: personalRevealAt
        )
    }

    func recordLocalTogetherCapture(
        sessionId: String,
        pairingId: String,
        assignmentIndex: Int?,
        captureFormat: String,
        localCaptureId: String,
        jpegData: Data,
        revealDelaySeconds: Int?,
        renderMeta: String? = nil
    ) async {
        let slot: String? = if captureFormat == "halfFrame" {
            (assignmentIndex == 0) ? "left" : "right"
        } else {
            nil
        }
        let uprightData = TogetherArtworkComposer.normalizeUprightJPEG(jpegData)
        if let _ = try? await syncQueue.enqueue(
            sessionId: sessionId,
            pairingId: pairingId,
            uploaderUserId: cachedUserId,
            assignmentIndex: assignmentIndex,
            localCaptureId: localCaptureId,
            sanitizedJPEG: uprightData,
            halfFrameSlot: slot,
            revealDelaySeconds: revealDelaySeconds,
            renderMeta: renderMeta
        ) {
            self.syncTasks = await syncQueue.allTasks()
        }
        UserDefaults.standard.set(sessionId, forKey: pendingShootSessionKey)
        saveShutterSyncRecord(
            TogetherShutterSyncRecord(
                dayKey: togetherSession?.sessionDate ?? Self.todayDayKey(),
                sessionId: sessionId,
                phase: .consumed,
                needsSync: true,
                updatedAtEpochMillis: Int64(Date().timeIntervalSince1970 * 1000)
            )
        )
        _ = try? await identityManager.validAccessToken()
        await retryPendingResetIfNeeded()
        await retryPendingShootIfNeeded()
        if let ts = togetherSession, ts.sessionId == sessionId {
            Task { @MainActor in
                await self.syncTogetherSessionPhotos(ts)
            }
        }
    }

    private func retryPendingResetIfNeeded() async {
        let rec = shutterSyncRecord
        let pendingDayKey = (rec?.phase == .withdrawn && rec?.needsSync == true) ? rec?.dayKey : nil
        var pendingSessionId = UserDefaults.standard.string(forKey: pendingResetSessionKey) ?? rec?.sessionId
        if (pendingSessionId == nil || pendingSessionId?.isEmpty == true), let pendingDayKey {
            pendingSessionId = (try? await sessionService.fetchCurrentTogether(date: pendingDayKey))?.sessionId
        }
        guard let targetSessionId = pendingSessionId, !targetSessionId.isEmpty else { return }
        do {
            let updated = try await sessionService.resetTogetherShutter(sessionId: targetSessionId)
            UserDefaults.standard.removeObject(forKey: pendingResetSessionKey)
            if shutterSyncRecord?.phase == .withdrawn {
                saveShutterSyncRecord(
                    TogetherShutterSyncRecord(
                        dayKey: updated.sessionDate,
                        sessionId: updated.sessionId,
                        phase: .unconsumed,
                        needsSync: false,
                        updatedAtEpochMillis: Int64(Date().timeIntervalSince1970 * 1000)
                    )
                )
            }
            applyTogetherSessionIfNewer(updated)
        } catch let apiError as APIError {
            if case .httpStatus(let code, _, _, _) = apiError, code == 404 || code == 409 || code == 410 {
                UserDefaults.standard.removeObject(forKey: pendingResetSessionKey)
                if shutterSyncRecord?.phase == .withdrawn {
                    saveShutterSyncRecord(nil)
                }
            }
        } catch {
            // Keep pendingResetSessionKey / shutterSyncRecord for next async sync attempt without blocking UI.
        }
    }

    private func retryPendingShootIfNeeded() async {
        guard let pendingSessionId = UserDefaults.standard.string(forKey: pendingShootSessionKey),
              !pendingSessionId.isEmpty else { return }
        do {
            let updated = try await sessionService.shootTogether(sessionId: pendingSessionId)
            UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
            if shutterSyncRecord?.phase == .consumed {
                saveShutterSyncRecord(
                    TogetherShutterSyncRecord(
                        dayKey: updated.sessionDate,
                        sessionId: updated.sessionId,
                        phase: .consumed,
                        needsSync: false,
                        updatedAtEpochMillis: Int64(Date().timeIntervalSince1970 * 1000)
                    )
                )
            }
            applyTogetherSessionIfNewer(updated)
        } catch let apiError as APIError {
            if case .httpStatus(let code, _, _, _) = apiError, code == 404 || code == 409 || code == 410 {
                UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
                if shutterSyncRecord?.phase == .consumed {
                    saveShutterSyncRecord(nil)
                }
            }
        } catch {
            // Keep pendingSessionId for next async sync attempt without blocking UI.
        }
    }

    func attachPersistence(container: ModelContainer, storage: PhotoStorageService) {
        self.attachedContainer = container
        self.attachedStorage = storage
    }

    func composeTogetherArtworkIfReady() async {
        guard isPaired, let ts = togetherSession else { return }
        let format = ts.confirmedCaptureFormat ?? ts.captureFormat
        guard format == "halfFrame" || format == "doubleExposure" else { return }
        var myId = cachedUserId
        if myId == nil, let session = await identityManager.currentSession() {
            myId = session.userId
            self.cachedUserId = session.userId
        }
        guard let myId else { return }
        if partnerPhotoData == nil, let photos = try? await photoSyncService.listSessionPhotos(sessionId: ts.sessionId) {
            self.sessionPhotos = photos
        } else if sessionPhotos.isEmpty, let photos = try? await photoSyncService.listSessionPhotos(sessionId: ts.sessionId) {
            self.sessionPhotos = photos
        }
        guard let partnerMeta = sessionPhotos.first(where: { $0.uploaderUserId != myId }),
              partnerMeta.downloadAllowed else { return }
        let fallbackKey = sessionSymmetricKey(sessionId: ts.sessionId, pairingId: ts.pairingId)
        if partnerPhotoData == nil || downloadedPartnerPhotoId != partnerMeta.photoId {
            if let downloaded = try? await photoSyncService.downloadAndDecryptPhoto(photo: partnerMeta, encryptionKey: fallbackKey) {
                self.partnerPhotoData = downloaded
                self.downloadedPartnerPhotoId = partnerMeta.photoId
            }
        }
        guard let partnerData = partnerPhotoData else { return }
        guard isComposingSessionId != ts.sessionId else { return }
        guard let storage = attachedStorage ?? (try? PhotoStorageService()) else { return }

        if let existing = TogetherArtworkComposer.manifest(forSessionId: ts.sessionId),
           (try? await storage.image(named: existing.composedOriginalName, thumbnail: false)) != nil {
            let myIsA = (ts.userAId == myId)
            let myIdx = ts.assignments?.first(where: { $0.userId == myId })?.assignmentIndex ?? (myIsA ? 0 : 1)
            let myPhotoMeta = sessionPhotos.first(where: { $0.uploaderUserId == myId })?.renderMeta
            let incoming01 = (myIdx == 0) ? myPhotoMeta : partnerMeta.renderMeta
            let incoming02 = (myIdx == 0) ? partnerMeta.renderMeta : myPhotoMeta
            let needsMetaBackfill =
                (TogetherPhotoRenderMeta.decode(from: existing.role01RenderMeta) == nil &&
                 TogetherPhotoRenderMeta.decode(from: incoming01) != nil) ||
                (TogetherPhotoRenderMeta.decode(from: existing.role02RenderMeta) == nil &&
                 TogetherPhotoRenderMeta.decode(from: incoming02) != nil)
            if !needsMetaBackfill {
                if let container = attachedContainer {
                    let repo = ArtworkRepository(context: container.mainContext)
                    if let art = try? repo.record(for: ts.sessionDate),
                       art.originalName != existing.composedOriginalName {
                        art.originalName = existing.composedOriginalName
                        art.thumbnailName = existing.composedThumbnailName
                        try? container.mainContext.save()
                    }
                }
                self.composedManifest = existing
                return
            }
        }

        // Resolve my original photo bytes from pending/completed upload task, local Artwork, or server fallback.
        var myData: Data?
        if let myTask = syncTasks.first(where: { $0.sessionId == ts.sessionId }),
           let bytes = try? Data(contentsOf: URL(fileURLWithPath: myTask.localFilePath)) {
            myData = bytes
        }
        if myData == nil, let container = attachedContainer {
            let dayKey = ts.sessionDate
            let repo = ArtworkRepository(context: container.mainContext)
            if let art = try? repo.record(for: dayKey),
               let bytes = try? await storage.image(named: art.originalName, thumbnail: false) {
                myData = bytes
            }
        }
        if myData == nil,
           let myMeta = sessionPhotos.first(where: { $0.uploaderUserId == myId && $0.downloadAllowed }),
           let downloadedMine = try? await photoSyncService.downloadAndDecryptPhoto(photo: myMeta, encryptionKey: fallbackKey) {
            myData = downloadedMine
        }
        guard let myOriginalData = myData else {
            NSLog("[TogetherComposer] missing myOriginalData for session %@", ts.sessionId)
            return
        }

        var myRenderMeta: String? = sessionPhotos.first(where: { $0.uploaderUserId == myId })?.renderMeta
        if myRenderMeta == nil, let container = attachedContainer {
            let repo = ArtworkRepository(context: container.mainContext)
            if let art = try? repo.record(for: ts.sessionDate) {
                let adj = art.adjustmentsData.flatMap { try? JSONDecoder().decode(ImageAdjustments.self, from: $0) }
                myRenderMeta = TogetherPhotoRenderMeta(
                    filmPresetId: adj?.filmProfileID,
                    renderSeed: adj?.filmSeed ?? 1,
                    seasonalParams: adj?.developmentSnapshot?.resolvedRenderParameters
                ).encodeCompactJSON()
            }
        }
        let partnerRenderMeta = partnerMeta.renderMeta

        isComposingSessionId = ts.sessionId
        defer { isComposingSessionId = nil }
        do {
            guard let manifest = try await TogetherArtworkComposer.composeIfReady(
                session: ts,
                myUserId: myId,
                myOriginalData: myOriginalData,
                partnerOriginalData: partnerData,
                myRenderMeta: myRenderMeta,
                partnerRenderMeta: partnerRenderMeta,
                storage: storage
            ) else { return }

            if let container = attachedContainer {
                let dayKey = ts.sessionDate
                let repo = ArtworkRepository(context: container.mainContext)
                if let art = try? repo.record(for: dayKey) {
                    art.originalName = manifest.composedOriginalName
                    art.thumbnailName = manifest.composedThumbnailName
                    try? container.mainContext.save()
                    UserDefaults.standard.set(manifest.composedOriginalName, forKey: "luminous_together_composed_orig_\(ts.sessionId)")
                }
            }
            self.composedManifest = manifest
        } catch {
            NSLog("[TogetherComposer] compose failed: %@", error.localizedDescription)
        }
    }

    func syncTogetherSessionPhotos(_ ts: TogetherSessionPayload) async {
        _ = try? await identityManager.validAccessToken()
        await retryPendingResetIfNeeded()
        await retryPendingShootIfNeeded()
        let activePairing = pairingStatus?.pairingId
        let fallbackKey = sessionSymmetricKey(sessionId: ts.sessionId, pairingId: ts.pairingId)
        self.syncTasks = await syncQueue.processPending(
            using: photoSyncService,
            encryptionKey: fallbackKey,
            activePairingId: activePairing,
            keyForTask: { [weak self] task in
                let pid = task.pairingId ?? ts.pairingId
                return self?.sessionSymmetricKey(sessionId: task.sessionId, pairingId: pid) ?? fallbackKey
            }
        )
        if let photos = try? await photoSyncService.listSessionPhotos(sessionId: ts.sessionId) {
            self.sessionPhotos = photos
            var myId = cachedUserId
            if myId == nil, let session = await identityManager.currentSession() {
                myId = session.userId
                self.cachedUserId = session.userId
            }
            if let myId {
                let myShot = (ts.userAId == myId) ? (ts.userAShotAt != nil) : (ts.userBShotAt != nil)
                let myUploaded = photos.contains { $0.uploaderUserId == myId }
                let hasActiveTask = self.syncTasks.contains {
                    $0.sessionId == ts.sessionId && ($0.state == .pending || $0.state == .retryScheduled || $0.state == .uploading)
                }
                if myShot && !myUploaded && !hasActiveTask,
                   let container = attachedContainer,
                   let storage = attachedStorage ?? (try? PhotoStorageService()) {
                    let repo = ArtworkRepository(context: container.mainContext)
                    if let art = try? repo.record(for: ts.sessionDate),
                       let rawBytes = try? await storage.image(named: art.originalName, thumbnail: false) {
                        let uprightData = TogetherArtworkComposer.normalizeUprightJPEG(rawBytes)
                        let adj = art.adjustmentsData.flatMap { try? JSONDecoder().decode(ImageAdjustments.self, from: $0) }
                        let renderMeta = TogetherPhotoRenderMeta(
                            filmPresetId: adj?.filmProfileID,
                            renderSeed: adj?.filmSeed ?? 1,
                            seasonalParams: adj?.developmentSnapshot?.resolvedRenderParameters
                        ).encodeCompactJSON()
                        let format = ts.confirmedCaptureFormat ?? ts.captureFormat
                        let myIdx = ts.assignments?.first(where: { $0.userId == myId })?.assignmentIndex ?? (ts.userAId == myId ? 0 : 1)
                        let slot: String? = (format == "halfFrame") ? (myIdx == 0 ? "left" : "right") : nil
                        let delay = max(0, Int(art.revealAt.timeIntervalSince(art.capturedAt)))
                        if let _ = try? await syncQueue.enqueue(
                            sessionId: ts.sessionId,
                            pairingId: ts.pairingId,
                            uploaderUserId: myId,
                            assignmentIndex: myIdx,
                            localCaptureId: ts.sessionDate,
                            sanitizedJPEG: uprightData,
                            halfFrameSlot: slot,
                            revealDelaySeconds: delay,
                            renderMeta: renderMeta
                        ) {
                            self.syncTasks = await syncQueue.processPending(
                                using: photoSyncService,
                                encryptionKey: fallbackKey,
                                activePairingId: activePairing,
                                keyForTask: { [weak self] task in
                                    let pid = task.pairingId ?? ts.pairingId
                                    return self?.sessionSymmetricKey(sessionId: task.sessionId, pairingId: pid) ?? fallbackKey
                                }
                            )
                        }
                    }
                }
            }
            if let myId {
                if let partnerPhoto = photos.first(where: { $0.uploaderUserId != myId && $0.downloadAllowed }) {
                    if (downloadedPartnerPhotoId != partnerPhoto.photoId || partnerPhotoData == nil),
                       let downloaded = try? await photoSyncService.downloadAndDecryptPhoto(photo: partnerPhoto, encryptionKey: fallbackKey) {
                        self.partnerPhotoData = downloaded
                        self.downloadedPartnerPhotoId = partnerPhoto.photoId
                    }
                } else {
                    self.partnerPhotoData = nil
                    self.downloadedPartnerPhotoId = nil
                    if let existingManifest = TogetherArtworkComposer.manifest(forSessionId: ts.sessionId) {
                        var restoredArtwork = false
                        if let storage = attachedStorage ?? (try? PhotoStorageService()),
                           let myRaw = TogetherArtworkComposer.loadMyOriginalFrameData(
                               manifest: existingManifest,
                               session: ts,
                               myUserId: myId
                           ),
                           let restored = try? await storage.save(data: myRaw),
                           let container = attachedContainer {
                            let repo = ArtworkRepository(context: container.mainContext)
                            if let art = try? repo.record(for: ts.sessionDate) {
                                art.originalName = restored.originalName
                                art.thumbnailName = restored.thumbnailName
                                if (try? container.mainContext.save()) != nil {
                                    restoredArtwork = true
                                    self.lastArtworkRestoreToken = UUID()
                                }
                            }
                        }
                        if restoredArtwork || attachedContainer == nil {
                            TogetherArtworkComposer.clearManifest(forSessionId: ts.sessionId, dayKey: ts.sessionDate)
                            self.composedManifest = nil
                        }
                    } else if let container = attachedContainer,
                              let storage = attachedStorage ?? (try? PhotoStorageService()) {
                        let repo = ArtworkRepository(context: container.mainContext)
                        let composedKey = "luminous_together_composed_orig_\(ts.sessionId)"
                        let healedKey = "luminous_together_healed_\(ts.sessionId)_\(ts.revision)"
                        if let art = try? repo.record(for: ts.sessionDate),
                           !UserDefaults.standard.bool(forKey: healedKey),
                           (UserDefaults.standard.string(forKey: composedKey) == art.originalName ||
                            (ts.captureFormat == "doubleExposure" || ts.captureFormat == "halfFrame")),
                           let myMeta = photos.first(where: { $0.uploaderUserId == myId && $0.downloadAllowed }),
                           let myRaw = try? await photoSyncService.downloadAndDecryptPhoto(photo: myMeta, encryptionKey: fallbackKey),
                           let restored = try? await storage.save(data: myRaw) {
                            art.originalName = restored.originalName
                            art.thumbnailName = restored.thumbnailName
                            try? container.mainContext.save()
                            UserDefaults.standard.removeObject(forKey: composedKey)
                            UserDefaults.standard.set(true, forKey: healedKey)
                            self.composedManifest = nil
                            self.lastArtworkRestoreToken = UUID()
                        }
                    }
                }
            }
            await composeTogetherArtworkIfReady()
        }
    }

    func resetMyTogetherShutter(for dayKey: String) async throws {
        guard isPaired else { return }
        let cached = (togetherSession?.sessionDate == dayKey) ? togetherSession : nil
        do {
            _ = try await identityManager.validAccessToken()
            let session: TogetherSessionPayload? = if let ts = cached {
                ts
            } else {
                try await sessionService.fetchCurrentTogether(date: dayKey)
            }
            guard let ts = session else { return }
            await syncQueue.removeTasks(forSessionId: ts.sessionId)
            self.syncTasks = await syncQueue.allTasks()
            if UserDefaults.standard.string(forKey: pendingShootSessionKey) == ts.sessionId {
                UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
            }
            TogetherArtworkComposer.clearManifest(forSessionId: ts.sessionId, dayKey: dayKey)
            self.composedManifest = nil
            self.statusBanner = nil
            self.sharedArtworks = self.sharedArtworks.filter { $0.sessionId != ts.sessionId }
            let updated = try await sessionService.resetTogetherShutter(sessionId: ts.sessionId)
            if UserDefaults.standard.string(forKey: pendingResetSessionKey) == ts.sessionId {
                UserDefaults.standard.removeObject(forKey: pendingResetSessionKey)
            }
            saveShutterSyncRecord(
                TogetherShutterSyncRecord(
                    dayKey: dayKey,
                    sessionId: ts.sessionId,
                    phase: .unconsumed,
                    needsSync: false,
                    updatedAtEpochMillis: Int64(Date().timeIntervalSince1970 * 1000)
                )
            )
            applyTogetherSessionIfNewer(updated)
            await syncTogetherSessionPhotos(updated)
        } catch {
            if let apiError = error as? APIError,
               case .httpStatus(let code, _, _, _) = apiError,
               code >= 400 && code < 500 && code != 401 && code != 408 && code != 429 {
                throw error
            }
            // Transient network/auth error: persist WITHDRAWN shutter state even if cached session is nil (e.g. cold restart offline).
            if let ts = cached {
                UserDefaults.standard.set(ts.sessionId, forKey: pendingResetSessionKey)
                if UserDefaults.standard.string(forKey: pendingShootSessionKey) == ts.sessionId {
                    UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
                }
                await syncQueue.removeTasks(forSessionId: ts.sessionId)
                self.syncTasks = await syncQueue.allTasks()
                TogetherArtworkComposer.clearManifest(forSessionId: ts.sessionId, dayKey: dayKey)
                self.composedManifest = nil
                self.statusBanner = nil
                self.sharedArtworks = self.sharedArtworks.filter { $0.sessionId != ts.sessionId }
            }
            saveShutterSyncRecord(
                TogetherShutterSyncRecord(
                    dayKey: dayKey,
                    sessionId: cached?.sessionId,
                    phase: .withdrawn,
                    needsSync: true,
                    updatedAtEpochMillis: Int64(Date().timeIntervalSince1970 * 1000)
                )
            )
            return
        }
    }

    func resetTogetherPrompt(for dayKey: String) async throws {
        guard isPaired else { return }
        _ = try await identityManager.validAccessToken()
        let session: TogetherSessionPayload? = if let ts = togetherSession, ts.sessionDate == dayKey {
            ts
        } else {
            try await sessionService.fetchCurrentTogether(date: dayKey)
        }
        guard let ts = session else { return }
        let remotePhotos = (try? await photoSyncService.listSessionPhotos(sessionId: ts.sessionId)) ?? sessionPhotos
        if ts.userAShotAt != nil || ts.userBShotAt != nil || !remotePhotos.isEmpty {
            throw NSError(
                domain: "TogetherCoordinator",
                code: 409,
                userInfo: [NSLocalizedDescriptionKey: "需双方快门均重置后，才可重置今日共同主题。"]
            )
        }
        TogetherArtworkComposer.clearManifest(forSessionId: ts.sessionId, dayKey: dayKey)
        self.composedManifest = nil
        self.statusBanner = nil
        let updated = try await sessionService.resetTogetherPrompt(sessionId: ts.sessionId)
        applyTogetherSessionIfNewer(updated)
    }

    func confirmFirstWins(choiceId: String?) async {
        guard let session = togetherSession else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            let chosenMode = effectiveCaptureFormat
            let updated = try await sessionService.confirmFirstWins(
                sessionId: session.sessionId,
                choiceId: choiceId,
                format: chosenMode.wireCaptureFormat,
                schedule: CaptureSchedule.sameDay.rawValue,
                expectedRevision: session.revision,
                idempotencyKey: "confirm-\(session.sessionId)-\(choiceId ?? "auto")"
            )
            if updated.alreadyConfirmed == true {
                let lockedMode = Self.modeFromWire(updated.confirmedCaptureFormat ?? updated.captureFormat)
                if let title = updated.myResolvedPrompt?.promptTitle, !title.isEmpty {
                    statusBanner = "对方选定了「\(title)」· \(lockedMode == .samePrompt ? "单幅" : lockedMode.title)"
                } else {
                    statusBanner = "今日灵感与摄影形式已确定。"
                }
            } else {
                statusBanner = nil
            }
            applyTogetherSessionIfNewer(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func lockCaptureFormatForFirstShotIfNeeded() async throws {
        guard isPaired, let session = togetherSession else { return }
        if session.captureFormatLocked == true { return }
        _ = try await identityManager.validAccessToken()
        let updated = try await sessionService.confirmFirstWins(
            sessionId: session.sessionId,
            choiceId: nil,
            format: effectiveCaptureFormat.wireCaptureFormat,
            schedule: CaptureSchedule.sameDay.rawValue,
            expectedRevision: session.revision,
            idempotencyKey: "lockfmt-\(session.sessionId)"
        )
        applyTogetherSessionIfNewer(updated)
    }

    func updateTogetherInspirationMode(_ mode: TogetherInspirationMode) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            let pref = try await sessionService.updatePreferences(inspirationMode: mode.rawValue)
            self.togetherPreferences = pref
            self.togetherInspirationMode = mode
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func currentAssignment() -> ResolvedPromptAssignment? {
        guard let ts = togetherSession, let resolved = ts.myResolvedPrompt else { return nil }
        let sched = CaptureSchedule(rawValue: ts.captureSchedule ?? "sameDay") ?? captureSchedule
        return PromptAssignmentResolver.resolve(
            candidate: resolved,
            schedule: sched,
            userAId: ts.userAId,
            userBId: ts.userBId,
            currentUserId: cachedUserId,
            roleTurn: ts.roleTurn ?? togetherPreferences?.roleTurn ?? "A"
        )
    }

    func eligibilityBanner(localEligible: Bool) -> TogetherEligibilityBanner {
        guard localEligible else { return .startTomorrow }
        guard let session = togetherSession else { return .waitingConfirmation }
        switch session.eligibilitySummary {
        case "ready_today": return .startToday
        case "schedule_next_day": return .startTomorrow
        default: return .waitingConfirmation
        }
    }

    func applyTogetherSessionIfNewer(_ incoming: TogetherSessionPayload) {
        guard isPaired, let activePairing = pairingStatus?.pairingId, incoming.pairingId == activePairing else { return }
        let today = Self.todayDayKey()
        if incoming.sessionDate != today && incoming.captureSchedule != "acrossDays" {
            if togetherSession?.sessionDate != today {
                togetherSession = nil
            }
            return
        }
        let current = togetherSession
        if let current, current.sessionId == incoming.sessionId, incoming.revision < current.revision {
            return
        }
        let myId = cachedUserId
        let isA = (incoming.userAId == myId)
        let partnerShotBefore = isA ? (current?.userBShotAt != nil) : (current?.userAShotAt != nil)
        let partnerShotNow = isA ? (incoming.userBShotAt != nil) : (incoming.userAShotAt != nil)
        let lockedFormatNow = (incoming.captureFormatLocked == true)
        let lockedFormatBefore = (current?.captureFormatLocked == true)
        if lockedFormatNow {
            let syncedMode = Self.modeFromWire(incoming.confirmedCaptureFormat ?? incoming.captureFormat)
            self.selectedMode = syncedMode
        } else if lockedFormatBefore {
            self.selectedMode = .samePrompt
            self.composedManifest = nil
            self.partnerPhotoData = nil
            self.downloadedPartnerPhotoId = nil
            self.sessionPhotos = []
            TogetherArtworkComposer.clearManifest(forSessionId: incoming.sessionId, dayKey: incoming.sessionDate)
        }
        let lastPartnerShotKey = "luminous_together_last_partner_shot_session"
        let persistedPartnerShot = UserDefaults.standard.string(forKey: lastPartnerShotKey) == incoming.sessionId
        let hadPartnerShot = partnerShotBefore || persistedPartnerShot
        if partnerShotNow {
            UserDefaults.standard.set(incoming.sessionId, forKey: lastPartnerShotKey)
        } else if persistedPartnerShot {
            UserDefaults.standard.removeObject(forKey: lastPartnerShotKey)
        }
        if lockedFormatBefore && !lockedFormatNow {
            UserDefaults.standard.removeObject(forKey: lastPartnerShotKey)
            statusBanner = "今日共同主题已重置，请重新选择。"
        } else if partnerShotNow && !partnerShotBefore {
            statusBanner = "对方已完成今日拍摄"
        } else if !partnerShotNow && hadPartnerShot {
            statusBanner = "对方已撤回今日拍摄"
        } else if (lockedFormatNow && !lockedFormatBefore && incoming.selectedByUserId != myId) ||
                    (incoming.selectedByUserId != nil &&
                     incoming.selectedByUserId != myId &&
                     current?.selectedByUserId != incoming.selectedByUserId) {
            let lockedMode = Self.modeFromWire(incoming.confirmedCaptureFormat ?? incoming.captureFormat)
            let modeLabel = lockedMode == .samePrompt ? "单幅" : lockedMode.title
            if let title = incoming.myResolvedPrompt?.promptTitle, !title.isEmpty {
                statusBanner = "对方选定了「\(title)」· \(modeLabel)"
            } else {
                statusBanner = "今日灵感与摄影形式已确定。"
            }
        }
        togetherSession = incoming
        if let encoded = try? JSONEncoder().encode(incoming) {
            UserDefaults.standard.set(encoded, forKey: togetherSessionCacheKey)
        }
    }

    func startOrJoinTogetherSession(localEligible: Bool, scheduleNextDayIfIneligible: Bool = true) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            let sched = localEligible ? "today" : (scheduleNextDayIfIneligible ? "next_day" : "today")
            let dateKey = localEligible ? Self.todayDayKey() : Self.tomorrowDayKey()
            let effectiveSelMode = (selectedMode == .samePrompt && selectionMode == .pickForPartner) ? .threeChoice : selectionMode
            let res = try await sessionService.createTogetherSession(
                sessionDate: dateKey,
                timezone: TimeZone.current.identifier,
                captureFormat: selectedMode.wireCaptureFormat,
                selectionMode: effectiveSelMode.rawValue,
                scheduleKind: sched,
                eligible: localEligible
            )
            applyTogetherSessionIfNewer(res)
            if let cad = try? await sessionService.getCadence() {
                self.cadenceState = cad
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func submitTogetherChoice(_ choiceId: String) async {
        guard let session = togetherSession else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            let updated = try await sessionService.submitSelection(
                sessionId: session.sessionId,
                choiceId: choiceId,
                expectedRevision: session.revision
            )
            applyTogetherSessionIfNewer(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func cancelTogetherSession() async {
        guard let session = togetherSession else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            let updated = try await sessionService.cancelTogetherSession(sessionId: session.sessionId)
            applyTogetherSessionIfNewer(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func withdrawTogetherSession() async {
        guard let session = togetherSession else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            let updated = try await sessionService.withdrawTogetherSession(sessionId: session.sessionId)
            applyTogetherSessionIfNewer(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func proposeOrConfirmCadence(_ mode: TogetherCadenceMode, weekday: Int? = nil, confirm: Bool = false) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            _ = try await identityManager.validAccessToken()
            self.cadenceState = try await sessionService.updateCadence(
                cadenceMode: mode.rawValue,
                weekday: weekday,
                confirm: confirm
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private static func tomorrowDayKey() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        return f.string(from: tomorrow)
    }

    private func applyPairingStatus(_ payload: PairingStatusPayload) {
        self.pairingStatus = payload
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: pairingCacheKey)
        }
        switch payload.status {
        case "active":
            self.relationshipState = .paired
            self.isTogetherScope = true
        case "pending":
            self.relationshipState = .invitationPending
            self.isTogetherScope = false
        case "none", "dissolved":
            self.relationshipState = .unpaired
            self.isTogetherScope = false
            self.togetherSession = nil
            self.partnerPhotoData = nil
            self.downloadedPartnerPhotoId = nil
            self.sessionPhotos = []
            self.statusBanner = nil
        default:
            self.relationshipState = .unpaired
            self.isTogetherScope = false
        }
    }

    private func sessionSymmetricKey(sessionId: String, pairingId: String) -> SymmetricKey {
        let seed = "\(sessionKeySeedPrefix)\(pairingId):\(sessionId)"
        let digest = SHA256.hash(data: Data(seed.utf8))
        return SymmetricKey(data: digest)
    }

    private static func todayDayKey() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
