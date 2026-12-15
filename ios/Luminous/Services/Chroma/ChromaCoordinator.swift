import Foundation
import SwiftData
import UIKit

@MainActor
final class ChromaCoordinator {
    static let shared = ChromaCoordinator()

    private var inFlightDayKeys: Set<String> = []
    private var cancelledDayKeys: Set<String> = []
    private var backfillTask: Task<Void, Never>?

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    func signature(from data: Data?) -> ChromaSignature? {
        guard let data else { return nil }
        return try? decoder.decode(ChromaSignature.self, from: data)
    }

    func encode(_ signature: ChromaSignature) -> Data? {
        try? encoder.encode(signature)
    }

    func invalidate(dayKey: String) {
        cancelledDayKeys.insert(dayKey)
        inFlightDayKeys.remove(dayKey)
    }

    func analyzeArtworkIfNeeded(
        dayKey: String,
        context: ModelContext,
        storage: PhotoStorageService,
        processing: ImageProcessingService
    ) async -> ChromaSignature? {
        guard let artwork = try? ArtworkRepository(context: context).record(for: dayKey),
              artwork.deletedAt == nil else {
            return nil
        }
        if let existing = signature(from: artwork.chromaData),
           existing.analysisStatus == .completed,
           existing.algorithmVersion == ChromaAnalysisConfig.default.algorithmVersion {
            return existing
        }
        guard !inFlightDayKeys.contains(dayKey) else { return nil }
        inFlightDayKeys.insert(dayKey)
        cancelledDayKeys.remove(dayKey)
        defer { inFlightDayKeys.remove(dayKey) }

        let capturedOriginalName = artwork.originalName
        let adjustments = artwork.adjustmentsData.flatMap {
            try? decoder.decode(ImageAdjustments.self, from: $0)
        } ?? ImageAdjustments()

        // Check if linked to an Across Time work
        let coordinator = AcrossTimeCoordinator(context: context)
        let linkedWork = artwork.workID.flatMap { try? coordinator.work(forID: $0) }
            ?? (try? coordinator.work(forDayKey: dayKey))

        let config = ChromaAnalysisConfig.load()
        let palette = ChromaPalette.shared

        var resultSignature: ChromaSignature?

        if var work = linkedWork {
            if work.format == .halfFrame {
                if work.state == .completed, let first = work.firstCapture, let second = work.secondCapture {
                    let cg1 = await renderEffectiveCGImage(
                        imageName: first.sourceImageName,
                        adjustments: ImageAdjustments(
                            filmProfileID: work.filmProfileID,
                            filmSeed: first.filmSeed ?? 1,
                            developmentSnapshot: first.developmentSnapshot
                        ),
                        storage: storage,
                        processing: processing
                    )
                    let cg2 = await renderEffectiveCGImage(
                        imageName: second.sourceImageName,
                        adjustments: ImageAdjustments(
                            filmProfileID: work.filmProfileID,
                            filmSeed: second.filmSeed ?? 2,
                            developmentSnapshot: second.developmentSnapshot
                        ),
                        storage: storage,
                        processing: processing
                    )
                    let sig1 = cg1.flatMap { ChromaAnalyzer.analyze(cgImage: $0, sourceImageID: first.sourceImageName, config: config, palette: palette)?.signature }
                    let sig2 = cg2.flatMap { ChromaAnalyzer.analyze(cgImage: $0, sourceImageID: second.sourceImageName, config: config, palette: palette)?.signature }
                    let finalSig = (cg1 != nil && cg2 != nil)
                        ? ChromaAnalyzer.analyzePair(first: cg1!, second: cg2!, sourceImageID: work.finalImageName, config: config, palette: palette)?.signature
                        : (sig2 ?? sig1)

                    if var updatedFirst = work.firstCapture, let sig1 {
                        updatedFirst.chromaSignature = sig1
                        work.firstCapture = updatedFirst
                    }
                    if var updatedSecond = work.secondCapture, let sig2 {
                        updatedSecond.chromaSignature = sig2
                        work.secondCapture = updatedSecond
                    }
                    work.finalChromaSignature = finalSig
                    try? coordinator.save(work: work)

                    if dayKey == work.firstCaptureDate {
                        resultSignature = sig1 ?? finalSig
                    } else {
                        resultSignature = sig2 ?? finalSig
                    }
                } else if let first = work.firstCapture, dayKey == work.firstCaptureDate {
                    let cg1 = await renderEffectiveCGImage(
                        imageName: first.sourceImageName,
                        adjustments: ImageAdjustments(
                            filmProfileID: work.filmProfileID,
                            filmSeed: first.filmSeed ?? 1,
                            developmentSnapshot: first.developmentSnapshot
                        ),
                        storage: storage,
                        processing: processing
                    )
                    if let sig1 = cg1.flatMap({ ChromaAnalyzer.analyze(cgImage: $0, sourceImageID: first.sourceImageName, config: config, palette: palette)?.signature }) {
                        var updatedFirst = first
                        updatedFirst.chromaSignature = sig1
                        work.firstCapture = updatedFirst
                        try? coordinator.save(work: work)
                        resultSignature = sig1
                    }
                }
            } else if work.format == .doubleExposure {
                if work.state == .completed, let first = work.firstCapture, let second = work.secondCapture {
                    let cg1 = await renderEffectiveCGImage(
                        imageName: first.sourceImageName,
                        adjustments: ImageAdjustments(
                            filmProfileID: work.filmProfileID,
                            filmSeed: first.filmSeed ?? 1,
                            developmentSnapshot: first.developmentSnapshot
                        ),
                        storage: storage,
                        processing: processing
                    )
                    let cg2 = await renderEffectiveCGImage(
                        imageName: second.sourceImageName,
                        adjustments: ImageAdjustments(
                            filmProfileID: work.filmProfileID,
                            filmSeed: second.filmSeed ?? 2,
                            developmentSnapshot: second.developmentSnapshot
                        ),
                        storage: storage,
                        processing: processing
                    )
                    let sig1 = cg1.flatMap { ChromaAnalyzer.analyze(cgImage: $0, sourceImageID: first.sourceImageName, config: config, palette: palette)?.signature }
                    let sig2 = cg2.flatMap { ChromaAnalyzer.analyze(cgImage: $0, sourceImageID: second.sourceImageName, config: config, palette: palette)?.signature }

                    var finalSig: ChromaSignature?
                    if let firstRaw = try? await storage.image(named: first.sourceImageName),
                       let secondRaw = try? await storage.image(named: second.sourceImageName) {
                        let profile = work.filmProfileID.flatMap { FilmProfileCatalog.profile(id: $0) }
                        if let blendedData = try? DoubleExposureRenderer.render(
                            firstData: firstRaw,
                            secondData: secondRaw,
                            profile: profile,
                            seed: work.filmSeed ?? 1,
                            blendMode: work.blendMode,
                            seasonalParams: work.finalDevelopmentSnapshot?.resolvedRenderParameters,
                            isFullResolution: false
                        ),
                        let img = UIImage(data: blendedData),
                        let cgFinal = cropPaperIfNeeded(img: img, profile: profile) {
                            finalSig = ChromaAnalyzer.analyze(cgImage: cgFinal, sourceImageID: work.finalImageName, config: config, palette: palette)?.signature
                        }
                    }

                    if var updatedFirst = work.firstCapture, let sig1 {
                        updatedFirst.chromaSignature = sig1
                        work.firstCapture = updatedFirst
                    }
                    if var updatedSecond = work.secondCapture, let sig2 {
                        updatedSecond.chromaSignature = sig2
                        work.secondCapture = updatedSecond
                    }
                    work.finalChromaSignature = finalSig
                    try? coordinator.save(work: work)

                    resultSignature = (dayKey == work.firstCaptureDate) ? (sig1 ?? finalSig) : (finalSig ?? sig2)
                } else if let first = work.firstCapture, dayKey == work.firstCaptureDate {
                    let cg1 = await renderEffectiveCGImage(
                        imageName: first.sourceImageName,
                        adjustments: ImageAdjustments(
                            filmProfileID: work.filmProfileID,
                            filmSeed: first.filmSeed ?? 1,
                            developmentSnapshot: first.developmentSnapshot
                        ),
                        storage: storage,
                        processing: processing
                    )
                    if let sig1 = cg1.flatMap({ ChromaAnalyzer.analyze(cgImage: $0, sourceImageID: first.sourceImageName, config: config, palette: palette)?.signature }) {
                        var updatedFirst = first
                        updatedFirst.chromaSignature = sig1
                        work.firstCapture = updatedFirst
                        try? coordinator.save(work: work)
                        resultSignature = sig1
                    }
                }
            }
        }

        if resultSignature == nil {
            if let cg = await renderEffectiveCGImage(
                imageName: capturedOriginalName,
                adjustments: adjustments,
                storage: storage,
                processing: processing
            ) {
                resultSignature = await Task.detached(priority: .utility) {
                    ChromaAnalyzer.analyze(
                        cgImage: cg,
                        sourceImageID: capturedOriginalName,
                        config: config,
                        palette: palette
                    )?.signature
                }.value
            }
        }

        guard let finalResult = resultSignature, !cancelledDayKeys.contains(dayKey) else {
            return nil
        }

        // Verify artwork was not deleted or replaced while analyzing
        guard let currentArtwork = try? ArtworkRepository(context: context).record(for: dayKey),
              currentArtwork.deletedAt == nil,
              currentArtwork.originalName == capturedOriginalName else {
            return nil
        }

        currentArtwork.chromaData = encode(finalResult)
        try? context.save()
        return finalResult
    }

    func scheduleBackfill(
        context: ModelContext,
        storage: PhotoStorageService,
        processing: ImageProcessingService,
        priorityDayKeys: [String] = []
    ) {
        backfillTask?.cancel()
        backfillTask = Task {
            let allArtworks = (try? ArtworkRepository(context: context).all()) ?? []
            let pending = allArtworks.filter { art in
                art.deletedAt == nil &&
                (signature(from: art.chromaData)?.analysisStatus != .completed)
            }
            guard !pending.isEmpty else { return }
            let prioritySet = Set(priorityDayKeys)
            let currentMonthPrefix = String(DayKeyProvider().key(for: Date()).prefix(7))
            let currentYearPrefix = String(currentMonthPrefix.prefix(4))

            let sorted = pending.sorted { a, b in
                let rankA = priorityRank(a.dayKey, prioritySet: prioritySet, month: currentMonthPrefix, year: currentYearPrefix)
                let rankB = priorityRank(b.dayKey, prioritySet: prioritySet, month: currentMonthPrefix, year: currentYearPrefix)
                if rankA != rankB { return rankA < rankB }
                return a.dayKey > b.dayKey
            }

            for art in sorted {
                if Task.isCancelled { break }
                _ = await analyzeArtworkIfNeeded(
                    dayKey: art.dayKey,
                    context: context,
                    storage: storage,
                    processing: processing
                )
                try? await Task.sleep(nanoseconds: 40_000_000)
            }
        }
    }

    private func priorityRank(_ dayKey: String, prioritySet: Set<String>, month: String, year: String) -> Int {
        if prioritySet.contains(dayKey) { return 0 }
        if dayKey.hasPrefix(month) { return 1 }
        if dayKey.hasPrefix(year) { return 2 }
        return 3
    }

    private func renderEffectiveCGImage(
        imageName: String,
        adjustments: ImageAdjustments,
        storage: PhotoStorageService,
        processing: ImageProcessingService
    ) async -> CGImage? {
        guard let original = try? await storage.image(named: imageName) else { return nil }
        let source = (try? await processing.previewSource(from: original)) ?? original
        if let profileID = adjustments.filmProfileID,
           let profile = FilmProfileCatalog.profile(id: profileID),
           let ciInput = CIImage(data: source, options: [.applyOrientationProperty: true]),
           let cg = FilmEngine.shared.renderCGImage(
            ciInput,
            profile: profile,
            seed: adjustments.filmSeed ?? 1,
            extraAdjustments: adjustments,
            quality: .preview(maxDimension: 256, includePaper: false),
            seasonalParams: adjustments.developmentSnapshot?.resolvedRenderParameters
           ) {
            return cg
        }
        let renderedData = (adjustments == ImageAdjustments())
            ? source
            : ((try? await processing.render(original: source, adjustments: adjustments)) ?? source)
        return UIImage(data: renderedData)?.cgImage
    }

    private func cropPaperIfNeeded(img: UIImage, profile: FilmProfile?) -> CGImage? {
        guard let cg = img.cgImage else { return nil }
        guard let t = profile?.paperTemplate, t.outputWidth > 0, t.outputHeight > 0 else {
            return cg
        }
        let rect = CGRect(
            x: Double(cg.width) * (Double(t.leftInset) / Double(t.outputWidth)),
            y: Double(cg.height) * (Double(t.topInset) / Double(t.outputHeight)),
            width: Double(cg.width) * (Double(t.imageWidth) / Double(t.outputWidth)),
            height: Double(cg.height) * (Double(t.imageHeight) / Double(t.outputHeight))
        ).integral
        return cg.cropping(to: rect) ?? cg
    }
}
