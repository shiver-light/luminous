import AVFoundation
import CoreLocation
import Foundation
import Observation
import Photos
import SwiftData
import UserNotifications

@MainActor @Observable
final class SettingsViewModel {
    private let storage: PhotoStorageService
    private let inspiration: PromptService?
    private let locationService = MomentLocationService()
    var storageDescription = "正在计算…"
    var exportCacheBytes: Int64 = 0
    var cacheStatusMessage: String?
    var errorMessage: String?
    var todayMode: InspirationMode = .serendipity
    var preferredMode: InspirationMode = .serendipity
    var cameraPermissionStatus = "检查中…"
    var photoLibraryPermissionStatus = "检查中…"
    var notificationPermissionStatus = "检查中…"
    var locationPermissionStatus = "检查中…"
    var locationClearMessage: String?

    init(storage: PhotoStorageService, inspiration: PromptService? = nil) {
        self.storage = storage
        self.inspiration = inspiration
        preferredMode = inspiration?.preferredMode ?? .serendipity
    }

    func refreshInspiration() {
        do {
            todayMode = try inspiration?.today().mode ?? .serendipity
            preferredMode = inspiration?.preferredMode ?? .serendipity
        } catch {
            errorMessage = "今日灵感模式暂时无法读取。"
        }
    }

    func selectMode(_ mode: InspirationMode) {
        inspiration?.setPreferredMode(mode)
        preferredMode = mode
    }

    func refreshStorage() async {
        do {
            async let total = storage.usageBytes()
            async let cache = storage.exportCacheBytes()
            let (totalBytes, cacheBytes) = try await (total, cache)
            exportCacheBytes = cacheBytes
            storageDescription = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
            errorMessage = nil
        } catch {
            errorMessage = "无法读取存储空间信息。"
        }
    }

    func clearExportCache() async {
        do {
            let currentCache = try await storage.exportCacheBytes()
            if currentCache == 0 {
                exportCacheBytes = 0
                cacheStatusMessage = "当前没有可清理的导出缓存。"
                return
            }
            try await storage.clearExportCache()
            await refreshStorage()
            cacheStatusMessage = "已清理临时导出缓存。"
        } catch {
            errorMessage = "导出缓存清理失败。"
        }
    }

    func refreshPermissions() async {
        cameraPermissionStatus = Self.cameraStatusText(AVCaptureDevice.authorizationStatus(for: .video))
        photoLibraryPermissionStatus = Self.photoStatusText(PHPhotoLibrary.authorizationStatus(for: .addOnly))
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationPermissionStatus = Self.notificationStatusText(settings.authorizationStatus)
        locationPermissionStatus = Self.locationStatusText(locationService.authorizationStatus)
    }

    func requestLocationPermission() {
        locationService.requestWhenInUseIfNeeded()
    }

    func clearHistoricalLocationData(modelContext: ModelContext) {
        do {
            let repo = ArtworkRepository(context: modelContext)
            try repo.clearAllLocationData()
            locationClearMessage = "已清除历史作品中的位置记录。"
        } catch {
            errorMessage = "清除历史位置记录失败。"
        }
    }

    private static func cameraStatusText(_ status: AVAuthorizationStatus) -> String {
        switch status {
        case .authorized: "已允许"
        case .denied: "未允许"
        case .restricted: "受限制"
        case .notDetermined: "尚未请求"
        @unknown default: "未知"
        }
    }

    private static func photoStatusText(_ status: PHAuthorizationStatus) -> String {
        switch status {
        case .authorized: "已允许"
        case .limited: "部分允许"
        case .denied: "未允许"
        case .restricted: "受限制"
        case .notDetermined: "尚未请求"
        @unknown default: "未知"
        }
    }

    private static func notificationStatusText(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized: "已允许"
        case .provisional: "临时允许"
        case .ephemeral: "短暂允许"
        case .denied: "未允许"
        case .notDetermined: "尚未请求"
        @unknown default: "未知"
        }
    }

    private static func locationStatusText(_ status: CLAuthorizationStatus) -> String {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: "使用期间允许"
        case .denied: "未允许"
        case .restricted: "受限制"
        case .notDetermined: "尚未请求"
        @unknown default: "未知"
        }
    }
}
