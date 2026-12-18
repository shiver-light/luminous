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

    func toImageAdjustments(
        filmPresetId: String?,
        filmProfileVersion: Int?,
        paperMode: String? = nil,
        autoPaperEnabled: Bool? = nil,
        autoPaperTemplateId: String? = nil
    ) -> ImageAdjustments {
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
            filmProfileVersion: filmProfileVersion,
            paperProfileID: autoPaperTemplateId,
            paperMode: paperMode,
            autoPaperEnabled: autoPaperEnabled,
            autoPaperTemplateID: autoPaperTemplateId
        )
    }
}

struct TogetherPhotoRenderMeta: Codable, Sendable, Equatable {
    let filmPresetId: String?
    let filmProfileVersion: Int?
    let renderSeed: UInt64?
    let seasonalParams: ResolvedSeasonalRenderParameters?
    let adjustments: TogetherRenderAdjustments?
    let paperMode: String?
    let autoPaperEnabled: Bool?
    let autoPaperTemplateId: String?

    enum CodingKeys: String, CodingKey {
        case filmPresetId, filmProfileVersion, renderSeed, seasonalParams, adjustments
        case paperMode, autoPaperEnabled, autoPaperTemplateId
    }

    init(
        filmPresetId: String? = nil,
        filmProfileVersion: Int? = nil,
        renderSeed: UInt64? = nil,
        seasonalParams: ResolvedSeasonalRenderParameters? = nil,
        adjustments: TogetherRenderAdjustments? = nil,
        paperMode: String? = nil,
        autoPaperEnabled: Bool? = nil,
        autoPaperTemplateId: String? = nil
    ) {
        self.filmPresetId = filmPresetId
        self.filmProfileVersion = filmProfileVersion
        self.renderSeed = renderSeed
        self.seasonalParams = seasonalParams
        self.adjustments = adjustments
        self.paperMode = paperMode
        self.autoPaperEnabled = autoPaperEnabled
        self.autoPaperTemplateId = autoPaperTemplateId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawFilm = try? c.decodeIfPresent(String.self, forKey: .filmPresetId)
        self.filmPresetId = FilmProfileCatalog.canonicalFilmId(rawFilm) ?? rawFilm
        self.filmProfileVersion = try? c.decodeIfPresent(Int.self, forKey: .filmProfileVersion)
        if let u = try? c.decodeIfPresent(UInt64.self, forKey: .renderSeed) {
            self.renderSeed = u
        } else if let s = try? c.decodeIfPresent(Int64.self, forKey: .renderSeed) {
            self.renderSeed = UInt64(bitPattern: s)
        } else {
            self.renderSeed = nil
        }
        self.seasonalParams = try? c.decodeIfPresent(ResolvedSeasonalRenderParameters.self, forKey: .seasonalParams)
        self.adjustments = try? c.decodeIfPresent(TogetherRenderAdjustments.self, forKey: .adjustments)
        self.paperMode = try? c.decodeIfPresent(String.self, forKey: .paperMode)
        self.autoPaperEnabled = try? c.decodeIfPresent(Bool.self, forKey: .autoPaperEnabled)
        self.autoPaperTemplateId = try? c.decodeIfPresent(String.self, forKey: .autoPaperTemplateId)
    }

    static func from(adjustments: ImageAdjustments?, filmPresetId: String? = nil) -> TogetherPhotoRenderMeta {
        let resolvedId = FilmProfileCatalog.canonicalFilmId(filmPresetId ?? adjustments?.filmProfileID ?? inferPresetId(from: adjustments))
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
            adjustments: compactAdj,
            paperMode: adjustments?.paperMode,
            autoPaperEnabled: adjustments?.autoPaperEnabled,
            autoPaperTemplateId: adjustments?.autoPaperTemplateID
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
    static let currentComposerVersion = 2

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
    var composerVersion: Int? = nil
    var pairingId: String? = nil
    var sessionRevision: Int64? = nil
    var sharedSeed: Int64? = nil
    var role01UserId: String? = nil
    var role02UserId: String? = nil
    var role01PhotoId: String? = nil
    var role02PhotoId: String? = nil
    var role01ShotAt: String? = nil
    var role02ShotAt: String? = nil
    var compositionRenderMeta: String? = nil
}

typealias TogetherArtworkManifest = TogetherComposedManifest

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
        if let filmId = meta.filmPresetId, !filmId.isEmpty, filmId != "original" {
            let normalizedFilmId = Self.normalizeFilmPresetId(filmId)
            if let profile = FilmProfileCatalog.profile(id: normalizedFilmId) {
                var adjustments = meta.adjustments?.toImageAdjustments(
                    filmPresetId: normalizedFilmId,
                    filmProfileVersion: meta.filmProfileVersion ?? profile.version
                ) ?? ImageAdjustments()
                adjustments.film = true
                adjustments.filmProfileID = normalizedFilmId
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
        }
        // Fallback for non-Polaroid presets (warmFilm, coolFilm, monochrome, muted, vintage, highContrast)
        // or explicit ImageAdjustments / auto-paper from partner.
        let filmId = meta.filmPresetId
        let fallbackAdjustments: ImageAdjustments? = {
            var base: ImageAdjustments?
            if let explicit = meta.adjustments {
                base = explicit.toImageAdjustments(
                    filmPresetId: filmId,
                    filmProfileVersion: meta.filmProfileVersion,
                    paperMode: meta.paperMode,
                    autoPaperEnabled: meta.autoPaperEnabled,
                    autoPaperTemplateId: meta.autoPaperTemplateId
                )
            } else if let filmId, let preset = CameraFilmPreset(rawValue: filmId), preset != .original {
                base = preset.adjustments
            } else if meta.autoPaperEnabled == true {
                base = ImageAdjustments()
            }
            if meta.autoPaperEnabled == true {
                base?.paperMode = meta.paperMode ?? PaperMode.auto.rawValue
                base?.autoPaperEnabled = true
                base?.autoPaperTemplateID = meta.autoPaperTemplateId
                base?.paperProfileID = meta.autoPaperTemplateId
            }
            return base
        }()
        if let adj = fallbackAdjustments, adj != ImageAdjustments(),
           let rendered = try? await processing.render(original: upright, adjustments: adj) {
            return rendered
        }
        return upright
    }

    private static func normalizeFilmPresetId(_ raw: String) -> String {
        FilmProfileCatalog.canonicalFilmId(raw) ?? raw
    }

    private static func resolveFilmAndAdjustments(from meta: TogetherPhotoRenderMeta?) -> (FilmProfile?, ImageAdjustments?) {
        guard let meta else { return (nil, nil) }
        let filmId = meta.filmPresetId.map(normalizeFilmPresetId)
        if let filmId, !filmId.isEmpty, filmId != "original",
           let profile = FilmProfileCatalog.profile(id: filmId) {
            let adj = meta.adjustments?.toImageAdjustments(
                filmPresetId: filmId,
                filmProfileVersion: meta.filmProfileVersion ?? profile.version
            )
            return (profile, adj)
        }
        if let explicit = meta.adjustments {
            return (
                nil,
                explicit.toImageAdjustments(
                    filmPresetId: filmId,
                    filmProfileVersion: meta.filmProfileVersion,
                    paperMode: meta.paperMode,
                    autoPaperEnabled: meta.autoPaperEnabled,
                    autoPaperTemplateId: meta.autoPaperTemplateId
                )
            )
        }
        if let filmId, let preset = CameraFilmPreset(rawValue: filmId), preset != .original {
            var adj = preset.adjustments
            adj.paperMode = meta.paperMode
            adj.autoPaperEnabled = meta.autoPaperEnabled
            adj.autoPaperTemplateID = meta.autoPaperTemplateId
            return (nil, adj)
        }
        if meta.autoPaperEnabled == true {
            var adj = ImageAdjustments()
            adj.paperMode = meta.paperMode ?? PaperMode.auto.rawValue
            adj.autoPaperEnabled = true
            adj.autoPaperTemplateID = meta.autoPaperTemplateId
            return (nil, adj)
        }
        return (nil, nil)
    }

    static func composeIfReady(
        session: TogetherSessionPayload,
        myUserId: String,
        myOriginalData: Data,
        partnerOriginalData: Data,
        myRenderMeta: String? = nil,
        partnerRenderMeta: String? = nil,
        myPhotoId: String? = nil,
        partnerPhotoId: String? = nil,
        compositionRenderMeta: String? = nil,
        storage: PhotoStorageService
    ) async throws -> TogetherComposedManifest? {
        guard let mode = TogetherCaptureMode.resolve(
            confirmed: session.confirmedCaptureFormat,
            fallback: session.captureFormat
        ) else {
            return nil
        }
        let format = mode.wireCaptureFormat
        guard !myOriginalData.isEmpty && !partnerOriginalData.isEmpty else {
            return nil
        }
        let myIsA = (session.userAId == myUserId)
        let myIdx = session.assignments?.first(where: { $0.userId == myUserId })?.assignmentIndex ?? (myIsA ? 0 : 1)
        let sortedAssignments = (session.assignments ?? []).sorted { $0.assignmentIndex < $1.assignmentIndex }
        let role01UserId = sortedAssignments.first?.userId ?? (myIsA ? myUserId : (session.userAId))
        let role02UserId = sortedAssignments.dropFirst().first?.userId ?? (myIsA ? session.userBId : myUserId)
        let role01PhotoId = (myIdx == 0) ? myPhotoId : partnerPhotoId
        let role02PhotoId = (myIdx == 0) ? partnerPhotoId : myPhotoId
        let role01ShotAt = (role01UserId == session.userAId) ? session.userAShotAt : session.userBShotAt
        let role02ShotAt = (role02UserId == session.userAId) ? session.userAShotAt : session.userBShotAt
        let incoming01 = (myIdx == 0) ? myRenderMeta : partnerRenderMeta
        let incoming02 = (myIdx == 0) ? partnerRenderMeta : myRenderMeta

        let isComposedFormat = mode.isComposedFormat
        if let existing = manifest(forSessionId: session.sessionId) {
            let roleFilesExist = FileManager.default.fileExists(atPath: existing.role01Path) &&
                FileManager.default.fileExists(atPath: existing.role02Path)
            let composedFilesExist: Bool
            if isComposedFormat && !existing.composedOriginalName.isEmpty {
                let origOk = (try? await storage.image(named: existing.composedOriginalName, thumbnail: false)) != nil
                let thumbOk = (try? await storage.image(named: existing.composedThumbnailName, thumbnail: true)) != nil
                composedFilesExist = origOk && thumbOk
            } else {
                composedFilesExist = !isComposedFormat
            }
            let formatMatches = TogetherCaptureMode.parse(existing.captureFormat) == mode
            let versionMatches = (existing.composerVersion ?? 1) >= TogetherComposedManifest.currentComposerVersion
            let photoIdsMatch = (existing.role01PhotoId == nil || role01PhotoId == nil || existing.role01PhotoId == role01PhotoId) &&
                (existing.role02PhotoId == nil || role02PhotoId == nil || existing.role02PhotoId == role02PhotoId)
            let compositionMetaMatches = (existing.compositionRenderMeta == compositionRenderMeta) ||
                (existing.compositionRenderMeta == nil && compositionRenderMeta == nil)
            let renderMetasMatch = (existing.role01RenderMeta == incoming01 || incoming01 == nil) &&
                (existing.role02RenderMeta == incoming02 || incoming02 == nil)

            if roleFilesExist && composedFilesExist && formatMatches && photoIdsMatch && compositionMetaMatches &&
                (versionMatches || !isComposedFormat) && renderMetasMatch {
                // Backfill non-visual metadata if needed without re-composing.
                let needsMetadataBackfill = existing.role01UserId != role01UserId ||
                    existing.role02UserId != role02UserId ||
                    (existing.role01PhotoId == nil && role01PhotoId != nil) ||
                    (existing.role02PhotoId == nil && role02PhotoId != nil) ||
                    (existing.role01ShotAt == nil && role01ShotAt != nil) ||
                    (existing.role02ShotAt == nil && role02ShotAt != nil) ||
                    existing.sessionRevision != session.revision
                if needsMetadataBackfill {
                    var updated = existing
                    updated.role01UserId = role01UserId
                    updated.role02UserId = role02UserId
                    updated.role01PhotoId = existing.role01PhotoId ?? role01PhotoId
                    updated.role02PhotoId = existing.role02PhotoId ?? role02PhotoId
                    updated.role01ShotAt = existing.role01ShotAt ?? role01ShotAt
                    updated.role02ShotAt = existing.role02ShotAt ?? role02ShotAt
                    updated.pairingId = session.pairingId
                    updated.sessionRevision = session.revision
                    updated.sharedSeed = session.sharedSeed
                    updated.composerVersion = TogetherComposedManifest.currentComposerVersion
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
        }

        let rawRole01 = (myIdx == 0) ? myOriginalData : partnerOriginalData
        let rawRole02 = (myIdx == 0) ? partnerOriginalData : myOriginalData
        let role01Meta = incoming01
        let role02Meta = incoming02

        let meta01 = TogetherPhotoRenderMeta.decode(from: role01Meta)
        let meta02 = TogetherPhotoRenderMeta.decode(from: role02Meta)
        let (profile01, adj01) = resolveFilmAndAdjustments(from: meta01)
        let (profile02, adj02) = resolveFilmAndAdjustments(from: meta02)
        let effectiveCompositionMeta = TogetherPhotoRenderMeta.decode(from: compositionRenderMeta) ?? meta01 ?? meta02
        let (compositionProfile, compositionAdj) = resolveFilmAndAdjustments(from: effectiveCompositionMeta)
        let resolvedCompositionMetaJSON = compositionRenderMeta ?? effectiveCompositionMeta?.encodeCompactJSON()

        let (role01Data, role02Data, composedData): (Data, Data, Data?) = try await Task.detached(priority: .userInitiated) {
            let upright01 = normalizeUprightJPEG(rawRole01)
            let upright02 = normalizeUprightJPEG(rawRole02)
            let shortDate = String(session.sessionDate.suffix(5)).replacingOccurrences(of: "-", with: ".")
            let composed: Data?
            if format == "halfFrame" {
                composed = try HalfFrameRenderer.render(
                    firstData: upright01,
                    secondData: upright02,
                    profile: profile01,
                    secondProfile: profile02,
                    firstSeed: meta01?.renderSeed ?? UInt64(bitPattern: session.sharedSeed),
                    secondSeed: meta02?.renderSeed ?? (UInt64(bitPattern: session.sharedSeed) ^ 0x9E3779B9),
                    firstAdjustments: adj01,
                    secondAdjustments: adj02,
                    firstSeasonalParams: meta01?.seasonalParams,
                    secondSeasonalParams: meta02?.seasonalParams,
                    firstDateLabel: shortDate,
                    secondDateLabel: shortDate,
                    isFullResolution: true
                )
            } else if format == "doubleExposure" {
                composed = try DoubleExposureRenderer.render(
                    firstData: upright01,
                    secondData: upright02,
                    profile: compositionProfile,
                    seed: effectiveCompositionMeta?.renderSeed ?? UInt64(bitPattern: session.sharedSeed),
                    adjustments: compositionAdj,
                    blendMode: .screen,
                    seasonalParams: effectiveCompositionMeta?.seasonalParams,
                    isFullResolution: true
                )
            } else {
                composed = nil
            }
            return (upright01, upright02, composed)
        }.value

        let saved: (originalName: String, thumbnailName: String)?
        if let composedData {
            let s = try await storage.save(data: composedData)
            saved = (s.originalName, s.thumbnailName)
        } else {
            saved = nil
        }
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
            composedOriginalName: saved?.originalName ?? "",
            composedThumbnailName: saved?.thumbnailName ?? "",
            composedAt: Date(),
            role01RenderMeta: role01Meta,
            role02RenderMeta: role02Meta,
            composerVersion: TogetherComposedManifest.currentComposerVersion,
            pairingId: session.pairingId,
            sessionRevision: session.revision,
            sharedSeed: session.sharedSeed,
            role01UserId: role01UserId,
            role02UserId: role02UserId,
            role01PhotoId: role01PhotoId,
            role02PhotoId: role02PhotoId,
            role01ShotAt: role01ShotAt,
            role02ShotAt: role02ShotAt,
            compositionRenderMeta: resolvedCompositionMetaJSON
        )
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let mData = try enc.encode(manifest)
        try mData.write(to: sessionDir.appendingPathComponent("manifest.json"), options: .atomic)
        try session.sessionId.write(to: byDayDir.appendingPathComponent("\(session.sessionDate).txt"), atomically: true, encoding: .utf8)
        return manifest
    }

    static func saveMySharedUpload(_ data: Data, sessionId: String) {
        guard !sessionId.isEmpty, !data.isEmpty else { return }
        let sessionDir = baseDir().appendingPathComponent(sessionId, isDirectory: true)
        try? FileManager.default.createDirectory(at: sessionDir, withIntermediateDirectories: true)
        try? data.write(to: sessionDir.appendingPathComponent("my_shared_upload.jpg"), options: .atomic)
    }

    static func loadMySharedUpload(sessionId: String) -> Data? {
        guard !sessionId.isEmpty else { return nil }
        let url = baseDir().appendingPathComponent(sessionId, isDirectory: true).appendingPathComponent("my_shared_upload.jpg")
        return try? Data(contentsOf: url)
    }
}

struct SharedPhotoUploadPolicy: Sendable, Equatable {
    let captureFormat: String
    let maxLongEdge: Int
    let initialQuality: CGFloat
    let targetBytes: Int
    let minQuality: CGFloat
    let hardMaxBytes: Int

    static func `for`(captureFormat: String) -> SharedPhotoUploadPolicy {
        switch TogetherCaptureMode.parse(captureFormat) {
        case .twoHalves:
            return SharedPhotoUploadPolicy(
                captureFormat: "halfFrame",
                maxLongEdge: 2560,
                initialQuality: 0.90,
                targetBytes: 1_500_000,
                minQuality: 0.82,
                hardMaxBytes: 8_000_000
            )
        case .doubleExposure:
            return SharedPhotoUploadPolicy(
                captureFormat: "doubleExposure",
                maxLongEdge: 2880,
                initialQuality: 0.92,
                targetBytes: 2_500_000,
                minQuality: 0.85,
                hardMaxBytes: 8_000_000
            )
        case .samePrompt, .none:
            return SharedPhotoUploadPolicy(
                captureFormat: "single",
                maxLongEdge: 2880,
                initialQuality: 0.90,
                targetBytes: 2_000_000,
                minQuality: 0.82,
                hardMaxBytes: 8_000_000
            )
        }
    }
}

struct SharedPhotoUploadResult: Sendable, Equatable {
    let jpegData: Data
    let originalWidth: Int
    let originalHeight: Int
    let originalBytes: Int
    let uploadWidth: Int
    let uploadHeight: Int
    let uploadBytes: Int
    let jpegQuality: CGFloat
    let encodeDurationMs: Int
    let compressionRatio: Double
    let captureFormat: String
}

enum SharedPhotoUploadProcessor {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static func process(_ rawData: Data, captureFormat: String) -> SharedPhotoUploadResult {
        let startNs = DispatchTime.now().uptimeNanoseconds
        let policy = SharedPhotoUploadPolicy.for(captureFormat: captureFormat)
        let originalBytes = rawData.count

        guard let ci = CIImage(data: rawData, options: [.applyOrientationProperty: true]),
              ci.extent.width > 0, ci.extent.height > 0 else {
            return SharedPhotoUploadResult(
                jpegData: rawData,
                originalWidth: 0,
                originalHeight: 0,
                originalBytes: originalBytes,
                uploadWidth: 0,
                uploadHeight: 0,
                uploadBytes: originalBytes,
                jpegQuality: policy.initialQuality,
                encodeDurationMs: 0,
                compressionRatio: 1.0,
                captureFormat: policy.captureFormat
            )
        }

        let origW = Int(round(ci.extent.width))
        let origH = Int(round(ci.extent.height))
        let maxEdge = max(origW, origH)
        let initialScale = maxEdge > policy.maxLongEdge
            ? CGFloat(policy.maxLongEdge) / CGFloat(maxEdge)
            : 1.0

        var currentScale = initialScale
        var bestData = rawData
        var bestQuality = policy.initialQuality
        var finalW = origW
        var finalH = origH

        for dimPass in 0..<3 {
            let scaledCI: CIImage = if currentScale < 0.9999 {
                ci.transformed(by: CGAffineTransform(scaleX: currentScale, y: currentScale))
            } else {
                ci
            }
            let normCI = scaledCI.transformed(by: CGAffineTransform(translationX: -scaledCI.extent.origin.x, y: -scaledCI.extent.origin.y))
            finalW = max(1, Int(round(normCI.extent.width)))
            finalH = max(1, Int(round(normCI.extent.height)))

            guard let cg = ciContext.createCGImage(normCI, from: CGRect(x: 0, y: 0, width: finalW, height: finalH)) else {
                break
            }
            let uprightImage = UIImage(cgImage: cg)

            var q = policy.initialQuality
            var encoded = uprightImage.jpegData(compressionQuality: q) ?? rawData
            bestData = encoded
            bestQuality = q

            if encoded.count > policy.targetBytes && q > policy.minQuality {
                let midQ = ((q + policy.minQuality) * 0.5 * 100).rounded() / 100
                if midQ < q && midQ > policy.minQuality {
                    if let midData = uprightImage.jpegData(compressionQuality: midQ) {
                        encoded = midData
                        bestData = midData
                        bestQuality = midQ
                    }
                }
                if encoded.count > policy.targetBytes {
                    if let minData = uprightImage.jpegData(compressionQuality: policy.minQuality) {
                        encoded = minData
                        bestData = minData
                        bestQuality = policy.minQuality
                    }
                }
            }

            if bestData.count <= policy.hardMaxBytes || dimPass == 2 {
                break
            }
            currentScale *= 0.85
        }

        let elapsedMs = Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000)
        let ratio = originalBytes > 0 ? Double(bestData.count) / Double(originalBytes) : 1.0
        print("[SharedPhotoUpload] format=\(policy.captureFormat) orig=\(origW)x\(origH)(\(originalBytes)B) upload=\(finalW)x\(finalH)(\(bestData.count)B) q=\(String(format: "%.2f", bestQuality)) ratio=\(String(format: "%.2f", ratio)) ms=\(elapsedMs)")
        return SharedPhotoUploadResult(
            jpegData: bestData,
            originalWidth: origW,
            originalHeight: origH,
            originalBytes: originalBytes,
            uploadWidth: finalW,
            uploadHeight: finalH,
            uploadBytes: bestData.count,
            jpegQuality: bestQuality,
            encodeDurationMs: elapsedMs,
            compressionRatio: ratio,
            captureFormat: policy.captureFormat
        )
    }
}
