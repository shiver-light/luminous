import Foundation
import SwiftData

enum ShutterState: String, Codable {
    case capturing, processing, pendingReveal, revealed, failedConsumed, deleted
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
    case alreadyUsed, cameraUnavailable, claimFailed, captureFailed

    var errorDescription: String? {
        switch self {
        case .alreadyUsed: "今日快门已使用。"
        case .cameraUnavailable: "相机尚未就绪，今日快门仍可使用。"
        case .claimFailed: "快门资格未能保存，尚未拍摄。"
        case .captureFailed: "快门已按下，但照片未能成功保存。"
        }
    }
}

protocol CameraCapturing: Sendable {
    func preflight() async throws
    func capture() async throws -> Data
}

actor ShutterGate {
    private let context: ModelContext
    private let clock: any Clock
    private let dayKeys: DayKeyProvider

    init(container: ModelContainer, clock: any Clock = SystemClock(), dayKeys: DayKeyProvider = DayKeyProvider()) {
        context = ModelContext(container)
        self.clock = clock
        self.dayKeys = dayKeys
    }

    func record(for dayKey: String) throws -> ShutterRecord? {
        let descriptor = FetchDescriptor<ShutterRecord>(predicate: #Predicate { $0.dayKey == dayKey })
        return try context.fetch(descriptor).first
    }

    func capture(using camera: any CameraCapturing) async throws -> (ShutterRecord, Data) {
        do {
            try await camera.preflight()
        } catch {
            throw ShutterError.cameraUnavailable
        }

        let now = clock.now
        let key = dayKeys.key(for: now)
        if try record(for: key) != nil { throw ShutterError.alreadyUsed }

        let record = ShutterRecord(dayKey: key, captureToken: UUID(), consumedAt: now, timeZoneID: dayKeys.calendar.timeZone.identifier)
        context.insert(record)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw ShutterError.claimFailed
        }

        do {
            let data = try await camera.capture()
            guard !data.isEmpty else { throw ShutterError.captureFailed }
            record.stateRaw = ShutterState.processing.rawValue
            try context.save()
            return (record, data)
        } catch {
            record.stateRaw = ShutterState.failedConsumed.rawValue
            record.lastError = "captureOrProcessing"
            try? context.save()
            throw ShutterError.captureFailed
        }
    }

    func markSaved(dayKey: String, pendingReveal: Bool) throws {
        guard let record = try record(for: dayKey) else { throw ShutterError.claimFailed }
        record.stateRaw = (pendingReveal ? ShutterState.pendingReveal : .revealed).rawValue
        try context.save()
    }

    func markDeleted(dayKey: String) throws {
        guard let record = try record(for: dayKey) else { throw ShutterError.claimFailed }
        record.stateRaw = ShutterState.deleted.rawValue
        try context.save()
    }

    func recover() throws {
        let records = try context.fetch(FetchDescriptor<ShutterRecord>())
        for record in records where record.state == .capturing || record.state == .processing {
            record.stateRaw = ShutterState.failedConsumed.rawValue
            record.lastError = "interrupted"
        }
        try context.save()
    }
}
