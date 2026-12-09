import Foundation
import Observation

@MainActor @Observable
final class SettingsViewModel {
    private let storage: PhotoStorageService
    private let inspiration: PromptService?
    var storageDescription = "正在计算存储空间…"
    var errorMessage: String?
    var todayMode: InspirationMode = .serendipity
    var preferredMode: InspirationMode = .serendipity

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
            let bytes = try await storage.usageBytes()
            storageDescription = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            errorMessage = nil
        } catch {
            errorMessage = "无法读取存储空间信息。"
        }
    }

    func clearExportCache() async {
        do {
            try await storage.clearExportCache()
            await refreshStorage()
        } catch {
            errorMessage = "导出缓存清理失败。"
        }
    }
}
