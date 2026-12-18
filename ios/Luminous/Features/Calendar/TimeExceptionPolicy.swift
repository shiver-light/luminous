import Foundation
import Observation

enum TimeExceptionAction: String, Codable, Sendable {
    case resetShutter
    case reselectInspiration
}

enum TimeExceptionPolicy {
    static let isEnabled: Bool = true

    static var isUnlimited: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    static var shouldTrackUsage: Bool {
        true
    }

    static var shouldShowTimeMarks: Bool {
        true
    }

    static let maximumDailyUsage: Int = 7
}

struct TimeExceptionSpecialDate: Identifiable, Equatable, Sendable {
    let id: String
    let dayKey: String

    static let all: [TimeExceptionSpecialDate] = [
        .init(id: "egg_01", dayKey: "1991-11-01"),
        .init(id: "egg_02", dayKey: "2002-04-29"),
        .init(id: "egg_03", dayKey: "1966-06-09"),
        .init(id: "egg_04", dayKey: "1965-05-21"),
        .init(id: "egg_05", dayKey: "2023-11-05")
    ]

    static func eggID(forCalendarDayKey dayKey: String) -> String? {
        all.first(where: { $0.dayKey == dayKey })?.id
    }
}

enum TimeExceptionUsageStatus: String, Codable, Sendable {
    case pending
    case committed
    case cancelled
}

struct TimeExceptionUsageOperation: Codable, Equatable, Sendable {
    let operationId: String
    let userId: String
    let dayKey: String
    let eggId: String
    var eggIds: [String]?
    var dateKey: String?
    let action: TimeExceptionAction
    var status: TimeExceptionUsageStatus
    let createdAtUTC: String
}

struct TimeExceptionDayUsage: Codable, Equatable, Sendable {
    let userId: String
    let dayKey: String
    var usedEggIds: [String]
    var usedDateKeys: [String]?
    var committedOperationIds: [String]?
}

@MainActor
@Observable
final class TimeExceptionUsageStore {
    static let shared = TimeExceptionUsageStore()

    private(set) var usageRevision: Int = 0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let isUnlimitedOverride: Bool?
    @ObservationIgnored private let dayUsageKey = "time_exception_day_usage_v1"
    @ObservationIgnored private let operationsKey = "time_exception_operations_v1"
    @ObservationIgnored private let localUserIDKey = "time_exception_local_user_id_v1"
    @ObservationIgnored private let migratedLocalUserKey = "time_exception_migrated_local_user_v1"

    init(defaults: UserDefaults = .standard, isUnlimitedOverride: Bool? = nil) {
        self.defaults = defaults
        self.isUnlimitedOverride = isUnlimitedOverride
    }

    private var isUnlimited: Bool {
        isUnlimitedOverride ?? TimeExceptionPolicy.isUnlimited
    }

    private var shouldTrackUsage: Bool {
        TimeExceptionPolicy.shouldTrackUsage
    }

    func resolvedUserId(authenticatedUserId: String?) -> String {
        let localId: String = {
            if let existing = defaults.string(forKey: localUserIDKey), !existing.isEmpty {
                return existing
            }
            let created = "local-\(UUID().uuidString.lowercased())"
            defaults.set(created, forKey: localUserIDKey)
            return created
        }()

        guard let authId = authenticatedUserId, !authId.isEmpty else {
            return localId
        }

        // Inherit local usage into authenticated userId once on first bind so binding
        // neither resets nor loses already-consumed eggs for the same device user.
        let migrationKey = "\(migratedLocalUserKey)_\(authId)"
        if !defaults.bool(forKey: migrationKey) {
            migrateLocalUsage(from: localId, to: authId)
            defaults.set(true, forKey: migrationKey)
        }
        return authId
    }

    func canUse(entry: TimeExceptionResolvedEntry, dayKey: String, userId: String) -> Bool {
        if isUnlimited {
            return true
        }
        let usedEggs = usedEggIds(dayKey: dayKey, userId: userId)
        if entry.eggIds.contains(where: { usedEggs.contains($0) }) {
            return false
        }
        let usedDates = usedDateKeys(dayKey: dayKey, userId: userId)
        if usedDates.contains(entry.dateKey) {
            return false
        }
        return usedCount(dayKey: dayKey, userId: userId) < TimeExceptionPolicy.maximumDailyUsage
    }

    func canUse(eggId: String, dayKey: String, userId: String) -> Bool {
        if isUnlimited {
            return true
        }
        let validIds = Set(TimeExceptionSpecialDate.all.map(\.id)).union(["self_birthday", "partner_birthday"])
        guard validIds.contains(eggId) else {
            return false
        }
        let used = usedEggIds(dayKey: dayKey, userId: userId)
        if used.contains(eggId) {
            return false
        }
        return usedCount(dayKey: dayKey, userId: userId) < TimeExceptionPolicy.maximumDailyUsage
    }

    func isUsed(eggId: String, dayKey: String, userId: String) -> Bool {
        usedEggIds(dayKey: dayKey, userId: userId).contains(eggId)
    }

    func usedCount(dayKey: String, userId: String) -> Int {
        let dayEntry = loadDayUsages().first(where: { $0.userId == userId && $0.dayKey == dayKey })
        let opIdsFromOps = Set(
            loadOperations()
                .filter { $0.userId == userId && $0.dayKey == dayKey && $0.status == .committed }
                .map(\.operationId)
        )
        let opIdsFromDay = Set(dayEntry?.committedOperationIds ?? [])
        let committedOpsCount = opIdsFromOps.union(opIdsFromDay).count
        if committedOpsCount > 0 {
            return committedOpsCount
        }
        return usedEggIds(dayKey: dayKey, userId: userId).count
    }

    func remainingCount(dayKey: String, userId: String) -> Int {
        max(0, TimeExceptionPolicy.maximumDailyUsage - usedCount(dayKey: dayKey, userId: userId))
    }

    func beginUsage(
        eggId: String,
        eggIds: [String]? = nil,
        dateKey: String? = nil,
        dayKey: String,
        userId: String,
        operationId: String,
        action: TimeExceptionAction,
        now: Date = Date()
    ) -> Bool {
        let resolvedEggIds = (eggIds?.isEmpty == false) ? eggIds! : [eggId]
        if !isUnlimited {
            let usedEggs = usedEggIds(dayKey: dayKey, userId: userId)
            guard !resolvedEggIds.contains(where: { usedEggs.contains($0) }) else {
                return false
            }
            if let dateKey, usedDateKeys(dayKey: dayKey, userId: userId).contains(dateKey) {
                return false
            }
            guard usedCount(dayKey: dayKey, userId: userId) < TimeExceptionPolicy.maximumDailyUsage else {
                return false
            }
        }
        var ops = loadOperations()
        if ops.contains(where: { $0.operationId == operationId }) {
            return false
        }
        // Prevent concurrent pending operation on the same (userId, dayKey, eggId) in limited mode.
        if !isUnlimited, ops.contains(where: {
            $0.userId == userId && $0.dayKey == dayKey && $0.eggId == eggId && $0.status == .pending
        }) {
            return false
        }
        let op = TimeExceptionUsageOperation(
            operationId: operationId,
            userId: userId,
            dayKey: dayKey,
            eggId: eggId,
            eggIds: resolvedEggIds,
            dateKey: dateKey,
            action: action,
            status: .pending,
            createdAtUTC: ISO8601DateFormatter().string(from: now)
        )
        ops.append(op)
        saveOperations(ops)
        return true
    }

    func commitUsage(operationId: String) {
        guard shouldTrackUsage else { return }
        var ops = loadOperations()
        guard let idx = ops.firstIndex(where: { $0.operationId == operationId }) else { return }
        if ops[idx].status == .committed {
            return
        }
        ops[idx].status = .committed
        let op = ops[idx]
        saveOperations(ops)

        let idsToAdd = (op.eggIds?.isEmpty == false) ? op.eggIds! : [op.eggId]
        var days = loadDayUsages()
        if let dIdx = days.firstIndex(where: { $0.userId == op.userId && $0.dayKey == op.dayKey }) {
            for id in idsToAdd where !days[dIdx].usedEggIds.contains(id) {
                days[dIdx].usedEggIds.append(id)
            }
            if let dk = op.dateKey {
                var dates = days[dIdx].usedDateKeys ?? []
                if !dates.contains(dk) { dates.append(dk) }
                days[dIdx].usedDateKeys = dates
            }
            var committed = days[dIdx].committedOperationIds ?? []
            if !committed.contains(op.operationId) { committed.append(op.operationId) }
            days[dIdx].committedOperationIds = committed
        } else {
            days.append(
                TimeExceptionDayUsage(
                    userId: op.userId,
                    dayKey: op.dayKey,
                    usedEggIds: idsToAdd,
                    usedDateKeys: op.dateKey.map { [$0] },
                    committedOperationIds: [op.operationId]
                )
            )
        }
        saveDayUsages(days)
        usageRevision &+= 1
    }

    private func usedDateKeys(dayKey: String, userId: String) -> Set<String> {
        let dayEntry = loadDayUsages().first(where: { $0.userId == userId && $0.dayKey == dayKey })
        let committedDates = loadOperations()
            .filter { $0.userId == userId && $0.dayKey == dayKey && $0.status == .committed }
            .compactMap(\.dateKey)
        return Set(dayEntry?.usedDateKeys ?? []).union(committedDates)
    }

    func cancelUsage(operationId: String) {
        guard shouldTrackUsage else { return }
        var ops = loadOperations()
        guard let idx = ops.firstIndex(where: { $0.operationId == operationId }) else { return }
        if ops[idx].status == .committed {
            return
        }
        ops[idx].status = .cancelled
        saveOperations(ops)
    }

    private func usedEggIds(dayKey: String, userId: String) -> Set<String> {
        let dayEntry = loadDayUsages().first(where: { $0.userId == userId && $0.dayKey == dayKey })
        let committedOps = loadOperations()
            .filter { $0.userId == userId && $0.dayKey == dayKey && $0.status == .committed }
            .flatMap { ($0.eggIds?.isEmpty == false) ? $0.eggIds! : [$0.eggId] }
        return Set(dayEntry?.usedEggIds ?? []).union(committedOps)
    }

    private func migrateLocalUsage(from localId: String, to authId: String) {
        var days = loadDayUsages()
        let localDays = days.filter { $0.userId == localId }
        for localDay in localDays {
            if let authIdx = days.firstIndex(where: { $0.userId == authId && $0.dayKey == localDay.dayKey }) {
                let merged = Array(Set(days[authIdx].usedEggIds).union(localDay.usedEggIds)).sorted()
                days[authIdx].usedEggIds = merged
            } else {
                days.append(TimeExceptionDayUsage(userId: authId, dayKey: localDay.dayKey, usedEggIds: localDay.usedEggIds))
            }
        }
        days.removeAll { $0.userId == localId }
        saveDayUsages(days)

        var ops = loadOperations()
        for idx in ops.indices where ops[idx].userId == localId {
            let old = ops[idx]
            ops[idx] = TimeExceptionUsageOperation(
                operationId: old.operationId,
                userId: authId,
                dayKey: old.dayKey,
                eggId: old.eggId,
                action: old.action,
                status: old.status,
                createdAtUTC: old.createdAtUTC
            )
        }
        saveOperations(ops)
    }

    private func loadDayUsages() -> [TimeExceptionDayUsage] {
        guard let data = defaults.data(forKey: dayUsageKey) else { return [] }
        return (try? JSONDecoder().decode([TimeExceptionDayUsage].self, from: data)) ?? []
    }

    private func saveDayUsages(_ items: [TimeExceptionDayUsage]) {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: dayUsageKey)
        }
    }

    private func loadOperations() -> [TimeExceptionUsageOperation] {
        guard let data = defaults.data(forKey: operationsKey) else { return [] }
        return (try? JSONDecoder().decode([TimeExceptionUsageOperation].self, from: data)) ?? []
    }

    private func saveOperations(_ items: [TimeExceptionUsageOperation]) {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: operationsKey)
        }
    }
}
