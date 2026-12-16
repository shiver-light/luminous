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

enum TogetherCaptureMode: String, Codable, CaseIterable, Sendable, Equatable {
    case samePrompt
    case twoHalves

    var wireCaptureFormat: String {
        switch self {
        case .samePrompt: return "single"
        case .twoHalves: return "halfFrame"
        }
    }

    var title: String {
        switch self {
        case .samePrompt: return "共同命题"
        case .twoHalves: return "双人半格"
        }
    }

    var englishTitle: String {
        switch self {
        case .samePrompt: return "SAME PROMPT"
        case .twoHalves: return "TWO HALVES"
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
