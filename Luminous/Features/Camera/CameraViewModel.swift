import Foundation
import Observation
import SwiftData
import UIKit
import AVFoundation
import UserNotifications

@MainActor @Observable
final class CameraViewModel {
    let camera: CameraService
    private let gate: ShutterGate
    private let storage: PhotoStorageService
    private let artworks: ArtworkRepository
    private let clock: any Clock
    private var didRecover = false

    var isReady = false
    var isCapturing = false
    var status = "正在配置相机…"
    var imageData: Data?
    var permissionDenied = false
    var flashEnabled = false
    var zoomFactor: CGFloat = 1
    var maximumZoomFactor: CGFloat = 1

    init(container: ModelContainer, camera: CameraService, storage: PhotoStorageService, clock: any Clock = SystemClock()) {
        self.camera = camera
        gate = ShutterGate(container: container, clock: clock)
        self.storage = storage
        artworks = ArtworkRepository(context: container.mainContext)
        self.clock = clock
    }

    func prepare() async {
        do {
            if !didRecover {
                try await gate.recover(storage: storage)
                didRecover = true
            }
            let key = DayKeyProvider().key(for: clock.now)
            if let record = try gate.record(for: key) {
                isReady = false
                switch record.state {
                case .pendingReveal: status = "今日作品正在等待显影。"
                case .revealed: status = "今日快门已使用。"
                case .deleted: status = "今日作品已删除，快门不能恢复。"
                default: status = "今日快门已使用。"
                }
                camera.stop()
                return
            }
            guard try await storage.hasCapacityForCapture() else {
                isReady = false
                status = "存储空间不足，今日快门仍可使用。"
                return
            }
            try await camera.preflight()
            maximumZoomFactor = await camera.maximumZoomFactor()
            camera.zoom(to: zoomFactor)
            isReady = true
            permissionDenied = false
            status = "今日只有一次快门，请认真构图。"
        } catch CameraError.permissionDenied {
            isReady = false
            permissionDenied = true
            status = "请在设置中允许使用相机。"
        } catch {
            isReady = false
            status = "相机不可用，今日快门仍可使用。"
        }
    }

    func capture() async {
        guard !isCapturing else { return }
        isCapturing = true
        status = "正在收藏这一刻…"
        defer { isCapturing = false }
        var claimedDayKey: String?
        do {
            guard try await storage.hasCapacityForCapture() else {
                status = "存储空间不足，今日快门仍可使用。"
                return
            }
            let (claim, data) = try await gate.capture(using: camera)
            claimedDayKey = claim.dayKey
            let saved = try await storage.save(data: data)
            let revealAt = revealDate(after: claim.consumedAt)
            let artwork = Artwork(dayKey: claim.dayKey, originalName: saved.originalName,
                                  thumbnailName: saved.thumbnailName, capturedAt: claim.consumedAt,
                                  revealAt: revealAt)
            try artworks.insert(artwork)
            let pending = clock.now < revealAt
            try gate.markSaved(dayKey: claim.dayKey, pendingReveal: pending)
            if pending {
                imageData = nil
                status = "作品将在设定时间显影。"
                if UserDefaults.standard.bool(forKey: "notifyReveal") {
                    let center = UNUserNotificationCenter.current()
                    let content = UNMutableNotificationContent()
                    content.title = "今日灵光已显影"
                    content.body = "你的作品已经可以查看。"
                    let interval = max(revealAt.timeIntervalSince(clock.now), 1)
                    let request = UNNotificationRequest(identifier: "reveal-\(claim.dayKey)", content: content,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
                    try? await center.add(request)
                }
            } else {
                imageData = data
                status = "今日灵光已收藏。"
            }
            isReady = false
            camera.stop()
        } catch {
            status = (error as? LocalizedError)?.errorDescription ?? "快门已按下，但作品未能成功保存。"
            let key = claimedDayKey ?? DayKeyProvider().key(for: clock.now)
            if (try? gate.record(for: key)) != nil {
                isReady = false
                if claimedDayKey != nil {
                    try? gate.markFailed(dayKey: key, reason: "saveOrProcessing")
                }
                camera.stop()
            }
            if case ShutterError.captureFailed = error {
                isReady = false
                camera.stop()
            }
        }
    }

    func toggleFlash() {
        flashEnabled.toggle()
        camera.setFlash(flashEnabled ? .on : .off)
    }

    func setZoom(_ factor: CGFloat) {
        guard isReady else { return }
        zoomFactor = min(max(factor, 1), maximumZoomFactor)
        camera.zoom(to: zoomFactor)
    }

    private func revealDate(after capturedAt: Date) -> Date {
        guard UserDefaults.standard.bool(forKey: "delayReveal") else { return capturedAt }
        let hour = UserDefaults.standard.object(forKey: "revealHour") as? Int ?? 20
        let minute = UserDefaults.standard.object(forKey: "revealMinute") as? Int ?? 0
        let calendar = Calendar.current
        guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: capturedAt), date > capturedAt else {
            return capturedAt
        }
        return date
    }
}
