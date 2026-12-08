import Foundation
import Observation

@MainActor @Observable
final class SettingsViewModel {
    private let storage: PhotoStorageService
    var storageDescription = "正在计算存储空间…"
    var errorMessage: String?

    init(storage: PhotoStorageService) { self.storage = storage }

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
