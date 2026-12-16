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
        let isColorPair = candidate.promptType == "colorPair" && candidate.colorHexA != nil && candidate.colorHexB != nil

        let p0 = hasDualPrompt ? (candidate.firstPrompt ?? candidate.promptTitle) : (isFree ? "自由拍摄" : candidate.promptTitle)
        let p1 = hasDualPrompt ? (candidate.secondPrompt ?? candidate.promptTitle) : (isFree ? "自由拍摄" : candidate.promptTitle)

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

struct PhotoSyncTask: Codable, Identifiable, Sendable, Equatable {
    var id: String { taskId }
    let taskId: String
    let sessionId: String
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
}
