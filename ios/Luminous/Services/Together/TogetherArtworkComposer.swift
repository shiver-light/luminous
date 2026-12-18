import CoreImage
import Foundation
import UIKit

struct TogetherRenderAdjustments: Codable, Sendable, Equatable {
    var film: Bool = false
    var exposure: Double = 0.0
    var contrast: Double = 1.0
    var saturation: Double = 1.0
    var warmth: Double = 0.0
    var sharpness: Double = 0.0
    var highlights: Double = 1.0
    var shadows: Double = 0.0

    init(
        film: Bool = false,
        exposure: Double = 0.0,
        contrast: Double = 1.0,
        saturation: Double = 1.0,
        warmth: Double = 0.0,
        sharpness: Double = 0.0,
        highlights: Double = 1.0,
        shadows: Double = 0.0
    ) {
        self.film = film
        self.exposure = exposure
        self.contrast = contrast
        self.saturation = saturation
        self.warmth = warmth
        self.sharpness = sharpness
        self.highlights = highlights
        self.shadows = shadows
    }

    init(from adj: ImageAdjustments) {
        self.film = adj.film
        self.exposure = adj.exposure
        self.contrast = adj.contrast
        self.saturation = adj.saturation
        self.warmth = adj.warmth
        self.sharpness = adj.sharpness
        self.highlights = adj.highlights
        self.shadows = adj.shadows
    }

    func toImageAdjustments(filmPresetId: String?, filmProfileVersion: Int?) -> ImageAdjustments {
        ImageAdjustments(
            film: film,
            exposure: exposure,
            contrast: contrast,
            saturation: saturation,
            warmth: warmth,
            sharpness: sharpness,
            highlights: highlights,
            shadows: shadows,
            filmProfileID: filmPresetId,
            filmProfileVersion: filmProfileVersion
        )
    }
}

struct TogetherPhotoRenderMeta: Codable, Sendable, Equatable {
    let filmPresetId: String?
    let filmProfileVersion: Int?
    let renderSeed: UInt64?
    let seasonalParams: ResolvedSeasonalRenderParameters?
    let adjustments: TogetherRenderAdjustments?

    init(
        filmPresetId: String? = nil,
        filmProfileVersion: Int? = nil,
        renderSeed: UInt64? = nil,
        seasonalParams: ResolvedSeasonalRenderParameters? = nil,
        adjustments: TogetherRenderAdjustments? = nil
    ) {
        self.filmPresetId = filmPresetId
        self.filmProfileVersion = filmProfileVersion
        self.renderSeed = renderSeed
        self.seasonalParams = seasonalParams
        self.adjustments = adjustments
    }

    static func from(adjustments: ImageAdjustments?, filmPresetId: String? = nil) -> TogetherPhotoRenderMeta {
        let resolvedId = filmPresetId ?? adjustments?.filmProfileID ?? inferPresetId(from: adjustments)
        let compactAdj: TogetherRenderAdjustments? = {
            guard let adj = adjustments else { return nil }
            let base = ImageAdjustments()
            let hasCustom = adj.film != base.film ||
                adj.exposure != base.exposure ||
                adj.contrast != base.contrast ||
                adj.saturation != base.saturation ||
                adj.warmth != base.warmth ||
                adj.sharpness != base.sharpness ||
                adj.highlights != base.highlights ||
                adj.shadows != base.shadows
            return hasCustom ? TogetherRenderAdjustments(from: adj) : nil
        }()
        return TogetherPhotoRenderMeta(
            filmPresetId: resolvedId,
            filmProfileVersion: adjustments?.filmProfileVersion,
            renderSeed: adjustments?.filmSeed ?? 1,
            seasonalParams: adjustments?.developmentSnapshot?.resolvedRenderParameters,
            adjustments: compactAdj
        )
    }

    private static func inferPresetId(from adjustments: ImageAdjustments?) -> String? {
        guard let adj = adjustments else { return nil }
        for preset in CameraFilmPreset.allCases where preset.filmProfile == nil && preset != .original {
            let pAdj = preset.adjustments
            if pAdj.film == adj.film &&
                abs(pAdj.exposure - adj.exposure) < 0.001 &&
                abs(pAdj.contrast - adj.contrast) < 0.001 &&
                abs(pAdj.saturation - adj.saturation) < 0.001 &&
                abs(pAdj.warmth - adj.warmth) < 0.001 &&
                abs(pAdj.sharpness - adj.sharpness) < 0.001 &&
                abs(pAdj.highlights - adj.highlights) < 0.001 &&
                abs(pAdj.shadows - adj.shadows) < 0.001 {
                return preset.id
            }
        }
        return nil
    }

    func encodeCompactJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static let b64Prefix = "b64:"

    static func encodeASCIISafe(_ rawJSON: String) -> String {
        if rawJSON.hasPrefix(b64Prefix) { return rawJSON }
        let b64 = Data(rawJSON.utf8).base64EncodedString()
        return b64Prefix + b64
    }

    static func decode(from raw: String?) -> TogetherPhotoRenderMeta? {
        guard let raw, !raw.isEmpty else { return nil }
        let data: Data
        if raw.hasPrefix(b64Prefix) {
            let b64 = String(raw.dropFirst(b64Prefix.count))
            guard let decoded = Data(base64Encoded: b64) else { return nil }
            data = decoded
        } else {
            guard let utf8 = raw.data(using: .utf8) else { return nil }
            data = utf8
        }
        return try? JSONDecoder().decode(TogetherPhotoRenderMeta.self, from: data)
    }
}

struct TogetherComposedManifest: Codable, Sendable, Equatable {
    let sessionId: String
    let dayKey: String
    let captureFormat: String
    let role01Path: String
    let role02Path: String
    let composedOriginalName: String
    let composedThumbnailName: String
    let composedAt: Date
    var role01RenderMeta: String? = nil
    var role02RenderMeta: String? = nil
}

enum TogetherArtworkComposer {
    private static let ciContext = CIContext()

    private static func baseDir() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("Luminous/together_composed", isDirectory: true)
    }

    /// Bakes EXIF orientation into upright pixel data so raw frames and cross-platform compositions
    /// never depend on EXIF orientation tags.
    static func normalizeUprightJPEG(_ data: Data, compressionQuality: CGFloat = 0.92) -> Data {
        guard let ci = CIImage(data: data, options: [.applyOrientationProperty: true]),
              ci.extent.width > 0, ci.extent.height > 0,
              let cg = ciContext.createCGImage(ci, from: ci.extent),
              let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: compressionQuality) else {
            return data
        }
        return jpeg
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

    static func clearManifest(forSessionId sessionId: String, dayKey: String) {
        let sessionDir = baseDir().appendingPathComponent(sessionId, isDirectory: true)
        try? FileManager.default.removeItem(at: sessionDir)
        let mapURL = baseDir().appendingPathComponent("by_day", isDirectory: true).appendingPathComponent("\(dayKey).txt")
        if let mapped = try? String(contentsOf: mapURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           mapped == sessionId {
            try? FileManager.default.removeItem(at: mapURL)
        }
    }

    static func loadMyOriginalFrameData(
        manifest: TogetherComposedManifest,
        session: TogetherSessionPayload,
        myUserId: String
    ) -> Data? {
        let myIsA = (session.userAId == myUserId)
        let myIdx = session.assignments?.first(where: { $0.userId == myUserId })?.assignmentIndex ?? (myIsA ? 0 : 1)
        let path = (myIdx == 0) ? manifest.role01Path : manifest.role02Path
        return loadOriginalFrame(atPath: path)
    }

    static func renderStyledFrame(
        rawData: Data,
        metaJSON: String?,
        processing: ImageProcessingService
    ) async -> Data {
        let upright = (try? await processing.previewSource(from: rawData)) ?? normalizeUprightJPEG(rawData)
        guard let meta = TogetherPhotoRenderMeta.decode(from: metaJSON) else {
            return upright
        }
        let filmId = meta.filmPresetId
        if let filmId,
           !filmId.isEmpty,
           filmId != "original",
           let profile = FilmProfileCatalog.profile(id: filmId) {
            var adjustments = meta.adjustments?.toImageAdjustments(
                filmPresetId: filmId,
                filmProfileVersion: meta.filmProfileVersion ?? profile.version
            ) ?? ImageAdjustments()
            adjustments.film = true
            adjustments.filmProfileID = filmId
            adjustments.filmSeed = meta.renderSeed ?? 1
            if let rendered = try? FilmEngine.shared.render(
                data: upright,
                profile: profile,
                seed: meta.renderSeed ?? 1,
                extraAdjustments: adjustments,
                quality: .preview(maxDimension: 1600, includePaper: true),
                seasonalParams: meta.seasonalParams
            ) {
                return rendered
            }
        }
        // Fallback for non-Polaroid presets (warmFilm, coolFilm, monochrome, muted, vintage, highContrast)
        // or explicit ImageAdjustments from partner.
        let fallbackAdjustments: ImageAdjustments? = {
            if let explicit = meta.adjustments {
                return explicit.toImageAdjustments(filmPresetId: filmId, filmProfileVersion: meta.filmProfileVersion)
            }
            if let filmId, let preset = CameraFilmPreset(rawValue: filmId), preset != .original {
                return preset.adjustments
            }
            return nil
        }()
        if let adj = fallbackAdjustments, adj != ImageAdjustments(),
           let rendered = try? await processing.render(original: upright, adjustments: adj) {
            return rendered
        }
        return upright
    }

    static func composeIfReady(
        session: TogetherSessionPayload,
        myUserId: String,
        myOriginalData: Data,
        partnerOriginalData: Data,
        myRenderMeta: String? = nil,
        partnerRenderMeta: String? = nil,
        storage: PhotoStorageService
    ) async throws -> TogetherComposedManifest? {
        let format = session.confirmedCaptureFormat ?? session.captureFormat
        guard format == "halfFrame" || format == "doubleExposure" else {
            return nil
        }
        guard !myOriginalData.isEmpty && !partnerOriginalData.isEmpty else {
            return nil
        }
        let myIsA = (session.userAId == myUserId)
        let myIdx = session.assignments?.first(where: { $0.userId == myUserId })?.assignmentIndex ?? (myIsA ? 0 : 1)

        if let existing = manifest(forSessionId: session.sessionId),
           (try? await storage.image(named: existing.composedOriginalName, thumbnail: false)) != nil,
           (try? await storage.image(named: existing.composedThumbnailName, thumbnail: true)) != nil {
            let incoming01 = (myIdx == 0) ? myRenderMeta : partnerRenderMeta
            let incoming02 = (myIdx == 0) ? partnerRenderMeta : myRenderMeta
            let next01 = (TogetherPhotoRenderMeta.decode(from: existing.role01RenderMeta) == nil &&
                          TogetherPhotoRenderMeta.decode(from: incoming01) != nil) ? incoming01 : existing.role01RenderMeta
            let next02 = (TogetherPhotoRenderMeta.decode(from: existing.role02RenderMeta) == nil &&
                          TogetherPhotoRenderMeta.decode(from: incoming02) != nil) ? incoming02 : existing.role02RenderMeta
            if next01 != existing.role01RenderMeta || next02 != existing.role02RenderMeta {
                var updated = existing
                updated.role01RenderMeta = next01
                updated.role02RenderMeta = next02
                let sessionDir = baseDir().appendingPathComponent(session.sessionId, isDirectory: true)
                let enc = JSONEncoder()
                enc.dateEncodingStrategy = .iso8601
                if let mData = try? enc.encode(updated) {
                    try? mData.write(to: sessionDir.appendingPathComponent("manifest.json"), options: .atomic)
                }
                return updated
            }
            return existing
        }

        let rawRole01 = (myIdx == 0) ? myOriginalData : partnerOriginalData
        let rawRole02 = (myIdx == 0) ? partnerOriginalData : myOriginalData
        let role01Meta = (myIdx == 0) ? myRenderMeta : partnerRenderMeta
        let role02Meta = (myIdx == 0) ? partnerRenderMeta : myRenderMeta

        let (role01Data, role02Data, composedData): (Data, Data, Data) = try await Task.detached(priority: .userInitiated) {
            let upright01 = normalizeUprightJPEG(rawRole01)
            let upright02 = normalizeUprightJPEG(rawRole02)
            let shortDate = String(session.sessionDate.suffix(5)).replacingOccurrences(of: "-", with: ".")
            let composed: Data
            if format == "halfFrame" {
                composed = try HalfFrameRenderer.render(
                    firstData: upright01,
                    secondData: upright02,
                    profile: nil,
                    firstSeed: 0,
                    secondSeed: 0,
                    firstDateLabel: shortDate,
                    secondDateLabel: shortDate,
                    isFullResolution: true
                )
            } else {
                composed = try DoubleExposureRenderer.render(
                    firstData: upright01,
                    secondData: upright02,
                    profile: nil,
                    seed: UInt64(bitPattern: session.sharedSeed),
                    blendMode: .screen,
                    isFullResolution: true
                )
            }
            return (upright01, upright02, composed)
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
            composedAt: Date(),
            role01RenderMeta: role01Meta,
            role02RenderMeta: role02Meta
        )
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let mData = try enc.encode(manifest)
        try mData.write(to: sessionDir.appendingPathComponent("manifest.json"), options: .atomic)
        try session.sessionId.write(to: byDayDir.appendingPathComponent("\(session.sessionDate).txt"), atomically: true, encoding: .utf8)
        return manifest
    }
}
