import Foundation
import SwiftData

enum CaptureFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case single
    case halfFrame
    case doubleExposure

    var id: String { rawValue }

    var chineseName: String {
        switch self {
        case .single: return "单幅"
        case .halfFrame: return "半格"
        case .doubleExposure: return "双曝"
        }
    }

    var englishName: String {
        switch self {
        case .single: return "SINGLE"
        case .halfFrame: return "HALF FRAME"
        case .doubleExposure: return "DOUBLE EXPOSURE"
        }
    }

    var shortDescriptionZh: String {
        switch self {
        case .single: return "一天，一个瞬间。"
        case .halfFrame: return "两个瞬间，彼此相邻。"
        case .doubleExposure: return "让昨天的光，落在今天。"
        }
    }

    var isAcrossTime: Bool {
        self != .single
    }
}

enum AcrossTimeIntervalType: String, Codable, CaseIterable, Sendable {
    case nextDay
    case sevenDays
    case oneMonth
    case oneYear
    case customDate
}

enum AcrossTimeWorkState: String, Codable, CaseIterable, Sendable {
    case draft
    case capturingFirst
    case waitingForSecond
    case readyForSecond
    case capturingSecond
    case compositing
    case completed
    case finalizedAsSingle
    case recoverableError

    var isPendingContinuation: Bool {
        switch self {
        case .waitingForSecond, .readyForSecond, .capturingSecond, .compositing, .recoverableError:
            return true
        case .draft, .capturingFirst, .completed, .finalizedAsSingle:
            return false
        }
    }
}

enum DoubleExposureBlendMode: String, Codable, CaseIterable, Sendable {
    case screen
    case lighten
    case exposureBlend
}

enum DoubleExposurePreviewMode: String, Codable, CaseIterable, Sendable {
    case ghost
    case live
    case clear

    var next: DoubleExposurePreviewMode {
        switch self {
        case .ghost: return .live
        case .live: return .clear
        case .clear: return .ghost
        }
    }

    var label: String {
        switch self {
        case .ghost: return "GHOST"
        case .live: return "LIVE"
        case .clear: return "CLEAR"
        }
    }
}

struct PairedPrompt: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let format: String
    let title: String
    let englishTitle: String
    let firstPrompt: String
    let secondPrompt: String
    let visualType: String
    let visualVariant: String
    let visualSeed: Int
    var colors: [String]? = nil
    var compositionTip: String? = nil
    var contentVersion: Int = 1

    var captureFormat: CaptureFormat {
        CaptureFormat(rawValue: format) ?? .halfFrame
    }
}

struct CaptureRecordSnapshot: Codable, Equatable, Sendable {
    var captureID: String
    var workID: String
    var frameIndex: Int
    var capturedAt: Date
    var effectiveDayID: String
    var timeZoneIdentifier: String
    var sourceImageName: String
    var thumbnailName: String
    var revealAt: Date
    var momentData: Data?
    var developmentSnapshot: DevelopmentSnapshot?
    var filmProfileID: String?
    var paperProfileID: String?
    var filmSeed: UInt64?
    var chromaSignature: ChromaSignature? = nil
}

struct AcrossTimeWork: Codable, Equatable, Identifiable, Sendable {
    var workID: String
    var format: CaptureFormat
    var state: AcrossTimeWorkState
    var createdAt: Date
    var updatedAt: Date
    var firstCapture: CaptureRecordSnapshot?
    var secondCapture: CaptureRecordSnapshot?
    var firstCaptureDate: String
    var secondCaptureDate: String?
    var earliestSecondCaptureDate: String
    var intervalType: AcrossTimeIntervalType = .nextDay
    var pairedPromptSnapshot: PairedPrompt?
    var inspirationModeRaw: String
    var filmProfileID: String?
    var paperProfileID: String?
    var filmSeed: UInt64?
    var blendMode: DoubleExposureBlendMode = .screen
    var finalDevelopmentSnapshot: DevelopmentSnapshot?
    var finalImageName: String?
    var finalThumbnailName: String?
    var finalRevealAt: Date?
    var finalChromaSignature: ChromaSignature? = nil
    var recoveryStage: String?
    var schemaVersion: Int = 1

    var id: String { workID }

    var activeFrameIndex: Int {
        firstCapture == nil ? 1 : 2
    }

    func effectiveState(on todayKey: String) -> AcrossTimeWorkState {
        switch state {
        case .waitingForSecond, .readyForSecond:
            // Strictly require todayKey >= earliestSecondCaptureDate and prevent clock rollback bypass
            if todayKey >= earliestSecondCaptureDate && todayKey > firstCaptureDate {
                return .readyForSecond
            }
            return .waitingForSecond
        default:
            return state
        }
    }
}

@Model
final class AcrossTimeWorkRecord {
    @Attribute(.unique) var workID: String
    var formatRaw: String
    var stateRaw: String
    var firstDayKey: String
    var secondDayKey: String?
    var updatedAt: Date
    var payloadData: Data

    init(work: AcrossTimeWork, payloadData: Data) {
        self.workID = work.workID
        self.formatRaw = work.format.rawValue
        self.stateRaw = work.state.rawValue
        self.firstDayKey = work.firstCaptureDate
        self.secondDayKey = work.secondCaptureDate
        self.updatedAt = work.updatedAt
        self.payloadData = payloadData
    }
}
