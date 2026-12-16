import Foundation
import ImageIO
import SwiftData
import UIKit
import UniformTypeIdentifiers

@Model
final class Artwork {
    @Attribute(.unique) var dayKey: String
    var originalName: String
    var thumbnailName: String
    var capturedAt: Date
    var revealAt: Date
    var deletedAt: Date?
    var adjustmentsData: Data?
    var archiveNumber: Int?
    var momentData: Data?
    var workID: String?
    var frameIndex: Int?
    var chromaData: Data?
    var captureContextData: Data?

    init(
        dayKey: String,
        originalName: String,
        thumbnailName: String,
        capturedAt: Date,
        revealAt: Date,
        archiveNumber: Int? = nil,
        workID: String? = nil,
        frameIndex: Int? = nil
    ) {
        self.dayKey = dayKey
        self.originalName = originalName
        self.thumbnailName = thumbnailName
        self.capturedAt = capturedAt
        self.revealAt = revealAt
        self.archiveNumber = archiveNumber
        self.workID = workID
        self.frameIndex = frameIndex
    }
}

enum PhotoStorageError: LocalizedError {
    case invalidImage, insufficientSpace
    var errorDescription: String? { "照片未能保存。今日快门已使用。" }
}

struct SavedPhoto: Sendable {
    let originalName: String
    let thumbnailName: String
}

actor PhotoStorageService {
    private let root: URL
    private let files = FileManager.default

    init(root: URL? = nil) throws {
        self.root = try root ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("LuminousPhotos", isDirectory: true)
        try files.createDirectory(at: self.root.appendingPathComponent("Originals"), withIntermediateDirectories: true)
        try files.createDirectory(at: self.root.appendingPathComponent("Thumbnails"), withIntermediateDirectories: true)
        try files.createDirectory(at: self.root.appendingPathComponent("Exports"), withIntermediateDirectories: true)
    }

    func save(data: Data) throws -> SavedPhoto {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 480,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary),
              let thumbnailData = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.8) else {
            throw PhotoStorageError.invalidImage
        }
        let name = UUID().uuidString
        let originalName = "\(name).image"
        let thumbnailName = "\(name).jpg"
        let originalURL = root.appendingPathComponent("Originals").appendingPathComponent(originalName)
        let thumbnailURL = root.appendingPathComponent("Thumbnails").appendingPathComponent(thumbnailName)
        do {
            try atomicWrite(data, to: originalURL)
            try atomicWrite(thumbnailData, to: thumbnailURL)
            return SavedPhoto(originalName: originalName, thumbnailName: thumbnailName)
        } catch {
            try? files.removeItem(at: originalURL)
            try? files.removeItem(at: thumbnailURL)
            throw error
        }
    }

    func image(named name: String, thumbnail: Bool = false) throws -> Data {
        let folder = thumbnail ? "Thumbnails" : "Originals"
        return try Data(contentsOf: root.appendingPathComponent(folder).appendingPathComponent(name))
    }

    func delete(_ photo: SavedPhoto) throws {
        try files.removeItem(at: root.appendingPathComponent("Originals").appendingPathComponent(photo.originalName))
        try files.removeItem(at: root.appendingPathComponent("Thumbnails").appendingPathComponent(photo.thumbnailName))
    }

    #if DEBUG
    func deleteIfPresentForDebug(_ photo: SavedPhoto) throws {
        for (folder, name) in [("Originals", photo.originalName), ("Thumbnails", photo.thumbnailName)] {
            let url = root.appendingPathComponent(folder).appendingPathComponent(name)
            if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
        }
    }
    #endif

    func export(data: Data, fileName: String? = nil) throws -> URL {
        let type = CGImageSourceCreateWithData(data as CFData, nil).flatMap(CGImageSourceGetType)
        let pathExtension = type == UTType.heic.identifier as CFString ? "heic" : "jpg"
        let baseName = fileName ?? UUID().uuidString
        let url = root.appendingPathComponent("Exports").appendingPathComponent(baseName).appendingPathExtension(pathExtension)
        try atomicWrite(data, to: url)
        return url
    }

    func usageBytes() throws -> Int64 {
        let urls = files.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey])
        var total: Int64 = 0
        while let url = urls?.nextObject() as? URL {
            total += Int64((try url.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
        }
        return total
    }

    func hasCapacityForCapture() throws -> Bool {
        let attributes = try files.attributesOfFileSystem(forPath: root.path)
        let free = (attributes[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        return free > 50 * 1_024 * 1_024
    }

    func clearExportCache() throws {
        let directory = root.appendingPathComponent("Exports")
        for url in try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            try files.removeItem(at: url)
        }
    }

    func exportCacheBytes() throws -> Int64 {
        let directory = root.appendingPathComponent("Exports")
        let urls = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
        return try urls.reduce(0) { total, url in
            total + Int64((try url.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0)
        }
    }

    private func atomicWrite(_ data: Data, to destination: URL) throws {
        let temporary = destination.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary, options: .atomic)
            try files.moveItem(at: temporary, to: destination)
        } catch {
            try? files.removeItem(at: temporary)
            throw error
        }
    }
}

@MainActor
final class ArtworkRepository {
    private let context: ModelContext
    init(context: ModelContext) { self.context = context }

    func record(for key: String) throws -> Artwork? {
        let descriptor = FetchDescriptor<Artwork>(predicate: #Predicate { $0.dayKey == key })
        return try context.fetch(descriptor).first
    }

    func all() throws -> [Artwork] { try context.fetch(FetchDescriptor<Artwork>()) }

    func insert(_ record: Artwork) throws {
        context.insert(record)
        try context.save()
    }

    func markDeleted(_ record: Artwork, at date: Date) throws {
        record.deletedAt = date
        try context.save()
    }

    func updateAdjustments(_ record: Artwork, data: Data) throws {
        record.adjustmentsData = data
        try context.save()
    }

    func nextArchiveNumber() throws -> Int {
        let records = try all()
        let maxNumber = records.compactMap(\.archiveNumber).max() ?? 0
        return maxNumber + 1
    }

    func updateMomentData(_ record: Artwork, data: Data?) throws {
        record.momentData = data
        try context.save()
    }

    func clearAllLocationData() throws {
        let records = try all()
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        var changed = false
        for record in records {
            guard let data = record.momentData,
                  var moment = try? decoder.decode(MomentMetadata.self, from: data),
                  moment.location != nil else { continue }
            moment.location = nil
            record.momentData = try encoder.encode(moment)
            changed = true
        }
        if changed {
            try context.save()
        }
    }
}
