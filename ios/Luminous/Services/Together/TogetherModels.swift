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
