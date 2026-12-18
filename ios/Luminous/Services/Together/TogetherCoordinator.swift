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

enum TogetherPendingOpType: String, Codable, Sendable {
    case shoot
    case resetShutter
}

struct TogetherPendingOp: Codable, Sendable, Equatable {
    let operationId: String
    let operationType: TogetherPendingOpType
    let pairingId: String
    let sessionId: String
    let userId: String
    let dayKey: String
    let expectedRevision: Int64?
    let captureFormat: String?
    let captureFailed: Bool
    let createdAtEpochMillis: Int64
    var retryCount: Int
    var nextRetryAtEpochMillis: Int64
}

enum TogetherParticipantProgress: String, Sendable, Equatable {
    case unknown
    case available
    case captured
    case syncing
    case uploaded
    case developing
    case revealed
    case withdrawPending
    case failed
    case unavailable
}

struct TogetherProgressSnapshot: Sendable, Equatable {
    let myProgress: TogetherParticipantProgress
    let partnerProgress: TogetherParticipantProgress
    let myName: String
    let partnerName: String
    let myChromaHex: String?
    let partnerChromaHex: String?
    let finalRevealAt: Date?
    let myShotAt: Date?
    let partnerShotAt: Date?
    let isStale: Bool
    let isRevealed: Bool
    let statusHint: String?
}

enum TogetherProgressResolver {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoFallback = ISO8601DateFormatter()

    static func parseISO(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return isoFractional.date(from: raw) ?? isoFallback.date(from: raw)
    }

    static func resolve(
        session: TogetherSessionPayload?,
        myUserId: String?,
        myName: String,
        partnerName: String,
        localShutterConsumed: Bool,
        shutterRecord: TogetherShutterSyncRecord?,
        pendingOps: [TogetherPendingOp],
        syncTasks: [PhotoSyncTask],
        sessionPhotos: [SharedPhotoPayload],
        partnerPhotoAvailable: Bool,
        myChromaHex: String?,
        partnerChromaHex: String?,
        isStale: Bool,
        now: Date = Date()
    ) -> TogetherProgressSnapshot {
        guard let ts = session else {
            let hasWithdraw = pendingOps.contains { $0.operationType == .resetShutter } ||
                (shutterRecord?.needsSync == true && shutterRecord?.phase == .withdrawn)
            let myProg: TogetherParticipantProgress = hasWithdraw ? .withdrawPending : (localShutterConsumed ? .captured : .available)
            return TogetherProgressSnapshot(
                myProgress: myProg,
                partnerProgress: .unknown,
                myName: myName,
                partnerName: partnerName,
                myChromaHex: nil,
                partnerChromaHex: nil,
                finalRevealAt: nil,
                myShotAt: nil,
                partnerShotAt: nil,
                isStale: isStale,
                isRevealed: false,
                statusHint: isStale ? "暂未同步。" : nil
            )
        }

        let isA = (ts.userAId == myUserId)
        let myShotDate = parseISO(isA ? ts.userAShotAt : ts.userBShotAt)
        let partnerShotDate = parseISO(isA ? ts.userBShotAt : ts.userAShotAt)
        let hasPendingWithdraw = pendingOps.contains { $0.operationType == .resetShutter && $0.sessionId == ts.sessionId }
        let hasPendingShoot = pendingOps.contains { $0.operationType == .shoot && $0.sessionId == ts.sessionId }
        let hasActiveUpload = syncTasks.contains {
            $0.sessionId == ts.sessionId && ($0.state == .pending || $0.state == .uploading || $0.state == .retryScheduled)
        }
        let myServerUploaded = ts.myStatus?.photoUploaded == true ||
            (myUserId != nil && sessionPhotos.contains { $0.uploaderUserId == myUserId })
        let partnerServerUploaded = ts.partnerStatus?.photoUploaded == true ||
            (myUserId != nil && sessionPhotos.contains { $0.uploaderUserId != myUserId })

        let myServerShot = (ts.myStatus?.shutterConsumed == true) || (myShotDate != nil)
        let partnerServerShot = (ts.partnerStatus?.shutterConsumed == true) || (partnerShotDate != nil)
        let myCaptureFailed = ts.myStatus?.captureFailed == true

        let finalRevealDate = parseISO(ts.revealStatus?.finalRevealAt) ?? {
            let dates = sessionPhotos.compactMap { parseISO($0.revealAt) }
            return dates.max()
        }()
        let mutualReady = (ts.revealStatus?.ready == true) ||
            (myServerShot && partnerServerShot && myServerUploaded && partnerServerUploaded &&
             (partnerPhotoAvailable || sessionPhotos.contains { $0.uploaderUserId != myUserId && $0.downloadAllowed }) &&
             (finalRevealDate.map { $0 <= now } ?? true))

        let myProgress: TogetherParticipantProgress
        if hasPendingWithdraw {
            myProgress = .withdrawPending
        } else if myCaptureFailed {
            myProgress = .failed
        } else if mutualReady && !hasActiveUpload && !hasPendingShoot {
            myProgress = .revealed
        } else if hasActiveUpload || hasPendingShoot {
            myProgress = .syncing
        } else if myServerUploaded && myServerShot && partnerServerUploaded && partnerServerShot {
            myProgress = .developing
        } else if myServerUploaded {
            myProgress = .uploaded
        } else if localShutterConsumed || myServerShot {
            myProgress = .captured
        } else {
            myProgress = .available
        }

        let partnerProgress: TogetherParticipantProgress
        if ts.status == "expired" || ts.status == "cancelled" {
            partnerProgress = .unavailable
        } else if mutualReady {
            partnerProgress = .revealed
        } else if myServerUploaded && myServerShot && partnerServerUploaded && partnerServerShot {
            partnerProgress = .developing
        } else if partnerServerUploaded {
            partnerProgress = .uploaded
        } else if partnerServerShot {
            partnerProgress = .captured
        } else if isStale {
            partnerProgress = .unknown
        } else {
            partnerProgress = .available
        }

        let isRevealed = (myProgress == .revealed && partnerProgress == .revealed)
        let statusHint: String? = {
            if isRevealed { return nil }
            if myProgress == .syncing { return "正在同步。" }
            if (myProgress == .uploaded || myProgress == .captured) && partnerProgress == .available {
                return "等待另一半。"
            }
            if (myProgress == .uploaded || myProgress == .captured) && partnerProgress == .captured {
                return "另一半正在路上。"
            }
            if myProgress == .developing && partnerProgress == .developing {
                if let finalRevealDate {
                    return formatRevealCaption(finalRevealDate, now: now)
                }
                return "等待显影。"
            }
            if isStale { return "暂未同步。" }
            return nil
        }()

        return TogetherProgressSnapshot(
            myProgress: myProgress,
            partnerProgress: partnerProgress,
            myName: myName,
            partnerName: partnerName,
            myChromaHex: isRevealed ? myChromaHex : nil,
            partnerChromaHex: isRevealed ? partnerChromaHex : nil,
            finalRevealAt: finalRevealDate,
            myShotAt: myShotDate,
            partnerShotAt: partnerShotDate,
            isStale: isStale,
            isRevealed: isRevealed,
            statusHint: statusHint
        )
    }

    static func formatRevealCaption(_ revealDate: Date, now: Date) -> String {
        let cal = Calendar.current
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm"
        let hhmm = timeFormatter.string(from: revealDate)
        if cal.isDate(revealDate, inSameDayAs: now) {
            return "\(hhmm) 共同显影"
        }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now),
           cal.isDate(revealDate, inSameDayAs: tomorrow) {
            return "明天 \(hhmm) 共同显影"
        }
        return "\(hhmm) 共同显影"
    }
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
    @Published private(set) var partnerDisplayData: Data?
    @Published private(set) var composedManifest: TogetherComposedManifest?
    @Published private(set) var lastArtworkRestoreToken: UUID = UUID()
    private var downloadedPartnerPhotoId: String?
    private var downloadedPartnerContentSha256: String?
    private var partnerRenderCacheKey: PartnerRenderCacheKey?
    private var isComposingSessionId: String?

    private struct PartnerRenderCacheKey: Equatable {
        let sessionId: String
        let photoId: String
        let contentSha256: String
        let renderMetaHash: String
        let filmProfileVersion: Int
        let paperTemplateVersion: Int
        let renderAlgorithmVersion: Int

        static func make(sessionId: String, photo: SharedPhotoPayload) -> PartnerRenderCacheKey {
            let meta = photo.renderMeta ?? ""
            let metaDigest = SHA256.hash(data: Data(meta.utf8))
            let metaHash = metaDigest.map { String(format: "%02x", $0) }.joined()
            return PartnerRenderCacheKey(
                sessionId: sessionId,
                photoId: photo.photoId,
                contentSha256: photo.contentSha256 ?? "",
                renderMetaHash: metaHash,
                filmProfileVersion: 2,
                paperTemplateVersion: 2,
                renderAlgorithmVersion: TogetherComposedManifest.currentComposerVersion
            )
        }
    }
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
    @Published private(set) var activePartnerBanner: PartnerEvent? = nil
    private var partnerBannerQueue: [PartnerEvent] = []
    private var bannerAutoDismissTask: Task<Void, Never>? = nil
    private let eventTracker = PartnerEventTracker()
    private var hasHydratedPairingState = false
    private var hasHydratedSessionState = false
    private var lastPairingStatusCheckAt: Date = .distantPast
    @Published var displayName: String = "L."
    @Published private(set) var userProfile: UserProfile = UserProfile()
    @Published private(set) var partnerProfile: PartnerProfile? = nil
    private let userProfileCacheKey = "luminous_user_profile_v1"
    private let pendingProfileSyncKey = "luminous_pending_profile_sync_v1"
    private let partnerProfileCacheKey = "luminous_partner_profile_v1"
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
    private let pendingOpsKey = "between_us_pending_ops_json"
    private let privacyKey = "between_us_privacy_settings_json"
    private let sessionKeySeedPrefix = "between_us_session_key_"
    private let pendingShootSessionKey = "between_us_pending_shoot_session_id"
    private let pendingResetSessionKey = "between_us_pending_reset_session_id"
    private let stagedCapturesKey = "between_us_staged_captures_json"
    private var backgroundSyncTask: Task<Void, Never>?
    private var pathMonitor: NWPathMonitor?
    private var lastNetworkSatisfied: Bool?
    private var inFlightProgressTask: Task<Void, Never>?
    private var consecutiveNetworkFailures: Int = 0
    @Published private(set) var lastSyncFailed: Bool = false
    @Published private(set) var pendingOps: [TogetherPendingOp] = []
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
        if pairingStatus != nil {
            hasHydratedPairingState = true
        }
        if togetherSession != nil {
            hasHydratedSessionState = true
        }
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
        } else if relationshipState == .invitationPending {
            await refreshAll()
        }
    }

    func enqueuePartnerEvents(_ events: [PartnerEvent]) {
        guard !events.isEmpty else { return }
        let pushManager = PushNotificationManager.shared
        for event in events {
            if pushManager.hasConsumedEvent(event.dedupeKey) { continue }
            if case .artworkReady = event.type {
                partnerBannerQueue.removeAll {
                    if case .partnerCaptured = $0.type { return true }
                    return false
                }
                if let active = activePartnerBanner, case .partnerCaptured = active.type {
                    bannerAutoDismissTask?.cancel()
                    activePartnerBanner = nil
                }
            }
            if activePartnerBanner?.dedupeKey == event.dedupeKey { continue }
            if partnerBannerQueue.contains(where: { $0.dedupeKey == event.dedupeKey }) { continue }
            pushManager.markEventConsumed(event.dedupeKey)
            partnerBannerQueue.append(event)
        }
        presentNextBannerIfIdle()
    }

    func dismissActivePartnerBanner() {
        bannerAutoDismissTask?.cancel()
        bannerAutoDismissTask = nil
        activePartnerBanner = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            self?.presentNextBannerIfIdle()
        }
    }

    private func presentNextBannerIfIdle() {
        guard activePartnerBanner == nil, !partnerBannerQueue.isEmpty else { return }
        let next = partnerBannerQueue.removeFirst()
        activePartnerBanner = next
        bannerAutoDismissTask?.cancel()
        bannerAutoDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.dismissActivePartnerBanner()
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

    private func loadPendingOps() -> [TogetherPendingOp] {
        guard let data = UserDefaults.standard.data(forKey: pendingOpsKey),
              let ops = try? JSONDecoder().decode([TogetherPendingOp].self, from: data) else {
            return []
        }
        return ops
    }

    private func savePendingOps(_ ops: [TogetherPendingOp]) {
        self.pendingOps = ops
        if ops.isEmpty {
            UserDefaults.standard.removeObject(forKey: pendingOpsKey)
        } else if let data = try? JSONEncoder().encode(ops) {
            UserDefaults.standard.set(data, forKey: pendingOpsKey)
        }
    }

    private func enqueuePendingOp(_ op: TogetherPendingOp) {
        var ops = loadPendingOps().filter {
            !($0.sessionId == op.sessionId && $0.userId == op.userId)
        }
        ops.append(op)
        savePendingOps(ops)
    }

    func recommendedPollIntervalSeconds(now: Date = Date()) -> TimeInterval {
        if relationshipState == .invitationPending {
            if consecutiveNetworkFailures > 0 {
                let steps: [TimeInterval] = [10, 20, 40, 60, 120]
                return steps[min(consecutiveNetworkFailures - 1, steps.count - 1)]
            }
            return 4
        }
        guard isPaired else { return 0 }
        if consecutiveNetworkFailures > 0 {
            let steps: [TimeInterval] = [10, 20, 40, 60, 120]
            let idx = min(consecutiveNetworkFailures - 1, steps.count - 1)
            return steps[idx]
        }
        guard let ts = togetherSession else { return 8 }
        if ts.selectionLockedAt == nil && ts.selectionMode == "chooseOneOfThree" {
            return 4
        }
        let myIsA = (ts.userAId == cachedUserId)
        let myShot = myIsA ? (ts.userAShotAt != nil) : (ts.userBShotAt != nil)
        let partnerShot = myIsA ? (ts.userBShotAt != nil) : (ts.userAShotAt != nil)
        let hasActiveUpload = syncTasks.contains {
            $0.sessionId == ts.sessionId && ($0.state == .pending || $0.state == .uploading || $0.state == .retryScheduled)
        }
        if ts.revealStatus?.ready == true && composedManifest?.dayKey == ts.sessionDate && !hasActiveUpload {
            return 30
        }
        if myShot && partnerShot && hasActiveUpload {
            return 10
        }
        if myShot || partnerShot {
            return 8
        }
        return 8
    }

    func refreshTogetherProgress() async {
        if let existing = inFlightProgressTask {
            await existing.value
            return
        }
        let task = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            defer { self.inFlightProgressTask = nil }
            let isPending = (self.relationshipState == .invitationPending)
            guard self.isPaired || isPending else { return }
            do {
                _ = try await self.identityManager.validAccessToken()
                if isPending {
                    let status = try await self.pairingService.fetchStatus()
                    self.lastPairingStatusCheckAt = Date()
                    self.consecutiveNetworkFailures = 0
                    self.lastSyncFailed = false
                    self.applyPairingStatus(status)
                    if status.status == "active" {
                        await self.refreshAll()
                    }
                    return
                }

                if Date().timeIntervalSince(self.lastPairingStatusCheckAt) >= 10 {
                    let latestPairing = try await self.pairingService.fetchStatus()
                    self.lastPairingStatusCheckAt = Date()
                    self.applyPairingStatus(latestPairing)
                    if !self.isPaired {
                        self.consecutiveNetworkFailures = 0
                        self.lastSyncFailed = false
                        return
                    }
                }

                await self.retryPendingResetIfNeeded()
                await self.retryPendingShootIfNeeded()
                let today = Self.todayDayKey()
                let prevRevision = self.togetherSession?.revision
                let prevPartnerUploaded = self.togetherSession?.partnerStatus?.photoUploaded
                let prevRevealReady = self.togetherSession?.revealStatus?.ready
                if let ts = try await self.sessionService.fetchCurrentTogether(date: today) {
                    self.consecutiveNetworkFailures = 0
                    self.lastSyncFailed = false
                    self.applyTogetherSessionIfNewer(ts)
                    let needsPhotoSync = (prevRevision != ts.revision) ||
                        (prevPartnerUploaded != ts.partnerStatus?.photoUploaded) ||
                        (prevRevealReady != ts.revealStatus?.ready) ||
                        (ts.userAShotAt != nil && ts.userBShotAt != nil && self.partnerPhotoData == nil) ||
                        !self.syncTasks.filter({ $0.state != .completed && $0.state != .cancelled }).isEmpty
                    if needsPhotoSync {
                        await self.syncTogetherSessionPhotos(ts)
                    }
                } else {
                    self.consecutiveNetworkFailures = 0
                    self.lastSyncFailed = false
                    await self.loadOrCreateDayContext()
                }
            } catch let apiError as APIError {
                if case .httpStatus(let code, _, _, _) = apiError, code == 409 {
                    if let latestPairing = try? await self.pairingService.fetchStatus() {
                        self.lastPairingStatusCheckAt = Date()
                        self.applyPairingStatus(latestPairing)
                    }
                }
                self.consecutiveNetworkFailures += 1
                self.lastSyncFailed = true
            } catch {
                self.consecutiveNetworkFailures += 1
                self.lastSyncFailed = true
            }
        }
        inFlightProgressTask = task
        await task.value
    }

    var isPaired: Bool {
        relationshipState == .paired && pairingStatus?.status == "active"
    }

    var currentUserId: String? {
        nil // Resolved asynchronously via identityManager when needed; use cachedUserId below
    }

    @Published private(set) var cachedUserId: String?

    var partnerDisplayInitial: String {
        DisplayNameResolver.sanitizeNickname(partnerProfile?.nickname)
            ?? ((pairingStatus?.partnerUserId?.isEmpty == false) ? "R." : "R.")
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
        self.pendingOps = loadPendingOps()
        // Clean up legacy pending keys safely without triggering unintended resets on normal shots.
        if UserDefaults.standard.string(forKey: pendingResetSessionKey) != nil {
            if self.shutterSyncRecord?.phase != .withdrawn || self.shutterSyncRecord?.needsSync != true {
                UserDefaults.standard.removeObject(forKey: pendingResetSessionKey)
            }
        }
        UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
        if let data = UserDefaults.standard.data(forKey: userProfileCacheKey),
           let decoded = try? JSONDecoder().decode(UserProfile.self, from: data) {
            self.userProfile = decoded
        }
        if let data = UserDefaults.standard.data(forKey: partnerProfileCacheKey),
           let decoded = try? JSONDecoder().decode(PartnerProfile.self, from: data),
           self.relationshipState == .paired {
            self.partnerProfile = decoded
        } else {
            self.partnerProfile = nil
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
        let clean = DisplayNameResolver.sanitizeNickname(newName)
        Task {
            await updateProfile(
                nickname: clean,
                birthdayYear: userProfile.birthdayYear,
                birthdayMonth: userProfile.birthdayMonth,
                birthdayDay: userProfile.birthdayDay,
                shareBirthday: userProfile.shareBirthday
            )
        }
    }

    func updateProfile(
        nickname: String?,
        birthdayYear: Int? = nil,
        birthdayMonth: Int?,
        birthdayDay: Int?,
        shareBirthday: Bool
    ) async {
        let cleanName = DisplayNameResolver.sanitizeNickname(nickname)
        let validBirthday = (birthdayMonth != nil && birthdayDay != nil && DisplayNameResolver.isValidBirthday(year: birthdayYear, month: birthdayMonth!, day: birthdayDay!))
        let nextYear = validBirthday ? birthdayYear : nil
        let nextMonth = validBirthday ? birthdayMonth : nil
        let nextDay = validBirthday ? birthdayDay : nil
        let nextShare = validBirthday ? (shareBirthday && isPaired) : false

        let updated = UserProfile(
            nickname: cleanName,
            birthdayYear: nextYear,
            birthdayMonth: nextMonth,
            birthdayDay: nextDay,
            shareBirthday: nextShare,
            revision: userProfile.revision,
            updatedAt: userProfile.updatedAt
        )
        self.userProfile = updated
        if let data = try? JSONEncoder().encode(updated) {
            UserDefaults.standard.set(data, forKey: userProfileCacheKey)
        }
        await identityManager.updateDisplayName(cleanName ?? "")
        self.displayName = await identityManager.displayName()
        UserDefaults.standard.set(true, forKey: pendingProfileSyncKey)
        await syncPendingProfileIfNeeded()
    }

    func syncPendingProfileIfNeeded() async {
        guard UserDefaults.standard.bool(forKey: pendingProfileSyncKey) else { return }
        guard let token = try? await identityManager.validAccessToken() else { return }
        var dict: [String: Any] = [
            "nickname": userProfile.nickname as Any? ?? NSNull(),
            "birthdayYear": userProfile.birthdayYear as Any? ?? NSNull(),
            "birthdayMonth": userProfile.birthdayMonth as Any? ?? NSNull(),
            "birthdayDay": userProfile.birthdayDay as Any? ?? NSNull(),
            "shareBirthday": userProfile.shareBirthday
        ]
        if userProfile.revision > 0 {
            dict["expectedRevision"] = userProfile.revision
        }
        guard let body = try? JSONSerialization.data(withJSONObject: dict) else { return }
        let endpoint = APIEndpoint(path: "/api/v1/profile", method: .patch, body: body, bearerToken: token)
        if let resp: APIResponse<APIEnvelope<UserProfile>> = try? await apiClient.send(endpoint, as: APIEnvelope<UserProfile>.self) {
            self.userProfile = resp.value.data
            if let data = try? JSONEncoder().encode(resp.value.data) {
                UserDefaults.standard.set(data, forKey: userProfileCacheKey)
            }
            UserDefaults.standard.set(false, forKey: pendingProfileSyncKey)
        }
    }

    func fetchProfile() async {
        await syncPendingProfileIfNeeded()
        guard let token = try? await identityManager.validAccessToken() else { return }
        let endpoint = APIEndpoint(path: "/api/v1/profile", method: .get, bearerToken: token)
        if let resp: APIResponse<APIEnvelope<UserProfile>> = try? await apiClient.send(endpoint, as: APIEnvelope<UserProfile>.self) {
            if !UserDefaults.standard.bool(forKey: pendingProfileSyncKey) {
                self.userProfile = resp.value.data
                if let data = try? JSONEncoder().encode(resp.value.data) {
                    UserDefaults.standard.set(data, forKey: userProfileCacheKey)
                }
                if let nick = resp.value.data.nickname {
                    await identityManager.updateDisplayName(nick)
                    self.displayName = await identityManager.displayName()
                }
            }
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
        let pushManager = PushNotificationManager.shared
        if enabled {
            let granted = await pushManager.requestPermissionAndRegister()
            next.sharedReminderEnabled = granted
            savePrivacySettings(next)
            if !granted {
                errorMessage = "系统通知权限未开启，请在系统设置中允许通知。"
            } else if case .failed(let reason) = pushManager.registrationState {
                errorMessage = "推送注册失败：\(reason)"
            } else {
                errorMessage = nil
            }
        } else {
            next.sharedReminderEnabled = false
            savePrivacySettings(next)
            await pushManager.disableRemoteRegistration()
        }
    }

    /// Only runs automatically when user has already enabled BETWEEN US (Local First).
    func refreshOnForeground() async {
        guard await identityManager.currentSession() != nil else { return }
        await PushNotificationManager.shared.ensureRegisteredIfEnabled()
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
            await fetchProfile()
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
                    self.togetherInspirationMode = .chooseOneOfThree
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
            if let pid = joined.pairingId {
                eventTracker.markLocalPairingEstablished(pairingId: pid)
            }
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
            let prevPid = pairingStatus?.pairingId
            let dissolved = try await pairingService.dissolve()
            if let pid = dissolved.pairingId ?? prevPid {
                eventTracker.markLocalPairingDissolved(pairingId: pid)
            }
            await syncQueue.cancelActiveTasks()
            self.syncTasks = await syncQueue.allTasks()
            self.currentSession = nil
            self.togetherSession = nil
            self.partnerPhotoData = nil
            self.partnerDisplayData = nil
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

    private struct TogetherStagedCapture: Codable, Sendable, Equatable {
        let sessionId: String
        let pairingId: String
        let uploaderUserId: String?
        let assignmentIndex: Int?
        let captureFormat: String
        let localCaptureId: String
        let originalImageName: String
        let halfFrameSlot: String?
        let revealDelaySeconds: Int?
        let renderMeta: String?
        let dayKey: String
        let expectedRevision: Int64?
        let createdAtEpochMillis: Int64
    }

    private func loadStagedCaptures() -> [TogetherStagedCapture] {
        guard let data = UserDefaults.standard.data(forKey: stagedCapturesKey) else { return [] }
        return (try? JSONDecoder().decode([TogetherStagedCapture].self, from: data)) ?? []
    }

    private func saveStagedCaptures(_ items: [TogetherStagedCapture]) {
        if items.isEmpty {
            UserDefaults.standard.removeObject(forKey: stagedCapturesKey)
        } else if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: stagedCapturesKey)
        }
    }

    /// Fast, non-blocking local staging called from CameraViewModel before returning to Home.
    /// Does zero JPEG re-encoding, zero SHA256/encryption, and zero network calls.
    func stageLocalTogetherCapture(
        sessionId: String,
        pairingId: String,
        assignmentIndex: Int?,
        captureFormat: String,
        localCaptureId: String,
        originalImageName: String,
        revealDelaySeconds: Int?,
        renderMeta: String? = nil
    ) {
        let slot: String? = if captureFormat == "halfFrame" {
            (assignmentIndex == 0) ? "left" : "right"
        } else {
            nil
        }
        let dayKey = togetherSession?.sessionDate ?? Self.todayDayKey()
        let nowMillis = Int64(Date().timeIntervalSince1970 * 1000)

        var staged = loadStagedCaptures().filter {
            !($0.sessionId == sessionId && $0.localCaptureId == localCaptureId)
        }
        staged.append(
            TogetherStagedCapture(
                sessionId: sessionId,
                pairingId: pairingId,
                uploaderUserId: cachedUserId,
                assignmentIndex: assignmentIndex,
                captureFormat: captureFormat,
                localCaptureId: localCaptureId,
                originalImageName: originalImageName,
                halfFrameSlot: slot,
                revealDelaySeconds: revealDelaySeconds,
                renderMeta: renderMeta,
                dayKey: dayKey,
                expectedRevision: togetherSession?.revision,
                createdAtEpochMillis: nowMillis
            )
        )
        saveStagedCaptures(staged)

        UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
        if let uid = cachedUserId ?? pairingStatus?.partnerUserId,
           let pid = pairingStatus?.pairingId {
            let shootOp = TogetherPendingOp(
                operationId: localCaptureId.isEmpty ? UUID().uuidString.lowercased() : localCaptureId,
                operationType: .shoot,
                pairingId: pid,
                sessionId: sessionId,
                userId: cachedUserId ?? uid,
                dayKey: dayKey,
                expectedRevision: togetherSession?.revision,
                captureFormat: captureFormat,
                captureFailed: false,
                createdAtEpochMillis: nowMillis,
                retryCount: 0,
                nextRetryAtEpochMillis: 0
            )
            enqueuePendingOp(shootOp)
        }
        saveShutterSyncRecord(
            TogetherShutterSyncRecord(
                dayKey: dayKey,
                sessionId: sessionId,
                phase: .consumed,
                needsSync: true,
                updatedAtEpochMillis: nowMillis
            )
        )
    }

    /// Runs JPEG upright normalization, encryption/SHA256 enqueue, shutter reporting, and photo sync
    /// completely off the MainActor and independent of CameraView lifecycle.
    func kickoffBackgroundTogetherSync(storage: PhotoStorageService? = nil) {
        let resolvedStorage = storage ?? attachedStorage
        backgroundSyncTask?.cancel()
        backgroundSyncTask = Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            await self.processStagedCapturesIfNeeded(storage: resolvedStorage)
            _ = try? await self.identityManager.validAccessToken()
            await self.retryPendingResetIfNeeded()
            await self.retryPendingShootIfNeeded()
            await MainActor.run {
                if let ts = self.togetherSession {
                    Task.detached(priority: .utility) {
                        await self.syncTogetherSessionPhotos(ts)
                    }
                }
            }
        }
    }

    private func processStagedCapturesIfNeeded(storage: PhotoStorageService?) async {
        let staged = await MainActor.run { loadStagedCaptures() }
        guard !staged.isEmpty else { return }
        guard let fileStorage = storage ?? (try? PhotoStorageService()) else { return }
        for item in staged {
            let stillValid = await MainActor.run {
                let current = loadStagedCaptures()
                return current.contains { $0.sessionId == item.sessionId && $0.localCaptureId == item.localCaptureId }
            }
            guard stillValid else { continue }
            guard let rawData = try? await fileStorage.image(named: item.originalImageName, thumbnail: false) else {
                continue
            }
            let processed = SharedPhotoUploadProcessor.process(rawData, captureFormat: item.captureFormat)
            TogetherArtworkComposer.saveMySharedUpload(processed.jpegData, sessionId: item.sessionId)
            if (try? await syncQueue.enqueue(
                sessionId: item.sessionId,
                pairingId: item.pairingId,
                uploaderUserId: item.uploaderUserId,
                assignmentIndex: item.assignmentIndex,
                localCaptureId: item.localCaptureId,
                sanitizedJPEG: processed.jpegData,
                halfFrameSlot: item.halfFrameSlot,
                revealDelaySeconds: item.revealDelaySeconds,
                renderMeta: item.renderMeta
            )) != nil {
                let tasks = await syncQueue.allTasks()
                await MainActor.run {
                    var remaining = loadStagedCaptures()
                    remaining.removeAll { $0.sessionId == item.sessionId && $0.localCaptureId == item.localCaptureId }
                    saveStagedCaptures(remaining)
                    self.syncTasks = tasks
                }
            }
        }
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
        let processed = SharedPhotoUploadProcessor.process(jpegData, captureFormat: captureFormat)
        TogetherArtworkComposer.saveMySharedUpload(processed.jpegData, sessionId: sessionId)
        if let _ = try? await syncQueue.enqueue(
            sessionId: sessionId,
            pairingId: pairingId,
            uploaderUserId: cachedUserId,
            assignmentIndex: assignmentIndex,
            localCaptureId: localCaptureId,
            sanitizedJPEG: processed.jpegData,
            halfFrameSlot: slot,
            revealDelaySeconds: revealDelaySeconds,
            renderMeta: renderMeta
        ) {
            self.syncTasks = await syncQueue.allTasks()
        }
        UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
        if let uid = cachedUserId ?? pairingStatus?.partnerUserId,
           let pid = pairingStatus?.pairingId {
            let shootOp = TogetherPendingOp(
                operationId: localCaptureId.isEmpty ? UUID().uuidString.lowercased() : localCaptureId,
                operationType: .shoot,
                pairingId: pid,
                sessionId: sessionId,
                userId: cachedUserId ?? uid,
                dayKey: togetherSession?.sessionDate ?? Self.todayDayKey(),
                expectedRevision: togetherSession?.revision,
                captureFormat: captureFormat,
                captureFailed: false,
                createdAtEpochMillis: Int64(Date().timeIntervalSince1970 * 1000),
                retryCount: 0,
                nextRetryAtEpochMillis: 0
            )
            enqueuePendingOp(shootOp)
        }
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
        guard isPaired, let activePairing = pairingStatus?.pairingId else { return }
        let myId = cachedUserId
        let ops = loadPendingOps().filter {
            $0.operationType == .resetShutter &&
            $0.pairingId == activePairing &&
            (myId == nil || $0.userId == myId)
        }
        guard !ops.isEmpty else { return }
        var remaining = loadPendingOps()
        for op in ops {
            do {
                let updated = try await sessionService.resetTogetherShutter(
                    sessionId: op.sessionId,
                    operationId: op.operationId,
                    expectedRevision: op.expectedRevision
                )
                remaining.removeAll { $0.operationId == op.operationId }
                savePendingOps(remaining)
                if shutterSyncRecord?.phase == .withdrawn && shutterSyncRecord?.dayKey == updated.sessionDate {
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
                    remaining.removeAll { $0.operationId == op.operationId }
                    savePendingOps(remaining)
                    if shutterSyncRecord?.phase == .withdrawn {
                        saveShutterSyncRecord(nil)
                    }
                }
            } catch {
                // Keep explicit RESET_SHUTTER operation for next async retry without blocking UI.
            }
        }
    }

    private func retryPendingShootIfNeeded() async {
        await processStagedCapturesIfNeeded(storage: attachedStorage)
        guard isPaired, let activePairing = pairingStatus?.pairingId else { return }
        let myId = cachedUserId
        let ops = loadPendingOps().filter {
            $0.operationType == .shoot &&
            $0.pairingId == activePairing &&
            (myId == nil || $0.userId == myId)
        }
        guard !ops.isEmpty else { return }
        var remaining = loadPendingOps()
        for op in ops {
            do {
                let updated = try await sessionService.shootTogether(
                    sessionId: op.sessionId,
                    captureFormat: op.captureFormat,
                    operationId: op.operationId,
                    captureFailed: op.captureFailed
                )
                remaining.removeAll { $0.operationId == op.operationId }
                savePendingOps(remaining)
                if shutterSyncRecord?.phase == .consumed && shutterSyncRecord?.dayKey == updated.sessionDate {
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
                    remaining.removeAll { $0.operationId == op.operationId }
                    savePendingOps(remaining)
                    if shutterSyncRecord?.phase == .consumed {
                        saveShutterSyncRecord(nil)
                    }
                }
            } catch {
                // Keep explicit SHOOT operation for next async retry without blocking UI.
            }
        }
    }

    func attachPersistence(container: ModelContainer, storage: PhotoStorageService) {
        self.attachedContainer = container
        self.attachedStorage = storage
    }

    func composeTogetherArtworkIfReady() async {
        guard isPaired, let ts = togetherSession else { return }
        guard let mode = TogetherCaptureMode.resolve(
            confirmed: ts.confirmedCaptureFormat,
            fallback: ts.captureFormat
        ) else { return }
        let isComposedFormat = mode.isComposedFormat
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
                self.partnerDisplayData = await TogetherArtworkComposer.renderStyledFrame(
                    rawData: downloaded,
                    metaJSON: partnerMeta.renderMeta,
                    processing: ImageProcessingService()
                )
            }
        }
        guard let partnerData = partnerPhotoData else { return }
        guard isComposingSessionId != ts.sessionId else { return }
        guard let storage = attachedStorage ?? (try? PhotoStorageService()) else { return }

        let myPhotoMetaEntry = sessionPhotos.first(where: { $0.uploaderUserId == myId })
        if let existing = TogetherArtworkComposer.manifest(forSessionId: ts.sessionId) {
            let composedFilesValid: Bool
            if isComposedFormat && !existing.composedOriginalName.isEmpty {
                composedFilesValid = (try? await storage.image(named: existing.composedOriginalName, thumbnail: false)) != nil
            } else {
                composedFilesValid = !isComposedFormat
            }
            let existingFilesValid = FileManager.default.fileExists(atPath: existing.role01Path) &&
                FileManager.default.fileExists(atPath: existing.role02Path) &&
                composedFilesValid
            let myIsA = (ts.userAId == myId)
            let myIdx = ts.assignments?.first(where: { $0.userId == myId })?.assignmentIndex ?? (myIsA ? 0 : 1)
            let incoming01 = (myIdx == 0) ? myPhotoMetaEntry?.renderMeta : partnerMeta.renderMeta
            let incoming02 = (myIdx == 0) ? partnerMeta.renderMeta : myPhotoMetaEntry?.renderMeta
            let incoming01PhotoId = (myIdx == 0) ? myPhotoMetaEntry?.photoId : partnerMeta.photoId
            let incoming02PhotoId = (myIdx == 0) ? partnerMeta.photoId : myPhotoMetaEntry?.photoId
            let photoIdsMatch = (existing.role01PhotoId == nil || incoming01PhotoId == nil || existing.role01PhotoId == incoming01PhotoId) &&
                (existing.role02PhotoId == nil || incoming02PhotoId == nil || existing.role02PhotoId == incoming02PhotoId)
            let versionMatches = (existing.composerVersion ?? 1) >= TogetherComposedManifest.currentComposerVersion || !isComposedFormat
            let metasMatch = (existing.role01RenderMeta == incoming01 || incoming01 == nil) &&
                (existing.role02RenderMeta == incoming02 || incoming02 == nil)
            if existingFilesValid && TogetherCaptureMode.parse(existing.captureFormat) == mode && photoIdsMatch && versionMatches && metasMatch {
                if isComposedFormat, !existing.composedOriginalName.isEmpty, let container = attachedContainer {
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

        // Resolve shared upload bytes (A_shared) first so halfFrame/doubleExposure use identical inputs on both devices.
        var myData: Data? = TogetherArtworkComposer.loadMySharedUpload(sessionId: ts.sessionId)
        if myData == nil,
           let myTask = syncTasks.first(where: { $0.sessionId == ts.sessionId }),
           let bytes = try? Data(contentsOf: URL(fileURLWithPath: myTask.localFilePath)) {
            myData = bytes
            TogetherArtworkComposer.saveMySharedUpload(bytes, sessionId: ts.sessionId)
        }
        if myData == nil, let container = attachedContainer {
            let dayKey = ts.sessionDate
            let repo = ArtworkRepository(context: container.mainContext)
            if let art = try? repo.record(for: dayKey),
               let rawBytes = try? await storage.image(named: art.originalName, thumbnail: false) {
                let processed = SharedPhotoUploadProcessor.process(
                    rawBytes,
                    captureFormat: ts.confirmedCaptureFormat ?? ts.captureFormat
                )
                TogetherArtworkComposer.saveMySharedUpload(processed.jpegData, sessionId: ts.sessionId)
                myData = processed.jpegData
            }
        }
        if myData == nil,
           let myMeta = sessionPhotos.first(where: { $0.uploaderUserId == myId && $0.downloadAllowed }),
           let downloadedMine = try? await photoSyncService.downloadAndDecryptPhoto(photo: myMeta, encryptionKey: fallbackKey) {
            TogetherArtworkComposer.saveMySharedUpload(downloadedMine, sessionId: ts.sessionId)
            myData = downloadedMine
        }
        guard let myOriginalData = myData else {
            NSLog("[TogetherComposer] missing myOriginalData for session %@", ts.sessionId)
            return
        }

        var myRenderMeta: String? = myPhotoMetaEntry?.renderMeta
        if myRenderMeta == nil, let container = attachedContainer {
            let repo = ArtworkRepository(context: container.mainContext)
            if let art = try? repo.record(for: ts.sessionDate) {
                let adj = art.adjustmentsData.flatMap { try? JSONDecoder().decode(ImageAdjustments.self, from: $0) }
                myRenderMeta = TogetherPhotoRenderMeta.from(adjustments: adj).encodeCompactJSON()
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
                myPhotoId: myPhotoMetaEntry?.photoId,
                partnerPhotoId: partnerMeta.photoId,
                storage: storage
            ) else { return }

            if isComposedFormat, !manifest.composedOriginalName.isEmpty, let container = attachedContainer {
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
        if let ev = eventTracker.evaluateArtworkReady(
            sessionId: ts.sessionId,
            dayKey: ts.sessionDate,
            mode: Self.modeFromWire(ts.confirmedCaptureFormat ?? ts.captureFormat),
            isInitialHydration: !hasHydratedSessionState
        ) {
            enqueuePartnerEvents([ev])
        }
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
                        let renderMeta = TogetherPhotoRenderMeta.from(adjustments: adj).encodeCompactJSON()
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
                    let expectedKey = PartnerRenderCacheKey.make(sessionId: ts.sessionId, photo: partnerPhoto)
                    let needsDownload = downloadedPartnerPhotoId != partnerPhoto.photoId
                        || downloadedPartnerContentSha256 != (partnerPhoto.contentSha256 ?? "")
                        || partnerPhotoData == nil
                    if needsDownload,
                       let downloaded = try? await photoSyncService.downloadAndDecryptPhoto(photo: partnerPhoto, encryptionKey: fallbackKey) {
                        self.partnerPhotoData = downloaded
                        self.downloadedPartnerPhotoId = partnerPhoto.photoId
                        self.downloadedPartnerContentSha256 = partnerPhoto.contentSha256 ?? ""
                        self.partnerRenderCacheKey = nil
                    }
                    if let rawPartner = self.partnerPhotoData,
                       (self.partnerDisplayData == nil || self.partnerRenderCacheKey != expectedKey) {
                        let rendered = await TogetherArtworkComposer.renderStyledFrame(
                            rawData: rawPartner,
                            metaJSON: partnerPhoto.renderMeta,
                            processing: ImageProcessingService()
                        )
                        self.partnerDisplayData = rendered
                        self.partnerRenderCacheKey = expectedKey
                        if ts.revealStatus?.ready == true,
                           Self.modeFromWire(ts.confirmedCaptureFormat ?? ts.captureFormat) == .samePrompt,
                           let ev = eventTracker.evaluateArtworkReady(
                               sessionId: ts.sessionId,
                               dayKey: ts.sessionDate,
                               mode: .samePrompt,
                               isInitialHydration: !hasHydratedSessionState
                           ) {
                            enqueuePartnerEvents([ev])
                        }
                    }
                } else {
                    self.partnerPhotoData = nil
                    self.partnerDisplayData = nil
                    self.downloadedPartnerPhotoId = nil
                    self.downloadedPartnerContentSha256 = nil
                    self.partnerRenderCacheKey = nil
                    if let existingManifest = TogetherArtworkComposer.manifest(forSessionId: ts.sessionId) {
                        var restoredArtwork = false
                        let wasComposedFormat = TogetherCaptureMode.parse(existingManifest.captureFormat)?.isComposedFormat == true
                        if wasComposedFormat,
                           let storage = attachedStorage ?? (try? PhotoStorageService()),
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
                        if restoredArtwork || !wasComposedFormat || attachedContainer == nil {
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
            saveStagedCaptures(loadStagedCaptures().filter { $0.sessionId != ts.sessionId })
            self.syncTasks = await syncQueue.allTasks()
            if UserDefaults.standard.string(forKey: pendingShootSessionKey) == ts.sessionId {
                UserDefaults.standard.removeObject(forKey: pendingShootSessionKey)
            }
            TogetherArtworkComposer.clearManifest(forSessionId: ts.sessionId, dayKey: dayKey)
            self.composedManifest = nil
            self.statusBanner = nil
            self.sharedArtworks = self.sharedArtworks.filter { $0.sessionId != ts.sessionId }
            let resetOpId = UUID().uuidString.lowercased()
            let updated: TogetherSessionPayload
            do {
                updated = try await sessionService.resetTogetherShutter(
                    sessionId: ts.sessionId,
                    operationId: resetOpId,
                    expectedRevision: ts.revision
                )
            } catch let apiError as APIError where {
                if case .httpStatus(let code, _, _, _) = apiError { return code == 409 }
                return false
            }() {
                if let latest = try await sessionService.fetchCurrentTogether(date: dayKey) {
                    if latest.myStatus?.shutterConsumed == false {
                        updated = latest
                    } else {
                        updated = try await sessionService.resetTogetherShutter(
                            sessionId: latest.sessionId,
                            operationId: UUID().uuidString.lowercased(),
                            expectedRevision: latest.revision
                        )
                    }
                } else {
                    throw apiError
                }
            }
            savePendingOps(loadPendingOps().filter { !($0.sessionId == ts.sessionId) })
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
            if let ts = cached, let pid = pairingStatus?.pairingId, let uid = cachedUserId {
                enqueuePendingOp(
                    TogetherPendingOp(
                        operationId: UUID().uuidString.lowercased(),
                        operationType: .resetShutter,
                        pairingId: pid,
                        sessionId: ts.sessionId,
                        userId: uid,
                        dayKey: dayKey,
                        expectedRevision: ts.revision,
                        captureFormat: nil,
                        captureFailed: false,
                        createdAtEpochMillis: Int64(Date().timeIntervalSince1970 * 1000),
                        retryCount: 0,
                        nextRetryAtEpochMillis: 0
                    )
                )
                await syncQueue.removeTasks(forSessionId: ts.sessionId)
            saveStagedCaptures(loadStagedCaptures().filter { $0.sessionId != ts.sessionId })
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
        eventTracker.markLocalPromptReset(sessionId: updated.sessionId, revision: updated.revision)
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
            if updated.alreadyConfirmed != true {
                eventTracker.markLocalPromptConfirm(sessionId: updated.sessionId, revision: updated.revision)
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
            self.partnerDisplayData = nil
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
        let events = eventTracker.evaluateSessionTransition(
            previous: current,
            incoming: incoming,
            myUserId: myId ?? "",
            persistedPartnerShot: persistedPartnerShot,
            isInitialHydration: !hasHydratedSessionState
        )
        hasHydratedSessionState = true
        if !events.isEmpty {
            enqueuePartnerEvents(events)
            statusBanner = events.last?.message
        } else if lockedFormatBefore && !lockedFormatNow {
            statusBanner = nil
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
        let prevState = self.relationshipState
        let prevPairingId = self.pairingStatus?.pairingId
        self.pairingStatus = payload
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: pairingCacheKey)
        }
        let nextState: BetweenUsRelationshipState = switch payload.status {
        case "active": .paired
        case "pending": .invitationPending
        default: .unpaired
        }
        if let ev = eventTracker.evaluatePairingTransition(
            previousState: prevState,
            nextState: nextState,
            pairingId: payload.pairingId ?? prevPairingId,
            isInitialHydration: !hasHydratedPairingState
        ) {
            enqueuePartnerEvents([ev])
        }
        hasHydratedPairingState = true
        switch payload.status {
        case "active":
            self.relationshipState = .paired
            self.isTogetherScope = true
            self.partnerProfile = payload.partnerProfile
            if let partnerProfile = payload.partnerProfile,
               let data = try? JSONEncoder().encode(partnerProfile) {
                UserDefaults.standard.set(data, forKey: partnerProfileCacheKey)
            } else {
                UserDefaults.standard.removeObject(forKey: partnerProfileCacheKey)
            }
        case "pending":
            self.relationshipState = .invitationPending
            self.isTogetherScope = false
            self.partnerProfile = nil
            UserDefaults.standard.removeObject(forKey: partnerProfileCacheKey)
        case "none", "dissolved":
            self.relationshipState = .unpaired
            self.isTogetherScope = false
            self.togetherSession = nil
            self.togetherPreferences = nil
            self.hasHydratedSessionState = false
            self.selectedMode = .samePrompt
            self.composedManifest = nil
            self.partnerProfile = nil
            UserDefaults.standard.removeObject(forKey: partnerProfileCacheKey)
            UserDefaults.standard.removeObject(forKey: togetherSessionCacheKey)
            if self.userProfile.shareBirthday {
                self.userProfile.shareBirthday = false
                if let data = try? JSONEncoder().encode(self.userProfile) {
                    UserDefaults.standard.set(data, forKey: userProfileCacheKey)
                }
            }
            self.partnerPhotoData = nil
            self.partnerDisplayData = nil
            self.downloadedPartnerPhotoId = nil
            self.sessionPhotos = []
            self.statusBanner = nil
            if let oldPid = prevPairingId {
                let remaining = loadPendingOps().filter { $0.pairingId != oldPid }
                savePendingOps(remaining)
            }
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
