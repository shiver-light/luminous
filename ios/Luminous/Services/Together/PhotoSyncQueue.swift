import CryptoKit
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

enum PhotoPrivacyFilter {
    /// Re-encodes a UIImage into a clean JPEG without GPS, EXIF camera/device identifiers, or file paths.
    static func sanitizedSharedJPEG(from image: UIImage, compressionQuality: CGFloat = 0.88) -> Data? {
        guard let cgImage = image.cgImage else {
            return image.jpegData(compressionQuality: compressionQuality)
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return image.jpegData(compressionQuality: compressionQuality)
        }
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: compressionQuality
        ]
        CGImageDestinationAddImage(dest, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return image.jpegData(compressionQuality: compressionQuality)
        }
        return mutableData as Data
    }
}

actor PhotoSyncQueue {
    private let fileURL: URL
    private let uploadsDir: URL
    private var tasks: [PhotoSyncTask] = []
    private var isProcessing = false

    private let backoffSeconds: [TimeInterval] = [5, 15, 30, 60, 300, 900]

    init(baseDirectory: URL? = nil) {
        let appSupport = baseDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("Luminous", isDirectory: true)
        self.fileURL = dir.appendingPathComponent("together_sync_queue.json")
        self.uploadsDir = dir.appendingPathComponent("together_pending_uploads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: uploadsDir, withIntermediateDirectories: true)
        self.tasks = Self.loadFromDisk(fileURL: fileURL).map { task in
            var copy = task
            if copy.state == .uploading {
                copy.state = .pending
            }
            return copy
        }
    }

    func allTasks() -> [PhotoSyncTask] {
        tasks
    }

    func enqueue(
        sessionId: String,
        pairingId: String? = nil,
        uploaderUserId: String? = nil,
        assignmentIndex: Int? = nil,
        localCaptureId: String,
        sanitizedJPEG: Data,
        halfFrameSlot: String?,
        revealDelaySeconds: Int?,
        renderMeta: String? = nil
    ) throws -> PhotoSyncTask {
        let taskId = UUID().uuidString.lowercased()
        let filePath = uploadsDir.appendingPathComponent("\(taskId).jpg")
        try sanitizedJPEG.write(to: filePath, options: .atomic)

        let digest = SHA256.hash(data: sanitizedJPEG)
        let shaHex = digest.map { String(format: "%02x", $0) }.joined()
        let now = Date()
        let task = PhotoSyncTask(
            taskId: taskId,
            sessionId: sessionId,
            pairingId: pairingId,
            uploaderUserId: uploaderUserId,
            assignmentIndex: assignmentIndex,
            localCaptureId: localCaptureId,
            remotePhotoId: nil,
            localFilePath: filePath.path,
            remoteStorageKey: nil,
            state: .pending,
            retryCount: 0,
            nextRetryAt: nil,
            lastError: nil,
            createdAt: now,
            updatedAt: now,
            contentSha256: shaHex,
            idempotencyKey: "idem-\(localCaptureId)-\(shaHex.prefix(12))",
            halfFrameSlot: halfFrameSlot,
            revealDelaySeconds: revealDelaySeconds,
            renderMeta: renderMeta
        )
        tasks.append(task)
        persist()
        return task
    }

    func processPending(
        using photoSync: PhotoSyncService,
        encryptionKey: SymmetricKey,
        activePairingId: String? = nil,
        keyForTask: ((PhotoSyncTask) -> SymmetricKey)? = nil
    ) async -> [PhotoSyncTask] {
        guard !isProcessing else { return tasks }
        isProcessing = true
        defer { isProcessing = false }
        let now = Date()
        for idx in tasks.indices {
            if tasks[idx].state == .uploading && now.timeIntervalSince(tasks[idx].updatedAt) > 45 {
                tasks[idx].state = .pending
            }
            let task = tasks[idx]
            guard task.state == .pending || task.state == .retryScheduled else { continue }
            if let activePairingId, let taskPairing = task.pairingId, taskPairing != activePairingId {
                tasks[idx].state = .cancelled
                tasks[idx].lastError = "pairing_mismatch"
                tasks[idx].updatedAt = Date()
                persist()
                continue
            }
            if let nextRetry = task.nextRetryAt, nextRetry > now { continue }

            tasks[idx].state = .uploading
            tasks[idx].updatedAt = Date()
            persist()

            guard let plaintext = try? Data(contentsOf: URL(fileURLWithPath: task.localFilePath)) else {
                tasks[idx].state = .failed
                tasks[idx].lastError = "local_file_missing"
                tasks[idx].updatedAt = Date()
                persist()
                continue
            }

            let resolvedKey = keyForTask?(task) ?? encryptionKey
            do {
                // Check remote first to avoid duplicate upload if prior response was lost
                let existing = try? await photoSync.listSessionPhotos(sessionId: task.sessionId)
                if let matched = existing?.first(where: { $0.contentSha256 == task.contentSha256 }) {
                    tasks[idx].remotePhotoId = matched.photoId
                    tasks[idx].state = .completed
                    tasks[idx].lastError = nil
                    tasks[idx].updatedAt = Date()
                    persist()
                    continue
                }

                let uploaded = try await photoSync.uploadEncryptedPhoto(
                    sessionId: task.sessionId,
                    plaintext: plaintext,
                    encryptionKey: resolvedKey,
                    idempotencyKey: task.idempotencyKey,
                    halfFrameSlot: task.halfFrameSlot,
                    revealDelaySeconds: task.revealDelaySeconds,
                    renderMeta: task.renderMeta
                )
                tasks[idx].remotePhotoId = uploaded.photoId
                tasks[idx].state = .completed
                tasks[idx].lastError = nil
                tasks[idx].updatedAt = Date()
                persist()
            } catch let apiErr as APIError {
                NSLog("[PhotoSyncQueue] apiErr task=%@ err=%@", task.taskId, apiErr.localizedDescription)
                if case .httpStatus(let statusCode, _, _, _) = apiErr,
                   (statusCode == 404 || statusCode == 409 || statusCode == 410) {
                    tasks[idx].state = .cancelled
                    tasks[idx].lastError = apiErr.localizedDescription
                    tasks[idx].updatedAt = Date()
                    persist()
                    continue
                }
                let nextCount = tasks[idx].retryCount + 1
                let baseDelay = backoffSeconds[min(nextCount - 1, backoffSeconds.count - 1)]
                let jitter = baseDelay * Double.random(in: -0.15...0.15)
                tasks[idx].retryCount = nextCount
                tasks[idx].state = .retryScheduled
                tasks[idx].nextRetryAt = Date().addingTimeInterval(max(1, baseDelay + jitter))
                tasks[idx].lastError = apiErr.localizedDescription
                tasks[idx].updatedAt = Date()
                persist()
            } catch {
                let nextCount = tasks[idx].retryCount + 1
                let baseDelay = backoffSeconds[min(nextCount - 1, backoffSeconds.count - 1)]
                let jitter = baseDelay * Double.random(in: -0.15...0.15)
                tasks[idx].retryCount = nextCount
                tasks[idx].state = .retryScheduled
                tasks[idx].nextRetryAt = Date().addingTimeInterval(max(1, baseDelay + jitter))
                tasks[idx].lastError = error.localizedDescription
                tasks[idx].updatedAt = Date()
                persist()
            }
        }
        return tasks
    }

    func cancelActiveTasks() {
        for idx in tasks.indices where tasks[idx].state != .completed && tasks[idx].state != .cancelled {
            tasks[idx].state = .cancelled
            tasks[idx].updatedAt = Date()
        }
        persist()
    }

    func removeTasks(forSessionId sessionId: String) {
        for task in tasks where task.sessionId == sessionId {
            try? FileManager.default.removeItem(atPath: task.localFilePath)
        }
        tasks.removeAll { $0.sessionId == sessionId }
        persist()
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(tasks) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private static func loadFromDisk(fileURL: URL) -> [PhotoSyncTask] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([PhotoSyncTask].self, from: data)) ?? []
    }
}
