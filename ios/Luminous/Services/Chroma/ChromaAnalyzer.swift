import CoreGraphics
import Foundation
import UIKit

enum ChromaAnalyzer {
    private struct SamplePixel {
        let r: Int
        let g: Int
        let b: Int
        let lab: ChromaOKLab
        let centerWeight: Double
    }

    private struct Cluster {
        var center: ChromaOKLab
        var indices: [Int]
        var pixelRatio: Double
        var centerRatio: Double
    }

    static func analyze(
        image: UIImage,
        sourceImageID: String? = nil,
        sourceFingerprint: String? = nil,
        sourceRenderVersion: Int = 1,
        config: ChromaAnalysisConfig = .load(),
        palette: ChromaPalette = .shared
    ) -> ChromaAnalysisDebugResult? {
        guard let cg = image.cgImage else { return nil }
        return analyze(
            cgImage: cg,
            sourceImageID: sourceImageID,
            sourceFingerprint: sourceFingerprint,
            sourceRenderVersion: sourceRenderVersion,
            config: config,
            palette: palette
        )
    }

    static func analyze(
        cgImage: CGImage,
        sourceImageID: String? = nil,
        sourceFingerprint: String? = nil,
        sourceRenderVersion: Int = 1,
        config: ChromaAnalysisConfig = .load(),
        palette: ChromaPalette = .shared
    ) -> ChromaAnalysisDebugResult? {
        let samples = extractSamples(from: cgImage, maxDimension: config.maxAnalysisDimension)
        guard !samples.isEmpty else { return nil }
        return analyzeSamples(
            samples,
            sourceImageID: sourceImageID,
            sourceFingerprint: sourceFingerprint,
            sourceRenderVersion: sourceRenderVersion,
            config: config,
            palette: palette
        )
    }

    /// Combines two independent effective-area images with equal visual weight (for Half Frame).
    static func analyzePair(
        first: CGImage,
        second: CGImage,
        sourceImageID: String? = nil,
        sourceFingerprint: String? = nil,
        sourceRenderVersion: Int = 1,
        config: ChromaAnalysisConfig = .load(),
        palette: ChromaPalette = .shared
    ) -> ChromaAnalysisDebugResult? {
        let s1 = extractSamples(from: first, maxDimension: config.maxAnalysisDimension)
        let s2 = extractSamples(from: second, maxDimension: config.maxAnalysisDimension)
        let combined = s1 + s2
        guard !combined.isEmpty else { return nil }
        return analyzeSamples(
            combined,
            sourceImageID: sourceImageID,
            sourceFingerprint: sourceFingerprint,
            sourceRenderVersion: sourceRenderVersion,
            config: config,
            palette: palette
        )
    }

    /// Aggregates per-day representative colors into a Monthly or Yearly representative color.
    static func aggregate(
        signatures: [ChromaSignature],
        config: ChromaAnalysisConfig = .load(),
        palette: ChromaPalette = .shared
    ) -> ChromaSignature? {
        let valid = signatures.filter { $0.analysisStatus == .completed }
        guard !valid.isEmpty else { return nil }
        if valid.count == 1 { return valid[0] }

        let labs = valid.map {
            ChromaOKLab.fromSRGB(
                r: Double($0.red) / 255.0,
                g: Double($0.green) / 255.0,
                b: Double($0.blue) / 255.0
            )
        }
        let k = min(max(config.aggregationClusterCount, 2), valid.count)

        // Deterministic farthest-point seeding from sorted order
        var centroids: [ChromaOKLab] = []
        let sortedIndices = valid.indices.sorted {
            let a = valid[$0], b = valid[$1]
            return (a.red, a.green, a.blue) < (b.red, b.green, b.blue)
        }
        centroids.append(labs[sortedIndices[0]])
        while centroids.count < k {
            var bestIdx = sortedIndices[0]
            var bestDist = -1.0
            for idx in sortedIndices {
                let minD = centroids.map { labs[idx].distance(to: $0) }.min() ?? 0.0
                if minD > bestDist + 1e-12 {
                    bestDist = minD
                    bestIdx = idx
                }
            }
            centroids.append(labs[bestIdx])
        }

        var assignments = Array(repeating: 0, count: valid.count)
        for _ in 0..<config.maximumIterations {
            var changed = false
            for i in valid.indices {
                var bestC = 0
                var bestD = labs[i].distance(to: centroids[0])
                for c in 1..<k {
                    let d = labs[i].distance(to: centroids[c])
                    if d < bestD {
                        bestD = d
                        bestC = c
                    }
                }
                if assignments[i] != bestC {
                    assignments[i] = bestC
                    changed = true
                }
            }
            var newCentroids = Array(repeating: ChromaOKLab(l: 0, a: 0, b: 0), count: k)
            var counts = Array(repeating: 0, count: k)
            for i in valid.indices {
                let c = assignments[i]
                newCentroids[c] = ChromaOKLab(
                    l: newCentroids[c].l + labs[i].l,
                    a: newCentroids[c].a + labs[i].a,
                    b: newCentroids[c].b + labs[i].b
                )
                counts[c] += 1
            }
            var maxShift = 0.0
            for c in 0..<k where counts[c] > 0 {
                let updated = ChromaOKLab(
                    l: newCentroids[c].l / Double(counts[c]),
                    a: newCentroids[c].a / Double(counts[c]),
                    b: newCentroids[c].b / Double(counts[c])
                )
                maxShift = max(maxShift, updated.distance(to: centroids[c]))
                centroids[c] = updated
            }
            if !changed || maxShift < config.convergenceThreshold { break }
        }

        // Pick cluster covering the most days; tie-break by deterministic centroid order
        var clusterCounts = Array(repeating: 0, count: k)
        for c in assignments { clusterCounts[c] += 1 }
        let winningCluster = (0..<k).max { a, b in
            if clusterCounts[a] != clusterCounts[b] {
                return clusterCounts[a] < clusterCounts[b]
            }
            return a > b
        } ?? 0

        let center = centroids[winningCluster]
        let members = valid.indices.filter { assignments[$0] == winningCluster }
        let chosenIdx = members.min { a, b in
            let da = labs[a].distance(to: center)
            let db = labs[b].distance(to: center)
            if abs(da - db) > 1e-12 { return da < db }
            return valid[a].representativeHex < valid[b].representativeHex
        } ?? 0

        let chosen = valid[chosenIdx]
        let (matched, dist) = palette.match(r: chosen.red, g: chosen.green, b: chosen.blue, neutralChromaThreshold: config.neutralMatchChromaThreshold)
        return ChromaSignature(
            schemaVersion: config.schemaVersion,
            algorithmVersion: config.algorithmVersion,
            paletteVersion: matched.paletteVersion,
            sourceImageID: nil,
            sourceFingerprint: nil,
            sourceRenderVersion: 1,
            representativeHex: chosen.representativeHex,
            red: chosen.red,
            green: chosen.green,
            blue: chosen.blue,
            colorNameID: matched.id,
            colorNameZh: matched.nameZh,
            colorNameEn: matched.nameEn,
            referenceHex: matched.hex,
            matchDistance: dist,
            analyzedAt: Date(),
            analysisStatus: .completed
        )
    }

    private static func extractSamples(from cgImage: CGImage, maxDimension: Int) -> [SamplePixel] {
        let srcW = cgImage.width
        let srcH = cgImage.height
        guard srcW > 0, srcH > 0 else { return [] }

        let scale = min(1.0, Double(maxDimension) / Double(max(srcW, srcH)))
        let dstW = max(1, Int((Double(srcW) * scale).rounded()))
        let dstH = max(1, Int((Double(srcH) * scale).rounded()))

        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil,
                width: dstW,
                height: dstH,
                bitsPerComponent: 8,
                bytesPerRow: dstW * 4,
                space: srgb,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
              ) else {
            return []
        }
        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dstW, height: dstH))
        guard let data = ctx.data else { return [] }

        let ptr = data.bindMemory(to: UInt8.self, capacity: dstW * dstH * 4)
        var samples: [SamplePixel] = []
        samples.reserveCapacity(dstW * dstH)

        let cx = Double(dstW) * 0.5
        let cy = Double(dstH) * 0.5
        let maxR = max(hypot(cx, cy), 1.0)

        for y in 0..<dstH {
            for x in 0..<dstW {
                let idx = (y * dstW + x) * 4
                let a = Int(ptr[idx + 3])
                if a < 128 { continue }
                let r = Int(ptr[idx])
                let g = Int(ptr[idx + 1])
                let b = Int(ptr[idx + 2])
                let lab = ChromaOKLab.fromSRGB(r: Double(r) / 255.0, g: Double(g) / 255.0, b: Double(b) / 255.0)
                let distNorm = hypot(Double(x) - cx, Double(y) - cy) / maxR
                let centerWeight = max(0.0, 1.0 - distNorm)
                samples.append(SamplePixel(r: r, g: g, b: b, lab: lab, centerWeight: centerWeight))
            }
        }
        return samples
    }

    private static func analyzeSamples(
        _ samples: [SamplePixel],
        sourceImageID: String?,
        sourceFingerprint: String?,
        sourceRenderVersion: Int,
        config: ChromaAnalysisConfig,
        palette: ChromaPalette
    ) -> ChromaAnalysisDebugResult {
        let start = CFAbsoluteTimeGetCurrent()
        let totalCount = samples.count

        // Build deterministic 16x16x16 histogram for seeding
        var histCounts = Array(repeating: 0, count: 4096)
        var histSampleIdx = Array(repeating: -1, count: 4096)
        for (i, s) in samples.enumerated() {
            let bin = ((s.r >> 4) << 8) | ((s.g >> 4) << 4) | (s.b >> 4)
            histCounts[bin] += 1
            if histSampleIdx[bin] == -1 { histSampleIdx[bin] = i }
        }
        let populatedBins = (0..<4096).filter { histCounts[$0] > 0 }
        let k = min(config.initialClusterCount, populatedBins.count)

        var centroids: [ChromaOKLab] = []
        centroids.reserveCapacity(k)
        if let firstBin = populatedBins.max(by: { a, b in
            histCounts[a] != histCounts[b] ? histCounts[a] < histCounts[b] : a > b
        }) {
            centroids.append(samples[histSampleIdx[firstBin]].lab)
        }
        while centroids.count < k {
            var bestBin = populatedBins[0]
            var bestScore = -1.0
            for bin in populatedBins {
                let lab = samples[histSampleIdx[bin]].lab
                let minD = centroids.map { lab.distance(to: $0) }.min() ?? 0.0
                if minD > bestScore + 1e-12 {
                    bestScore = minD
                    bestBin = bin
                }
            }
            centroids.append(samples[histSampleIdx[bestBin]].lab)
        }

        var assignments = Array(repeating: 0, count: totalCount)
        if k > 1 {
            for _ in 0..<config.maximumIterations {
                var changed = false
                for i in 0..<totalCount {
                    let lab = samples[i].lab
                    var bestC = 0
                    var bestD = lab.distance(to: centroids[0])
                    for c in 1..<k {
                        let d = lab.distance(to: centroids[c])
                        if d < bestD {
                            bestD = d
                            bestC = c
                        }
                    }
                    if assignments[i] != bestC {
                        assignments[i] = bestC
                        changed = true
                    }
                }
                var sumL = Array(repeating: 0.0, count: k)
                var sumA = Array(repeating: 0.0, count: k)
                var sumB = Array(repeating: 0.0, count: k)
                var counts = Array(repeating: 0, count: k)
                for i in 0..<totalCount {
                    let c = assignments[i]
                    sumL[c] += samples[i].lab.l
                    sumA[c] += samples[i].lab.a
                    sumB[c] += samples[i].lab.b
                    counts[c] += 1
                }
                var maxShift = 0.0
                for c in 0..<k where counts[c] > 0 {
                    let next = ChromaOKLab(
                        l: sumL[c] / Double(counts[c]),
                        a: sumA[c] / Double(counts[c]),
                        b: sumB[c] / Double(counts[c])
                    )
                    maxShift = max(maxShift, next.distance(to: centroids[c]))
                    centroids[c] = next
                }
                if !changed || maxShift < config.convergenceThreshold { break }
            }
        }

        // Build initial clusters
        var grouped = Array(repeating: [Int](), count: k)
        for i in 0..<totalCount { grouped[assignments[i]].append(i) }
        var clusters: [Cluster] = grouped.enumerated().compactMap { idx, memberIndices in
            guard !memberIndices.isEmpty else { return nil }
            let ratio = Double(memberIndices.count) / Double(totalCount)
            let centerRatio = memberIndices.reduce(0.0) { $0 + samples[$1].centerWeight } / Double(memberIndices.count)
            return Cluster(center: centroids[idx], indices: memberIndices, pixelRatio: ratio, centerRatio: centerRatio)
        }

        // Merge similar clusters (largest first)
        clusters.sort { $0.indices.count > $1.indices.count }
        var merged: [Cluster] = []
        for cluster in clusters {
            if let matchIdx = merged.firstIndex(where: { $0.center.distance(to: cluster.center) < config.mergeDistance }) {
                let c1 = merged[matchIdx]
                let n1 = Double(c1.indices.count)
                let n2 = Double(cluster.indices.count)
                let combinedIndices = c1.indices + cluster.indices
                let wSum = n1 + n2
                let nextCenter = ChromaOKLab(
                    l: (c1.center.l * n1 + cluster.center.l * n2) / wSum,
                    a: (c1.center.a * n1 + cluster.center.a * n2) / wSum,
                    b: (c1.center.b * n1 + cluster.center.b * n2) / wSum
                )
                merged[matchIdx] = Cluster(
                    center: nextCenter,
                    indices: combinedIndices,
                    pixelRatio: Double(combinedIndices.count) / Double(totalCount),
                    centerRatio: (c1.centerRatio * n1 + cluster.centerRatio * n2) / wSum
                )
            } else {
                merged.append(cluster)
            }
        }

        // Filter tiny noise clusters while preserving meaningful high-chroma candidates
        var candidates = merged.filter { cluster in
            cluster.pixelRatio >= config.minimumClusterRatio ||
            (cluster.center.chroma >= 0.10 && cluster.pixelRatio >= 0.003)
        }
        if candidates.isEmpty, let largest = merged.first {
            candidates = [largest]
        }

        let avgChroma = samples.reduce(0.0) { $0 + $1.lab.chroma } / Double(totalCount)
        let avgLightness = samples.reduce(0.0) { $0 + $1.lab.l } / Double(totalCount)
        let isLowChromaImage = avgChroma < config.lowChromaImageThreshold
        let isExtremeLightness = avgLightness < 0.18 || avgLightness > 0.84
        let maxRatio = max(candidates.map(\.pixelRatio).max() ?? 1.0, 1e-6)

        struct ScoredCandidate {
            let cluster: Cluster
            let repSample: SamplePixel
            let debug: ChromaCandidateDebug
        }

        let scored: [ScoredCandidate] = candidates.map { cluster in
            let areaScore = sqrt(min(max(cluster.pixelRatio / maxRatio, 0.0), 1.0))
            var chromaScore = min(max(cluster.center.chroma / max(config.chromaReference, 1e-6), 0.0), 1.0)
            if isLowChromaImage {
                chromaScore *= 0.15
            }

            let weightedDist = candidates.reduce(0.0) { acc, other in
                acc + other.pixelRatio * cluster.center.distance(to: other.center)
            }
            let rawSaliency = min(max(weightedDist / 0.35, 0.0), 1.0)
            let areaAttenuation = min(1.0, cluster.pixelRatio / 0.06)
            let saliencyScore = rawSaliency * areaAttenuation * (0.85 + 0.15 * cluster.centerRatio)

            var lightnessScore = max(0.0, 1.0 - abs(2.0 * cluster.center.l - 1.0))
            if isExtremeLightness {
                lightnessScore *= 0.35
            }

            let w = config.scoringWeights
            let total = w.area * areaScore + w.chroma * chromaScore + w.saliency * saliencyScore + w.lightness * lightnessScore

            let repIdx = cluster.indices.min { a, b in
                let da = samples[a].lab.distance(to: cluster.center)
                let db = samples[b].lab.distance(to: cluster.center)
                if abs(da - db) > 1e-12 { return da < db }
                let sa = samples[a], sb = samples[b]
                return (sa.r, sa.g, sa.b) < (sb.r, sb.g, sb.b)
            } ?? cluster.indices[0]
            let rep = samples[repIdx]
            let hex = String(format: "#%02X%02X%02X", rep.r, rep.g, rep.b)
            return ScoredCandidate(
                cluster: cluster,
                repSample: rep,
                debug: ChromaCandidateDebug(
                    hex: hex,
                    red: rep.r,
                    green: rep.g,
                    blue: rep.b,
                    pixelRatio: cluster.pixelRatio,
                    areaScore: areaScore,
                    chromaScore: chromaScore,
                    saliencyScore: saliencyScore,
                    lightnessScore: lightnessScore,
                    totalScore: total
                )
            )
        }

        let sortedScored = scored.sorted { a, b in
            if abs(a.debug.totalScore - b.debug.totalScore) > 1e-4 {
                return a.debug.totalScore > b.debug.totalScore
            }
            if abs(a.cluster.pixelRatio - b.cluster.pixelRatio) > 1e-6 {
                return a.cluster.pixelRatio > b.cluster.pixelRatio
            }
            return (a.repSample.r, a.repSample.g, a.repSample.b) < (b.repSample.r, b.repSample.g, b.repSample.b)
        }

        let winner = sortedScored[0]
        let (matched, dist) = palette.match(
            r: winner.repSample.r,
            g: winner.repSample.g,
            b: winner.repSample.b,
            neutralChromaThreshold: config.neutralMatchChromaThreshold
        )
        let signature = ChromaSignature(
            schemaVersion: config.schemaVersion,
            algorithmVersion: config.algorithmVersion,
            paletteVersion: matched.paletteVersion,
            sourceImageID: sourceImageID,
            sourceFingerprint: sourceFingerprint,
            sourceRenderVersion: sourceRenderVersion,
            representativeHex: winner.debug.hex,
            red: winner.repSample.r,
            green: winner.repSample.g,
            blue: winner.repSample.b,
            colorNameID: matched.id,
            colorNameZh: matched.nameZh,
            colorNameEn: matched.nameEn,
            referenceHex: matched.hex,
            matchDistance: dist,
            analyzedAt: Date(),
            analysisStatus: .completed
        )
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        return ChromaAnalysisDebugResult(
            signature: signature,
            initialClusterCount: k,
            mergedCandidates: sortedScored.map(\.debug),
            sampleCount: totalCount,
            durationMs: elapsedMs
        )
    }
}
