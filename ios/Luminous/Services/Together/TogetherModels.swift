import Foundation

enum BetweenUsRelationshipState: String, Codable, Sendable, Equatable {
    case unregistered
    case unpaired
    case creatingInvitation
    case invitationPending
    case awaitingConfirmation
    case paired
    case unpairing
    case disconnected
    case recoverableError
}

enum CaptureScope: String, Codable, Sendable, Equatable {
    case personal
    case together

    var title: String {
        switch self {
        case .personal: return "个人"
        case .together: return "彼此"
        }
    }
}

enum CaptureSchedule: String, Codable, CaseIterable, Sendable, Equatable {
    case sameDay
    case acrossDays

    var title: String {
        switch self {
        case .sameDay: return "同日"
        case .acrossDays: return "跨日"
        }
    }
}

enum TogetherInspirationMode: String, Codable, CaseIterable, Sendable, Equatable {
    case chooseOneOfThree
    case random
    case free

    var title: String {
        switch self {
        case .chooseOneOfThree: return "三选一"
        case .random: return "每日随机"
        case .free: return "无主题"
        }
    }
}

enum TogetherLifecycleState: String, Codable, Sendable, Equatable {
    case available
    case configured
    case partial
    case developing
    case completed
    case expired
    case cancelled
}

struct ResolvedPromptAssignment: Sendable, Equatable {
    let fullTitle: String
    let englishTitle: String
    let myPrompt: String
    let partnerPrompt: String
    let myColorHex: String?
    let partnerColorHex: String?
    let myFrameIndex: Int
    let partnerFrameIndex: Int
    let myExposureIndex: Int
    let partnerExposureIndex: Int
    let myScheduledDay: String
    let emphasizedHalf: Int // 0 = left/first, 1 = right/second
}

enum PromptAssignmentResolver {
    static func resolve(
        candidate: TogetherPromptCandidate,
        schedule: CaptureSchedule,
        userAId: String,
        userBId: String,
        currentUserId: String?,
        roleTurn: String
    ) -> ResolvedPromptAssignment {
        let firstIsA = (roleTurn != "B")
        let amIFirst = (currentUserId == userAId) ? firstIsA : (currentUserId == userBId ? !firstIsA : true)
        let myIdx = amIFirst ? 0 : 1
        let partnerIdx = 1 - myIdx

        let isFree = candidate.promptType == "free"
        let hasDualPrompt = (candidate.firstPrompt?.isEmpty == false) && (candidate.secondPrompt?.isEmpty == false)
        let isColorPair = candidate.promptType == "colorPair" &&
            (candidate.colorHexA?.isEmpty == false) && (candidate.colorHexB?.isEmpty == false)

        let p0: String
        let p1: String
        if isColorPair {
            p0 = (candidate.colorNameA?.isEmpty == false ? candidate.colorNameA : nil) ??
                (candidate.firstPrompt?.isEmpty == false ? candidate.firstPrompt : nil) ??
                candidate.promptTitle
            p1 = (candidate.colorNameB?.isEmpty == false ? candidate.colorNameB : nil) ??
                (candidate.secondPrompt?.isEmpty == false ? candidate.secondPrompt : nil) ??
                candidate.promptTitle
        } else if hasDualPrompt {
            p0 = candidate.firstPrompt ?? candidate.promptTitle
            p1 = candidate.secondPrompt ?? candidate.promptTitle
        } else if isFree {
            p0 = "无题"
            p1 = "无题"
        } else {
            p0 = candidate.promptTitle
            p1 = candidate.promptTitle
        }

        let c0 = candidate.colorHexA
        let c1 = isColorPair ? candidate.colorHexB : candidate.colorHexA

        let day0 = "TODAY"
        let day1 = (schedule == .acrossDays) ? "TOMORROW" : "TODAY"

        return ResolvedPromptAssignment(
            fullTitle: candidate.promptTitle,
            englishTitle: candidate.englishTitle ?? "",
            myPrompt: amIFirst ? p0 : p1,
            partnerPrompt: amIFirst ? p1 : p0,
            myColorHex: amIFirst ? c0 : c1,
            partnerColorHex: amIFirst ? c1 : c0,
            myFrameIndex: myIdx,
            partnerFrameIndex: partnerIdx,
            myExposureIndex: myIdx,
            partnerExposureIndex: partnerIdx,
            myScheduledDay: amIFirst ? day0 : day1,
            emphasizedHalf: myIdx
        )
    }
}

enum TogetherCaptureMode: String, Codable, CaseIterable, Sendable, Equatable {
    case samePrompt
    case twoHalves
    case doubleExposure

    var wireCaptureFormat: String {
        switch self {
        case .samePrompt: return "single"
        case .twoHalves: return "halfFrame"
        case .doubleExposure: return "doubleExposure"
        }
    }

    var title: String {
        switch self {
        case .samePrompt: return "同题"
        case .twoHalves: return "半格"
        case .doubleExposure: return "双曝"
        }
    }

    var englishTitle: String {
        switch self {
        case .samePrompt: return "TOGETHER"
        case .twoHalves: return "HALF FRAME"
        case .doubleExposure: return "DOUBLE EXPOSURE"
        }
    }

    var isComposedFormat: Bool {
        self == .twoHalves || self == .doubleExposure
    }

    static func parse(_ raw: String?) -> TogetherCaptureMode? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        switch trimmed {
        case "single", "samePrompt":
            return .samePrompt
        case "halfFrame":
            return .twoHalves
        case "doubleExposure":
            return .doubleExposure
        default:
            NSLog("[TogetherCaptureMode] unknown wire captureFormat: %@", trimmed)
            return nil
        }
    }

    static func resolve(confirmed: String?, fallback: String?) -> TogetherCaptureMode? {
        if let trimmed = confirmed?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            return parse(trimmed)
        }
        return parse(fallback)
    }
}

enum ArtworkPresentationTarget: String, Hashable, Sendable {
    case mine
    case partner
    case composed
    case role01
    case role02
}

struct CapturePromptPresentation: Equatable, Sendable {
    let scope: String // "together" | "personal"
    let sessionId: String?
    let dayKey: String
    let promptId: String?
    let promptType: String?
    let fullTitle: String
    let englishTitle: String?
    let myPrompt: String
    let partnerPrompt: String?
    let myColorHex: String?
    let partnerColorHex: String?
    let assignmentIndex: Int
    let partnerAssignmentIndex: Int
    let frameIndex: Int
    let exposureIndex: Int
    let captureFormat: TogetherCaptureMode?
    let captureSchedule: String
    let scheduledDay: String?
    let isDualPrompt: Bool
    let isColorPair: Bool
    let isConfirmed: Bool
    let isFreestyle: Bool

    var cameraEyebrow: String {
        if scope == "together" {
            if isFreestyle { return "FREESTYLE / BETWEEN US" }
            if !isConfirmed { return "BETWEEN US" }
            let step = (assignmentIndex == 1) ? "02/02" : "01/02"
            if isColorPair { return "COLOR PAIR · \(step)" }
            switch captureFormat {
            case .twoHalves:
                return "HALF FRAME · \(step)"
            case .doubleExposure:
                return "DOUBLE EXPOSURE · \(step)"
            case .samePrompt, .none:
                return isDualPrompt ? "BETWEEN US · \(step)" : "BETWEEN US"
            }
        }
        if isFreestyle { return "FREESTYLE / 今日灵光" }
        if captureSchedule == "acrossDays" {
            let step = (assignmentIndex == 1) ? "02/02" : "01/02"
            return "ACROSS DAYS · \(step)"
        }
        return "\(promptType?.uppercased() ?? "POETRY") / 今日灵光"
    }

    var cameraTitle: String {
        if isFreestyle { return "今日，无题。" }
        return myPrompt
    }
}

enum CapturePromptResolver {
    static func resolve(
        togetherSession: TogetherSessionPayload?,
        isPaired: Bool,
        isTogetherScope: Bool,
        myUserId: String?,
        personalMode: InspirationMode?,
        personalPrompt: PhotoPrompt?,
        acrossTimeWork: AcrossTimeWork?,
        dayKey: String
    ) -> CapturePromptPresentation {
        if isPaired && isTogetherScope, let ts = togetherSession {
            let mode = TogetherCaptureMode.resolve(
                confirmed: ts.confirmedCaptureFormat,
                fallback: ts.captureFormat
            )
            let isFreestyle = (ts.selectionMode == "free") ||
                (ts.myResolvedPrompt?.promptTitle == "无题")
            let isConfirmed = isFreestyle ||
                ts.selectionLocked == true ||
                ts.alreadyConfirmed == true ||
                ts.myResolvedPrompt != nil ||
                !(ts.myChoiceId ?? "").isEmpty

            let sortedAssignments = (ts.assignments ?? []).sorted { $0.assignmentIndex < $1.assignmentIndex }
            let myAssign = sortedAssignments.first(where: { $0.userId == myUserId })
            let partnerAssign = sortedAssignments.first(where: { $0.userId != myUserId })
                ?? sortedAssignments.first(where: { $0.assignmentIndex != (myAssign?.assignmentIndex ?? 0) })

            let myIdx = myAssign?.assignmentIndex ?? ((ts.userAId == myUserId) ? 0 : 1)
            let partnerIdx = partnerAssign?.assignmentIndex ?? (myIdx == 0 ? 1 : 0)

            let resolvedFullTitle = ts.myResolvedPrompt?.promptTitle
                ?? personalPrompt?.title
                ?? (isFreestyle ? "今日，无题。" : (isConfirmed ? "今日共同灵感" : "等待选择共同灵感"))

            let myPromptText: String = {
                if isFreestyle { return "今日，无题。" }
                if !isConfirmed { return "等待选择共同灵感" }
                if let ap = myAssign?.assignedPrompt, !ap.isEmpty { return ap }
                if let hint = ts.myResolvedPrompt?.hint, !hint.isEmpty,
                   sortedAssignments.count >= 2 {
                    return hint
                }
                return resolvedFullTitle
            }()

            let partnerPromptText = partnerAssign?.assignedPrompt
            let myColor = myAssign?.assignedColorHex
            let partnerColor = partnerAssign?.assignedColorHex
            let isColorPair = (myColor != nil && partnerColor != nil) ||
                (personalPrompt?.themeType == .colorPair)
            let isDualPrompt = isColorPair ||
                (myPromptText != partnerPromptText && partnerPromptText != nil && !partnerPromptText!.isEmpty) ||
                (myPromptText != resolvedFullTitle && isConfirmed && !isFreestyle)

            return CapturePromptPresentation(
                scope: "together",
                sessionId: ts.sessionId,
                dayKey: ts.sessionDate,
                promptId: ts.myResolvedPrompt?.promptId,
                promptType: personalPrompt?.themeType.rawValue,
                fullTitle: resolvedFullTitle,
                englishTitle: nil,
                myPrompt: myPromptText,
                partnerPrompt: partnerPromptText,
                myColorHex: myColor,
                partnerColorHex: partnerColor,
                assignmentIndex: myIdx,
                partnerAssignmentIndex: partnerIdx,
                frameIndex: myAssign?.frameIndex ?? myIdx,
                exposureIndex: myAssign?.exposureIndex ?? myIdx,
                captureFormat: mode,
                captureSchedule: ts.captureSchedule ?? "sameDay",
                scheduledDay: myAssign?.scheduledDay,
                isDualPrompt: isDualPrompt,
                isColorPair: isColorPair,
                isConfirmed: isConfirmed,
                isFreestyle: isFreestyle
            )
        }

        if let work = acrossTimeWork {
            let isSecond = (work.state == .readyForSecond)
            let snap = work.pairedPromptSnapshot
            let stepPrompt = isSecond ? (snap?.secondPrompt ?? snap?.title) : (snap?.firstPrompt ?? snap?.title)
            let full = snap?.title ?? personalPrompt?.title ?? "今日命题"
            return CapturePromptPresentation(
                scope: "personal",
                sessionId: nil,
                dayKey: dayKey,
                promptId: snap?.id ?? personalPrompt?.id,
                promptType: personalPrompt?.themeType.rawValue,
                fullTitle: full,
                englishTitle: snap?.englishTitle ?? personalPrompt?.englishTitle,
                myPrompt: stepPrompt ?? full,
                partnerPrompt: nil,
                myColorHex: personalPrompt?.visual?.colors?.first,
                partnerColorHex: nil,
                assignmentIndex: isSecond ? 1 : 0,
                partnerAssignmentIndex: isSecond ? 0 : 1,
                frameIndex: isSecond ? 1 : 0,
                exposureIndex: isSecond ? 1 : 0,
                captureFormat: nil,
                captureSchedule: "acrossDays",
                scheduledDay: nil,
                isDualPrompt: snap != nil,
                isColorPair: false,
                isConfirmed: true,
                isFreestyle: false
            )
        }

        let isFreestyle = (personalMode == .freestyle)
        let title = isFreestyle ? "今日，无题。" : (personalPrompt?.title ?? "等待灵光")
        return CapturePromptPresentation(
            scope: "personal",
            sessionId: nil,
            dayKey: dayKey,
            promptId: personalPrompt?.id,
            promptType: personalPrompt?.themeType.rawValue,
            fullTitle: title,
            englishTitle: personalPrompt?.englishTitle,
            myPrompt: title,
            partnerPrompt: nil,
            myColorHex: personalPrompt?.visual?.colors?.first,
            partnerColorHex: nil,
            assignmentIndex: 0,
            partnerAssignmentIndex: 1,
            frameIndex: 0,
            exposureIndex: 0,
            captureFormat: nil,
            captureSchedule: "sameDay",
            scheduledDay: nil,
            isDualPrompt: false,
            isColorPair: personalPrompt?.themeType == .colorPair,
            isConfirmed: personalPrompt != nil || isFreestyle,
            isFreestyle: isFreestyle
        )
    }
}

enum TogetherSelectionMode: String, Codable, CaseIterable, Sendable, Equatable {
    case threeChoice
    case random
    case free
    case pickForPartner

    var title: String {
        switch self {
        case .threeChoice: return "共同三选一"
        case .random: return "共同随机"
        case .free: return "自由拍摄"
        case .pickForPartner: return "为你选题"
        }
    }

    var ruleDescription: String {
        switch self {
        case .threeChoice:
            return "双方看到相同的三个候选。同选即同题；双人半格异选各拍自己；严格共同命题分歧时由当轮决定者（首次 A，完成后轮换）决定。"
        case .random:
            return "由服务端一次性固化共同题目快照，双方接受后直接锁定。"
        case .free:
            return "无固定命题，各自记录当下，双方接受后直接锁定。"
        case .pickForPartner:
            return "仅双人半格开放：各自从三个固定候选中为对方选一题，双方提交后互换。"
        }
    }
}

enum TogetherCadenceMode: String, Codable, CaseIterable, Sendable, Equatable {
    case occasional
    case daily
    case weekly
    case weekend

    var title: String {
        switch self {
        case .occasional: return "偶尔一起"
        case .daily: return "每天"
        case .weekly: return "每周指定一天"
        case .weekend: return "周末"
        }
    }
}

enum TogetherEligibilityBanner: String, Sendable, Equatable {
    case startToday = "开始今日摄影"
    case startTomorrow = "明天开始"
    case waitingConfirmation = "等待确认"
}

enum TogetherSessionUIState: String, Sendable, Equatable {
    case idle
    case awaitingPartner
    case active
    case capturedLocally
    case uploading
    case waitingForPartner
    case developing
    case readyToReveal
    case completed
    case syncFailed
    case cancelled
}

enum TimelineScope: String, Sendable, Equatable {
    case personal
    case together
}

enum TimelineDisplayMode: String, Sendable, Equatable {
    case photo
    case chroma
}

struct TogetherPrivacySettings: Codable, Sendable, Equatable {
    var sharedReminderEnabled: Bool = false
    var shareCity: Bool = false
    var shareWeather: Bool = false
    var shareTemperature: Bool = false
    var shareDirection: Bool = false
    var shareOrientation: Bool = false
    var shareDeviceModel: Bool = false
}

enum PhotoSyncTaskState: String, Codable, Sendable, Equatable {
    case pending
    case preparing
    case uploading
    case verifying
    case completed
    case retryScheduled
    case failed
    case cancelled
}

struct CaptureContextSnapshot: Codable, Sendable, Equatable {
    var schemaVersion: Int = 1
    let dayKey: String
    let scope: String // "personal" | "together"
    let promptId: String
    let promptTitle: String
    let englishTitle: String?
    let promptType: String
    let catalogVersion: String
    let visualSeed: Int64
    let firstPrompt: String?
    let secondPrompt: String?
    let colorHexA: String?
    let colorHexB: String?
    let captureFormat: String
    let captureSchedule: String
    let inspirationMode: String
    let pairingId: String?
    let sessionId: String?
    let assignmentIndex: Int?
    let assignedPrompt: String?
    let assignedColor: String?
    let frameIndex: Int?
    let exposureIndex: Int?
    let capturedAt: Date
    let personalRevealAt: Date
}

struct PhotoSyncTask: Codable, Identifiable, Sendable, Equatable {
    var id: String { taskId }
    let taskId: String
    let sessionId: String
    var pairingId: String? = nil
    var uploaderUserId: String? = nil
    var assignmentIndex: Int? = nil
    let localCaptureId: String
    var remotePhotoId: String?
    let localFilePath: String
    var remoteStorageKey: String?
    var state: PhotoSyncTaskState
    var retryCount: Int
    var nextRetryAt: Date?
    var lastError: String?
    let createdAt: Date
    var updatedAt: Date
    let contentSha256: String
    let idempotencyKey: String
    let halfFrameSlot: String?
    let revealDelaySeconds: Int?
    var renderMeta: String? = nil
}
