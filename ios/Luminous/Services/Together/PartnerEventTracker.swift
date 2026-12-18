import Foundation

enum PartnerEventType: Equatable, Sendable {
    case pairingEstablished
    case pairingDissolved
    case promptSelected(title: String?)
    case promptReset
    case partnerCaptured
    case partnerShutterReset
    case artworkReady(TogetherCaptureMode)

    var message: String {
        switch self {
        case .pairingEstablished:
            return "你们开始共同记录时间了。"
        case .pairingDissolved:
            return "共同摄影已结束。"
        case .promptSelected(let title):
            if let title, !title.isEmpty {
                return "对方选择了「\(title)」。"
            }
            return "今天的共同灵感已确定。"
        case .promptReset:
            return "今天的灵感可以重新选择了。"
        case .partnerCaptured:
            return "对方完成了今天的拍摄。"
        case .partnerShutterReset:
            return "对方重新获得了今天的快门。"
        case .artworkReady(let mode):
            switch mode {
            case .twoHalves:
                return "你们的半格照片已显影。"
            case .doubleExposure:
                return "两束光，终于重叠。"
            case .samePrompt:
                return "今天的两张照片，相遇了。"
            }
        }
    }
}

struct PartnerEvent: Identifiable, Equatable, Sendable {
    let id: String
    let type: PartnerEventType
    let dedupeKey: String
    let message: String

    init(type: PartnerEventType, dedupeKey: String) {
        self.id = "\(dedupeKey)#\(UUID().uuidString.prefix(8))"
        self.type = type
        self.dedupeKey = dedupeKey
        self.message = type.message
    }
}

final class PartnerEventTracker {
    private let defaults: UserDefaults?
    private let storageKey: String
    private var seenKeysOrder: [String] = []
    private var seenKeysSet: Set<String> = []
    private let maxSeenKeys = 160

    init(defaults: UserDefaults? = .standard, storageKey: String = "luminous_partner_seen_events_v1") {
        self.defaults = defaults
        self.storageKey = storageKey
        if let saved = defaults?.stringArray(forKey: storageKey) {
            self.seenKeysOrder = saved
            self.seenKeysSet = Set(saved)
        }
    }

    func markHandled(_ dedupeKey: String) {
        guard !seenKeysSet.contains(dedupeKey) else { return }
        seenKeysSet.insert(dedupeKey)
        seenKeysOrder.append(dedupeKey)
        if seenKeysOrder.count > maxSeenKeys {
            let overflow = seenKeysOrder.count - maxSeenKeys
            for key in seenKeysOrder.prefix(overflow) {
                seenKeysSet.remove(key)
            }
            seenKeysOrder.removeFirst(overflow)
        }
        defaults?.set(seenKeysOrder, forKey: storageKey)
    }

    func markLocalPromptReset(sessionId: String, revision: Int64) {
        markHandled("promptReset:\(sessionId):\(revision)")
    }

    func markLocalPromptConfirm(sessionId: String, revision: Int64) {
        markHandled("promptSelected:\(sessionId):\(revision)")
    }

    func markLocalPairingEstablished(pairingId: String) {
        markHandled("pairingEstablished:\(pairingId)")
    }

    func markLocalPairingDissolved(pairingId: String) {
        markHandled("pairingDissolved:\(pairingId)")
    }

    func evaluatePairingTransition(
        previousState: BetweenUsRelationshipState,
        nextState: BetweenUsRelationshipState,
        pairingId: String?,
        isInitialHydration: Bool
    ) -> PartnerEvent? {
        guard !isInitialHydration, let pairingId, !pairingId.isEmpty else { return nil }
        if previousState == .invitationPending && nextState == .paired {
            return emitIfNew(type: .pairingEstablished, dedupeKey: "pairingEstablished:\(pairingId)")
        }
        if previousState == .paired && nextState == .unpaired {
            return emitIfNew(type: .pairingDissolved, dedupeKey: "pairingDissolved:\(pairingId)")
        }
        return nil
    }

    func evaluateSessionTransition(
        previous: TogetherSessionPayload?,
        incoming: TogetherSessionPayload,
        myUserId: String,
        persistedPartnerShot: Bool,
        isInitialHydration: Bool
    ) -> [PartnerEvent] {
        guard !isInitialHydration else { return [] }
        var events: [PartnerEvent] = []
        let sameSession = (previous?.sessionId == incoming.sessionId)
        let prev = sameSession ? previous : nil

        let isA = (incoming.userAId == myUserId)
        let partnerShotBefore = isA ? (prev?.userBShotAt != nil) : (prev?.userAShotAt != nil)
        let partnerShotNow = isA ? (incoming.userBShotAt != nil) : (incoming.userAShotAt != nil)
        let hadPartnerShot = partnerShotBefore || persistedPartnerShot

        let lockedBefore = (prev?.captureFormatLocked == true) || (prev?.selectionLockedAt != nil)
        let lockedNow = (incoming.captureFormatLocked == true) || (incoming.selectionLockedAt != nil)

        if lockedBefore && !lockedNow {
            if let ev = emitIfNew(type: .promptReset, dedupeKey: "promptReset:\(incoming.sessionId):\(incoming.revision)") {
                events.append(ev)
            }
        } else if lockedNow,
                  let selectedBy = incoming.selectedByUserId,
                  !selectedBy.isEmpty,
                  selectedBy != myUserId {
            let selectionChanged = !lockedBefore ||
                prev?.selectionLockedAt != incoming.selectionLockedAt ||
                prev?.selectedByUserId != incoming.selectedByUserId ||
                prev?.myResolvedPrompt?.promptId != incoming.myResolvedPrompt?.promptId
            if selectionChanged {
                let title = incoming.myResolvedPrompt?.promptTitle
                if let ev = emitIfNew(type: .promptSelected(title: title), dedupeKey: "promptSelected:\(incoming.sessionId):\(incoming.revision)") {
                    events.append(ev)
                }
            }
        }

        if partnerShotNow && !partnerShotBefore {
            if let ev = emitIfNew(type: .partnerCaptured, dedupeKey: "partnerCaptured:\(incoming.sessionId):\(incoming.revision)") {
                events.append(ev)
            }
        } else if !partnerShotNow && hadPartnerShot {
            if let ev = emitIfNew(type: .partnerShutterReset, dedupeKey: "partnerShutterReset:\(incoming.sessionId):\(incoming.revision)") {
                events.append(ev)
            }
        }

        return events
    }

    func evaluateArtworkReady(
        sessionId: String,
        dayKey: String,
        mode: TogetherCaptureMode,
        isInitialHydration: Bool
    ) -> PartnerEvent? {
        guard !isInitialHydration else { return nil }
        return emitIfNew(type: .artworkReady(mode), dedupeKey: "artworkReady:\(sessionId):\(dayKey)")
    }

    private func emitIfNew(type: PartnerEventType, dedupeKey: String) -> PartnerEvent? {
        guard !seenKeysSet.contains(dedupeKey) else { return nil }
        markHandled(dedupeKey)
        return PartnerEvent(type: type, dedupeKey: dedupeKey)
    }
}
