import Foundation

struct TogetherComposedManifest: Codable, Sendable, Equatable {
    let sessionId: String
    let dayKey: String
    let captureFormat: String
    let role01Path: String
    let role02Path: String
    let composedOriginalName: String
    let composedThumbnailName: String
    let composedAt: Date
}

enum TogetherArtworkComposer {
    private static func baseDir() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("Luminous/together_composed", isDirectory: true)
    }

    static func manifest(forSessionId sessionId: String) -> TogetherComposedManifest? {
        let url = baseDir().appendingPathComponent(sessionId, isDirectory: true).appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(TogetherComposedManifest.self, from: data)
    }

    static func manifest(forDayKey dayKey: String) -> TogetherComposedManifest? {
        let mapURL = baseDir().appendingPathComponent("by_day", isDirectory: true).appendingPathComponent("\(dayKey).txt")
        guard let sessionId = try? String(contentsOf: mapURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
              !sessionId.isEmpty else {
            return nil
        }
        return manifest(forSessionId: sessionId)
    }

    static func loadOriginalFrame(atPath path: String) -> Data? {
        try? Data(contentsOf: URL(fileURLWithPath: path))
    }

    static func composeIfReady(
        session: TogetherSessionPayload,
        myUserId: String,
        myOriginalData: Data,
        partnerOriginalData: Data,
        storage: PhotoStorageService
    ) async throws -> TogetherComposedManifest? {
        let format = session.confirmedCaptureFormat ?? session.captureFormat
        guard format == "halfFrame" || format == "doubleExposure" else {
            return nil
        }
        guard !myOriginalData.isEmpty && !partnerOriginalData.isEmpty else {
            return nil
        }
        if let existing = manifest(forSessionId: session.sessionId),
           (try? await storage.image(named: existing.composedOriginalName, thumbnail: false)) != nil,
           (try? await storage.image(named: existing.composedThumbnailName, thumbnail: true)) != nil {
            return existing
        }

        let myIsA = (session.userAId == myUserId)
        let myIdx = session.assignments?.first(where: { $0.userId == myUserId })?.assignmentIndex ?? (myIsA ? 0 : 1)
        let role01Data = (myIdx == 0) ? myOriginalData : partnerOriginalData
        let role02Data = (myIdx == 0) ? partnerOriginalData : myOriginalData

        let shortDate = String(session.sessionDate.suffix(5)).replacingOccurrences(of: "-", with: ".")
        let composedData: Data = try await Task.detached(priority: .userInitiated) {
            if format == "halfFrame" {
                return try HalfFrameRenderer.render(
                    firstData: role01Data,
                    secondData: role02Data,
                    profile: nil,
                    firstSeed: 0,
                    secondSeed: 0,
                    firstDateLabel: shortDate,
                    secondDateLabel: shortDate,
                    isFullResolution: true
                )
            } else {
                return try DoubleExposureRenderer.render(
                    firstData: role01Data,
                    secondData: role02Data,
                    profile: nil,
                    seed: UInt64(bitPattern: session.sharedSeed),
                    blendMode: .screen,
                    isFullResolution: true
                )
            }
        }.value

        let saved = try await storage.save(data: composedData)
        let sessionDir = baseDir().appendingPathComponent(session.sessionId, isDirectory: true)
        let byDayDir = baseDir().appendingPathComponent("by_day", isDirectory: true)
        try FileManager.default.createDirectory(at: sessionDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: byDayDir, withIntermediateDirectories: true)

        let r1URL = sessionDir.appendingPathComponent("role01.jpg")
        let r2URL = sessionDir.appendingPathComponent("role02.jpg")
        try role01Data.write(to: r1URL, options: .atomic)
        try role02Data.write(to: r2URL, options: .atomic)

        let manifest = TogetherComposedManifest(
            sessionId: session.sessionId,
            dayKey: session.sessionDate,
            captureFormat: format,
            role01Path: r1URL.path,
            role02Path: r2URL.path,
            composedOriginalName: saved.originalName,
            composedThumbnailName: saved.thumbnailName,
            composedAt: Date()
        )
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let mData = try enc.encode(manifest)
        try mData.write(to: sessionDir.appendingPathComponent("manifest.json"), options: .atomic)
        try session.sessionId.write(to: byDayDir.appendingPathComponent("\(session.sessionDate).txt"), atomically: true, encoding: .utf8)
        return manifest
    }
}
