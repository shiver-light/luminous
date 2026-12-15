package app.luminous.core.chroma

import android.graphics.Bitmap
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

object ChromaAnalyzer {
    private data class SamplePixel(
        val r: Int,
        val g: Int,
        val b: Int,
        val lab: ChromaOKLab,
        val centerWeight: Double,
    )

    private data class Cluster(
        val center: ChromaOKLab,
        val indices: List<Int>,
        val pixelRatio: Double,
        val centerRatio: Double,
    )

    fun analyze(
        bitmap: Bitmap,
        palette: ChromaPalette,
        config: ChromaAnalysisConfig = ChromaAnalysisConfig(),
        sourceImageID: String? = null,
        sourceFingerprint: String? = null,
        sourceRenderVersion: Int = 1,
        nowMillis: Long = System.currentTimeMillis(),
    ): ChromaAnalysisDebugResult? {
        val samples = extractSamples(bitmap, config.maxAnalysisDimension)
        if (samples.isEmpty()) return null
        return analyzeSamples(
            samples = samples,
            palette = palette,
            config = config,
            sourceImageID = sourceImageID,
            sourceFingerprint = sourceFingerprint,
            sourceRenderVersion = sourceRenderVersion,
            nowMillis = nowMillis,
        )
    }

    fun analyzePair(
        first: Bitmap,
        second: Bitmap,
        palette: ChromaPalette,
        config: ChromaAnalysisConfig = ChromaAnalysisConfig(),
        sourceImageID: String? = null,
        sourceFingerprint: String? = null,
        sourceRenderVersion: Int = 1,
        nowMillis: Long = System.currentTimeMillis(),
    ): ChromaAnalysisDebugResult? {
        val s1 = extractSamples(first, config.maxAnalysisDimension)
        val s2 = extractSamples(second, config.maxAnalysisDimension)
        val combined = s1 + s2
        if (combined.isEmpty()) return null
        return analyzeSamples(
            samples = combined,
            palette = palette,
            config = config,
            sourceImageID = sourceImageID,
            sourceFingerprint = sourceFingerprint,
            sourceRenderVersion = sourceRenderVersion,
            nowMillis = nowMillis,
        )
    }

    fun aggregate(
        signatures: List<ChromaSignature>,
        palette: ChromaPalette,
        config: ChromaAnalysisConfig = ChromaAnalysisConfig(),
        nowMillis: Long = System.currentTimeMillis(),
    ): ChromaSignature? {
        val valid = signatures.filter { it.analysisStatus == ChromaAnalysisStatus.COMPLETED }
        if (valid.isEmpty()) return null
        if (valid.size == 1) return valid[0]

        val labs = valid.map { ChromaOKLab.fromSRGB(it.red / 255.0, it.green / 255.0, it.blue / 255.0) }
        val k = min(max(config.aggregationClusterCount, 2), valid.size)

        val sortedIndices = valid.indices.sortedWith(compareBy({ valid[it].red }, { valid[it].green }, { valid[it].blue }))
        val centroids = mutableListOf(labs[sortedIndices[0]])
        while (centroids.size < k) {
            var bestIdx = sortedIndices[0]
            var bestDist = -1.0
            for (idx in sortedIndices) {
                val minD = centroids.minOf { labs[idx].distanceTo(it) }
                if (minD > bestDist + 1e-12) {
                    bestDist = minD
                    bestIdx = idx
                }
            }
            centroids.add(labs[bestIdx])
        }

        val assignments = IntArray(valid.size)
        for (iter in 0 until config.maximumIterations) {
            var changed = false
            for (i in valid.indices) {
                var bestC = 0
                var bestD = labs[i].distanceTo(centroids[0])
                for (c in 1 until k) {
                    val d = labs[i].distanceTo(centroids[c])
                    if (d < bestD) {
                        bestD = d
                        bestC = c
                    }
                }
                if (assignments[i] != bestC) {
                    assignments[i] = bestC
                    changed = true
                }
            }
            val sumL = DoubleArray(k)
            val sumA = DoubleArray(k)
            val sumB = DoubleArray(k)
            val counts = IntArray(k)
            for (i in valid.indices) {
                val c = assignments[i]
                sumL[c] += labs[i].l
                sumA[c] += labs[i].a
                sumB[c] += labs[i].b
                counts[c]++
            }
            var maxShift = 0.0
            for (c in 0 until k) {
                if (counts[c] > 0) {
                    val updated = ChromaOKLab(sumL[c] / counts[c], sumA[c] / counts[c], sumB[c] / counts[c])
                    maxShift = max(maxShift, updated.distanceTo(centroids[c]))
                    centroids[c] = updated
                }
            }
            if (!changed || maxShift < config.convergenceThreshold) break
        }

        val clusterCounts = IntArray(k)
        for (c in assignments) clusterCounts[c]++
        var winningCluster = 0
        for (c in 1 until k) {
            if (clusterCounts[c] > clusterCounts[winningCluster]) winningCluster = c
        }
        val center = centroids[winningCluster]
        val members = valid.indices.filter { assignments[it] == winningCluster }
        val chosenIdx = members.minWithOrNull { a, b ->
            val da = labs[a].distanceTo(center)
            val db = labs[b].distanceTo(center)
            if (abs(da - db) > 1e-12) da.compareTo(db) else valid[a].representativeHex.compareTo(valid[b].representativeHex)
        } ?: 0

        val chosen = valid[chosenIdx]
        val (matched, dist) = palette.match(chosen.red, chosen.green, chosen.blue, config.neutralMatchChromaThreshold)
        return ChromaSignature(
            schemaVersion = config.schemaVersion,
            algorithmVersion = config.algorithmVersion,
            paletteVersion = matched.paletteVersion,
            representativeHex = chosen.representativeHex,
            red = chosen.red,
            green = chosen.green,
            blue = chosen.blue,
            colorNameID = matched.id,
            colorNameZh = matched.nameZh,
            colorNameEn = matched.nameEn,
            referenceHex = matched.hex,
            matchDistance = dist,
            analyzedAtEpochMillis = nowMillis,
            analysisStatus = ChromaAnalysisStatus.COMPLETED,
        )
    }

    private fun extractSamples(bitmap: Bitmap, maxDimension: Int): List<SamplePixel> {
        val srcW = bitmap.width
        val srcH = bitmap.height
        if (srcW <= 0 || srcH <= 0) return emptyList()

        val scale = min(1.0, maxDimension.toDouble() / max(srcW, srcH).toDouble())
        val dstW = max(1, (srcW * scale).roundToInt())
        val dstH = max(1, (srcH * scale).roundToInt())

        val scaled = if (dstW != srcW || dstH != srcH) {
            Bitmap.createScaledBitmap(bitmap, dstW, dstH, true)
        } else {
            bitmap
        }
        val argbBitmap = if (scaled.config == Bitmap.Config.ARGB_8888) {
            scaled
        } else {
            scaled.copy(Bitmap.Config.ARGB_8888, false)
        }
        val pixels = IntArray(dstW * dstH)
        argbBitmap.getPixels(pixels, 0, dstW, 0, 0, dstW, dstH)
        if (argbBitmap !== scaled && argbBitmap !== bitmap) argbBitmap.recycle()
        if (scaled !== bitmap) scaled.recycle()

        val samples = ArrayList<SamplePixel>(pixels.size)
        val cx = dstW * 0.5
        val cy = dstH * 0.5
        val maxR = max(hypot(cx, cy), 1.0)

        for (y in 0 until dstH) {
            for (x in 0 until dstW) {
                val px = pixels[y * dstW + x]
                val a = (px ushr 24) and 0xFF
                if (a < 128) continue
                val r = (px ushr 16) and 0xFF
                val g = (px ushr 8) and 0xFF
                val b = px and 0xFF
                val lab = ChromaOKLab.fromSRGB(r / 255.0, g / 255.0, b / 255.0)
                val distNorm = hypot(x - cx, y - cy) / maxR
                val centerWeight = max(0.0, 1.0 - distNorm)
                samples.add(SamplePixel(r, g, b, lab, centerWeight))
            }
        }
        return samples
    }

    private fun analyzeSamples(
        samples: List<SamplePixel>,
        palette: ChromaPalette,
        config: ChromaAnalysisConfig,
        sourceImageID: String?,
        sourceFingerprint: String?,
        sourceRenderVersion: Int,
        nowMillis: Long,
    ): ChromaAnalysisDebugResult {
        val startNs = System.nanoTime()
        val totalCount = samples.size

        val histCounts = IntArray(4096)
        val histSampleIdx = IntArray(4096) { -1 }
        for (i in samples.indices) {
            val s = samples[i]
            val bin = ((s.r shr 4) shl 8) or ((s.g shr 4) shl 4) or (s.b shr 4)
            histCounts[bin]++
            if (histSampleIdx[bin] == -1) histSampleIdx[bin] = i
        }
        val populatedBins = (0 until 4096).filter { histCounts[it] > 0 }
        val k = min(config.initialClusterCount, populatedBins.size)

        val centroids = ArrayList<ChromaOKLab>(k)
        val firstBin = populatedBins.maxWithOrNull { a, b ->
            if (histCounts[a] != histCounts[b]) histCounts[a].compareTo(histCounts[b]) else b.compareTo(a)
        } ?: populatedBins[0]
        centroids.add(samples[histSampleIdx[firstBin]].lab)

        while (centroids.size < k) {
            var bestBin = populatedBins[0]
            var bestScore = -1.0
            for (bin in populatedBins) {
                val lab = samples[histSampleIdx[bin]].lab
                val minD = centroids.minOf { lab.distanceTo(it) }
                if (minD > bestScore + 1e-12) {
                    bestScore = minD
                    bestBin = bin
                }
            }
            centroids.add(samples[histSampleIdx[bestBin]].lab)
        }

        val assignments = IntArray(totalCount)
        if (k > 1) {
            for (iter in 0 until config.maximumIterations) {
                var changed = false
                for (i in 0 until totalCount) {
                    val lab = samples[i].lab
                    var bestC = 0
                    var bestD = lab.distanceTo(centroids[0])
                    for (c in 1 until k) {
                        val d = lab.distanceTo(centroids[c])
                        if (d < bestD) {
                            bestD = d
                            bestC = c
                        }
                    }
                    if (assignments[i] != bestC) {
                        assignments[i] = bestC
                        changed = true
                    }
                }
                val sumL = DoubleArray(k)
                val sumA = DoubleArray(k)
                val sumB = DoubleArray(k)
                val counts = IntArray(k)
                for (i in 0 until totalCount) {
                    val c = assignments[i]
                    sumL[c] += samples[i].lab.l
                    sumA[c] += samples[i].lab.a
                    sumB[c] += samples[i].lab.b
                    counts[c]++
                }
                var maxShift = 0.0
                for (c in 0 until k) {
                    if (counts[c] > 0) {
                        val next = ChromaOKLab(sumL[c] / counts[c], sumA[c] / counts[c], sumB[c] / counts[c])
                        maxShift = max(maxShift, next.distanceTo(centroids[c]))
                        centroids[c] = next
                    }
                }
                if (!changed || maxShift < config.convergenceThreshold) break
            }
        }

        val grouped = Array(k) { ArrayList<Int>() }
        for (i in 0 until totalCount) grouped[assignments[i]].add(i)
        val clusters = grouped.mapIndexedNotNull { idx, memberIndices ->
            if (memberIndices.isEmpty()) return@mapIndexedNotNull null
            val ratio = memberIndices.size.toDouble() / totalCount.toDouble()
            val centerRatio = memberIndices.sumOf { samples[it].centerWeight } / memberIndices.size.toDouble()
            Cluster(centroids[idx], memberIndices, ratio, centerRatio)
        }.sortedByDescending { it.indices.size }

        val merged = ArrayList<Cluster>()
        for (cluster in clusters) {
            val matchIdx = merged.indexOfFirst { it.center.distanceTo(cluster.center) < config.mergeDistance }
            if (matchIdx >= 0) {
                val c1 = merged[matchIdx]
                val n1 = c1.indices.size.toDouble()
                val n2 = cluster.indices.size.toDouble()
                val wSum = n1 + n2
                val combinedIndices = c1.indices + cluster.indices
                val nextCenter = ChromaOKLab(
                    (c1.center.l * n1 + cluster.center.l * n2) / wSum,
                    (c1.center.a * n1 + cluster.center.a * n2) / wSum,
                    (c1.center.b * n1 + cluster.center.b * n2) / wSum,
                )
                merged[matchIdx] = Cluster(
                    center = nextCenter,
                    indices = combinedIndices,
                    pixelRatio = combinedIndices.size.toDouble() / totalCount.toDouble(),
                    centerRatio = (c1.centerRatio * n1 + cluster.centerRatio * n2) / wSum,
                )
            } else {
                merged.add(cluster)
            }
        }

        var candidates = merged.filter { cluster ->
            cluster.pixelRatio >= config.minimumClusterRatio ||
                (cluster.center.chroma >= 0.10 && cluster.pixelRatio >= 0.003)
        }
        if (candidates.isEmpty() && merged.isNotEmpty()) {
            candidates = listOf(merged.first())
        }

        val avgChroma = samples.sumOf { it.lab.chroma } / totalCount.toDouble()
        val avgLightness = samples.sumOf { it.lab.l } / totalCount.toDouble()
        val isLowChromaImage = avgChroma < config.lowChromaImageThreshold
        val isExtremeLightness = avgLightness < 0.18 || avgLightness > 0.84
        val maxRatio = max(candidates.maxOfOrNull { it.pixelRatio } ?: 1.0, 1e-6)

        data class ScoredCandidate(
            val cluster: Cluster,
            val repSample: SamplePixel,
            val debug: ChromaCandidateDebug,
        )

        val scored = candidates.map { cluster ->
            val areaScore = sqrt((cluster.pixelRatio / maxRatio).coerceIn(0.0, 1.0))
            var chromaScore = (cluster.center.chroma / max(config.chromaReference, 1e-6)).coerceIn(0.0, 1.0)
            if (isLowChromaImage) chromaScore *= 0.15

            val weightedDist = candidates.sumOf { other ->
                other.pixelRatio * cluster.center.distanceTo(other.center)
            }
            val rawSaliency = (weightedDist / 0.35).coerceIn(0.0, 1.0)
            val areaAttenuation = min(1.0, cluster.pixelRatio / 0.06)
            val saliencyScore = rawSaliency * areaAttenuation * (0.85 + 0.15 * cluster.centerRatio)

            var lightnessScore = max(0.0, 1.0 - abs(2.0 * cluster.center.l - 1.0))
            if (isExtremeLightness) lightnessScore *= 0.35

            val w = config.scoringWeights
            val total = w.area * areaScore + w.chroma * chromaScore + w.saliency * saliencyScore + w.lightness * lightnessScore

            val repIdx = cluster.indices.minWithOrNull { a, b ->
                val da = samples[a].lab.distanceTo(cluster.center)
                val db = samples[b].lab.distanceTo(cluster.center)
                if (abs(da - db) > 1e-12) {
                    da.compareTo(db)
                } else {
                    val sa = samples[a]
                    val sb = samples[b]
                    compareValuesBy(sa, sb, { it.r }, { it.g }, { it.b })
                }
            } ?: cluster.indices[0]
            val rep = samples[repIdx]
            val hex = String.format("#%02X%02X%02X", rep.r, rep.g, rep.b)
            ScoredCandidate(
                cluster = cluster,
                repSample = rep,
                debug = ChromaCandidateDebug(
                    hex = hex,
                    red = rep.r,
                    green = rep.g,
                    blue = rep.b,
                    pixelRatio = cluster.pixelRatio,
                    areaScore = areaScore,
                    chromaScore = chromaScore,
                    saliencyScore = saliencyScore,
                    lightnessScore = lightnessScore,
                    totalScore = total,
                ),
            )
        }

        val sortedScored = scored.sortedWith { a, b ->
            when {
                abs(a.debug.totalScore - b.debug.totalScore) > 1e-4 -> b.debug.totalScore.compareTo(a.debug.totalScore)
                abs(a.cluster.pixelRatio - b.cluster.pixelRatio) > 1e-6 -> b.cluster.pixelRatio.compareTo(a.cluster.pixelRatio)
                else -> compareValuesBy(a.repSample, b.repSample, { it.r }, { it.g }, { it.b })
            }
        }

        val winner = sortedScored[0]
        val (matched, dist) = palette.match(
            winner.repSample.r,
            winner.repSample.g,
            winner.repSample.b,
            config.neutralMatchChromaThreshold,
        )
        val signature = ChromaSignature(
            schemaVersion = config.schemaVersion,
            algorithmVersion = config.algorithmVersion,
            paletteVersion = matched.paletteVersion,
            sourceImageID = sourceImageID,
            sourceFingerprint = sourceFingerprint,
            sourceRenderVersion = sourceRenderVersion,
            representativeHex = winner.debug.hex,
            red = winner.repSample.r,
            green = winner.repSample.g,
            blue = winner.repSample.b,
            colorNameID = matched.id,
            colorNameZh = matched.nameZh,
            colorNameEn = matched.nameEn,
            referenceHex = matched.hex,
            matchDistance = dist,
            analyzedAtEpochMillis = nowMillis,
            analysisStatus = ChromaAnalysisStatus.COMPLETED,
        )
        val elapsedMs = (System.nanoTime() - startNs) / 1_000_000.0
        return ChromaAnalysisDebugResult(
            signature = signature,
            initialClusterCount = k,
            mergedCandidates = sortedScored.map { it.debug },
            sampleCount = totalCount,
            durationMs = elapsedMs,
        )
    }
}
