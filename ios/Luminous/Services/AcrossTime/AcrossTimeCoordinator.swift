import Foundation
import SwiftData

@MainActor
final class AcrossTimeCoordinator {
    private let context: ModelContext
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(context: ModelContext) {
        self.context = context
    }

    func activePendingWork(todayKey: String) throws -> AcrossTimeWork? {
        let all = try fetchAllWorks()
        guard var pending = all.first(where: { $0.state.isPendingContinuation }) else {
            return nil
        }
        let updated = pending.effectiveState(on: todayKey)
        if updated != pending.state {
            pending.state = updated
            pending.updatedAt = Date()
            try save(work: pending)
        }
        return pending
    }

    func work(forID workID: String) throws -> AcrossTimeWork? {
        let descriptor = FetchDescriptor<AcrossTimeWorkRecord>(predicate: #Predicate { $0.workID == workID })
        guard let rec = try context.fetch(descriptor).first else { return nil }
        return try decoder.decode(AcrossTimeWork.self, from: rec.payloadData)
    }

    func work(forDayKey dayKey: String) throws -> AcrossTimeWork? {
        let all = try fetchAllWorks()
        return all.first { $0.firstCaptureDate == dayKey || $0.secondCaptureDate == dayKey }
    }

    private var hasAcrossTimeSchema: Bool {
        context.container.schema.entities.contains { $0.name == "AcrossTimeWorkRecord" }
    }

    func fetchAllWorks() throws -> [AcrossTimeWork] {
        guard hasAcrossTimeSchema else { return [] }
        let records = try context.fetch(FetchDescriptor<AcrossTimeWorkRecord>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        ))
        return records.compactMap { try? decoder.decode(AcrossTimeWork.self, from: $0.payloadData) }
    }

    func save(work: AcrossTimeWork) throws {
        guard hasAcrossTimeSchema else { return }
        let data = try encoder.encode(work)
        let targetID = work.workID
        let descriptor = FetchDescriptor<AcrossTimeWorkRecord>(predicate: #Predicate { $0.workID == targetID })
        if let existing = try context.fetch(descriptor).first {
            existing.formatRaw = work.format.rawValue
            existing.stateRaw = work.state.rawValue
            existing.firstDayKey = work.firstCaptureDate
            existing.secondDayKey = work.secondCaptureDate
            existing.updatedAt = work.updatedAt
            existing.payloadData = data
        } else {
            let record = AcrossTimeWorkRecord(work: work, payloadData: data)
            context.insert(record)
        }
        try context.save()
    }

    /// Ends an unfinished first-frame work and preserves frame 1 as an independent single artwork.
    @discardableResult
    func finalizeAsSingle(workID: String, now: Date = Date()) throws -> AcrossTimeWork? {
        guard var work = try self.work(forID: workID),
              work.secondCapture == nil,
              work.state == .waitingForSecond || work.state == .readyForSecond || work.state == .recoverableError else {
            return nil
        }
        work.state = .finalizedAsSingle
        work.updatedAt = now
        try save(work: work)
        return work
    }

    /// Time Exception easter egg compatibility: handles day-1 or day-2 reset safely.
    func handleDayReset(dayKey: String, now: Date = Date()) throws {
        guard var work = try self.work(forDayKey: dayKey) else { return }
        if work.firstCaptureDate == dayKey && work.secondCapture == nil {
            let targetID = work.workID
            let descriptor = FetchDescriptor<AcrossTimeWorkRecord>(predicate: #Predicate { $0.workID == targetID })
            if let rec = try context.fetch(descriptor).first {
                context.delete(rec)
                try context.save()
            }
        } else if work.secondCaptureDate == dayKey {
            work.secondCapture = nil
            work.secondCaptureDate = nil
            work.finalImageName = nil
            work.finalThumbnailName = nil
            work.finalRevealAt = nil
            work.finalDevelopmentSnapshot = nil
            work.recoveryStage = nil
            work.state = .readyForSecond
            work.updatedAt = now
            try save(work: work)
        }
    }

    static func nextDayKey(after dayKey: String, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: dayKey),
              let next = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: date) else {
            return dayKey
        }
        return formatter.string(from: next)
    }
}
