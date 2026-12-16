import Foundation
import SwiftData

enum ShutterState: String, Codable, Sendable {
    case capturing, processing, pendingReveal, revealed, failedConsumed, deleted
}

struct ShutterSnapshot: Sendable {
    let dayKey: String
    let state: ShutterState
    let captureToken: UUID
    let consumedAt: Date
    let timeZoneID: String
    let lastError: String?

    init(_ record: ShutterRecord) {
        dayKey = record.dayKey
        state = record.state
        captureToken = record.captureToken
        consumedAt = record.consumedAt
        timeZoneID = record.timeZoneID
        lastError = record.lastError
    }
}

@Model
final class ShutterRecord {
    @Attribute(.unique) var dayKey: String
    var stateRaw: String
    var captureToken: UUID
    var consumedAt: Date
    var timeZoneID: String
    var lastError: String?

    init(dayKey: String, captureToken: UUID, consumedAt: Date, timeZoneID: String) {
        self.dayKey = dayKey
        self.captureToken = captureToken
        self.consumedAt = consumedAt
        self.timeZoneID = timeZoneID
        stateRaw = ShutterState.capturing.rawValue
    }

    var state: ShutterState { ShutterState(rawValue: stateRaw) ?? .failedConsumed }
}

enum ShutterError: LocalizedError {
    case alreadyUsed, cameraUnavailable, claimFailed, captureFailed, promptNotSelected

    var errorDescription: String? {
        switch self {
        case .alreadyUsed: "今日快门已使用。"
        case .cameraUnavailable: "相机尚未就绪，今日快门仍可使用。"
        case .claimFailed: "快门资格未能保存，尚未拍摄。"
        case .captureFailed: "快门已按下，但照片未能成功保存。"
        case .promptNotSelected: "请先确认今日自选命题，快门尚未使用。"
        }
    }
}

protocol CameraCapturing: Sendable {
    func preflight() async throws
    func capture() async throws -> Data
}

@MainActor
final class ShutterGate {
    private let context: ModelContext
    private let clock: any Clock
    private let dayKeys: DayKeyProvider
    private let beforeClaimSave: (@Sendable () throws -> Void)?
    private let inspiration: PromptService?
    private let acrossTimeReadyProvider: (@MainActor (String) -> Bool)?
    var captureContextReadyProvider: (@MainActor (String) -> Bool?)?

    init(container: ModelContainer, clock: any Clock = SystemClock(), dayKeys: DayKeyProvider = DayKeyProvider(),
         beforeClaimSave: (@Sendable () throws -> Void)? = nil, inspiration: PromptService? = nil,
         acrossTimeReadyProvider: (@MainActor (String) -> Bool)? = nil,
         captureContextReadyProvider: (@MainActor (String) -> Bool?)? = nil) {
        context = container.mainContext
        self.clock = clock
        self.dayKeys = dayKeys
        self.beforeClaimSave = beforeClaimSave
        self.inspiration = inspiration
        self.acrossTimeReadyProvider = acrossTimeReadyProvider
        self.captureContextReadyProvider = captureContextReadyProvider
    }

    private func fetchRecord(for dayKey: String) throws -> ShutterRecord? {
        let descriptor = FetchDescriptor<ShutterRecord>(predicate: #Predicate { $0.dayKey == dayKey })
        return try context.fetch(descriptor).first
    }

    func record(for dayKey: String) throws -> ShutterSnapshot? {
        try fetchRecord(for: dayKey).map(ShutterSnapshot.init)
    }

    func allRecords() throws -> [ShutterSnapshot] {
        try context.fetch(FetchDescriptor<ShutterRecord>()).map(ShutterSnapshot.init)
    }

    func claim(token: UUID) throws -> (record: ShutterSnapshot, isNew: Bool) {
        let now = clock.now
        let key = dayKeys.key(for: now)
        let acrossTimeBypass = acrossTimeReadyProvider?(key) ?? false
        if let overrideReady = captureContextReadyProvider?(key) {
            guard overrideReady else { throw ShutterError.promptNotSelected }
        } else if !acrossTimeBypass, let inspiration {
            let daily = try inspiration.today()
            guard daily.dayKey == key else { throw ShutterError.claimFailed }
            guard daily.mode != .choice || daily.selectedPrompt != nil else { throw ShutterError.promptNotSelected }
        }
        if let existing = try fetchRecord(for: key) {
            if existing.captureToken == token { return (ShutterSnapshot(existing), false) }
            throw ShutterError.alreadyUsed
        }

        let record = ShutterRecord(dayKey: key, captureToken: token, consumedAt: now,
                                   timeZoneID: (dayKeys.calendar ?? .current).timeZone.identifier)
        context.insert(record)
        do {
            try beforeClaimSave?()
            try context.save()
        } catch {
            context.rollback()
            throw ShutterError.claimFailed
        }
        return (ShutterSnapshot(record), true)
    }

    func capture(using camera: any CameraCapturing, token: UUID = UUID()) async throws -> (ShutterSnapshot, Data) {
        do {
            try await camera.preflight()
        } catch {
            throw ShutterError.cameraUnavailable
        }

        let (claim, isNew) = try claim(token: token)
        guard isNew else { throw ShutterError.alreadyUsed }

        do {
            let data = try await camera.capture()
            guard !data.isEmpty else { throw ShutterError.captureFailed }
            guard let record = try fetchRecord(for: claim.dayKey) else { throw ShutterError.claimFailed }
            record.stateRaw = ShutterState.processing.rawValue
            try context.save()
            return (ShutterSnapshot(record), data)
        } catch {
            if let record = try? fetchRecord(for: claim.dayKey) {
                record.stateRaw = ShutterState.failedConsumed.rawValue
                record.lastError = "captureOrProcessing"
                try? context.save()
            }
            throw ShutterError.captureFailed
        }
    }

    func markSaved(dayKey: String, pendingReveal: Bool) throws {
        guard let record = try fetchRecord(for: dayKey) else { throw ShutterError.claimFailed }
        record.stateRaw = (pendingReveal ? ShutterState.pendingReveal : .revealed).rawValue
        try context.save()
    }

    func markDeleted(dayKey: String) throws {
        guard let record = try fetchRecord(for: dayKey) else { throw ShutterError.claimFailed }
        record.stateRaw = ShutterState.deleted.rawValue
        try context.save()
    }

    func markFailed(dayKey: String, reason: String) throws {
        guard let record = try fetchRecord(for: dayKey) else { throw ShutterError.claimFailed }
        record.stateRaw = ShutterState.failedConsumed.rawValue
        record.lastError = reason
        try context.save()
    }

    func recover(storage: PhotoStorageService? = nil) async throws {
        let records = try context.fetch(FetchDescriptor<ShutterRecord>())
        for record in records {
            if record.state == .capturing {
                record.stateRaw = ShutterState.failedConsumed.rawValue
                record.lastError = "interrupted"
            } else if record.state == .processing {
                let key = record.dayKey
                let artwork = try context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.dayKey == key })).first
                if let artwork, let storage,
                   let data = try? await storage.image(named: artwork.originalName), !data.isEmpty {
                    record.stateRaw = (clock.now >= artwork.revealAt ? ShutterState.revealed : .pendingReveal).rawValue
                } else {
                    record.stateRaw = ShutterState.failedConsumed.rawValue
                    record.lastError = "interrupted"
                }
            }
        }
        try context.save()
    }
}
