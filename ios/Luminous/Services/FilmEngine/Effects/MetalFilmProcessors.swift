import CoreImage
import Foundation
import Metal

final class MetalFilmKernelCache: @unchecked Sendable {
    static let shared = MetalFilmKernelCache()

    let device: MTLDevice?
    let commandQueue: MTLCommandQueue?
    let grainPipeline: MTLComputePipelineState?
    let developmentPipeline: MTLComputePipelineState?
    let seasonalPipeline: MTLComputePipelineState?

    private init() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            self.device = nil
            self.commandQueue = nil
            self.grainPipeline = nil
            self.developmentPipeline = nil
            self.seasonalPipeline = nil
            return
        }
        self.device = device
        self.commandQueue = queue

        let library = (try? device.makeDefaultLibrary(bundle: Bundle.main))
            ?? (try? device.makeDefaultLibrary(bundle: Bundle(for: MetalFilmKernelCache.self)))
            ?? device.makeDefaultLibrary()

        if let grainFn = library?.makeFunction(name: "filmLuminanceGrainKernel") {
            self.grainPipeline = try? device.makeComputePipelineState(function: grainFn)
        } else {
            self.grainPipeline = nil
        }

        if let devFn = library?.makeFunction(name: "filmDevelopmentVariationKernel") {
            self.developmentPipeline = try? device.makeComputePipelineState(function: devFn)
        } else {
            self.developmentPipeline = nil
        }

        if let seasonalFn = library?.makeFunction(name: "seasonalDevelopmentKernel") {
            self.seasonalPipeline = try? device.makeComputePipelineState(function: seasonalFn)
        } else {
            self.seasonalPipeline = nil
        }
    }
}

private struct GrainKernelParams {
    var amount: Float
    var scale: Float
    var seed: UInt32
    var padding: UInt32 = 0
}

private struct DevelopmentKernelParams {
    var variation: Float
    var edgeIrregularity: Float
    var seed: UInt32
    var width: UInt32
    var height: UInt32
}

final class FilmGrainProcessor: CIImageProcessorKernel {
    override class var outputFormat: CIFormat { .BGRA8 }
    override class var synchronizeInputs: Bool { false }

    override class func formatForInput(at input: Int32) -> CIFormat { .BGRA8 }

    override class func process(
        with inputs: [CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inTex = input.metalTexture,
              let outTex = output.metalTexture,
              let pipeline = MetalFilmKernelCache.shared.grainPipeline,
              let cmdBuffer = output.metalCommandBuffer,
              let encoder = cmdBuffer.makeComputeCommandEncoder() else {
            return
        }

        var params = GrainKernelParams(
            amount: Float((arguments?["amount"] as? Double) ?? 0.03),
            scale: Float((arguments?["scale"] as? Double) ?? 1.0),
            seed: UInt32(truncatingIfNeeded: (arguments?["seed"] as? UInt64) ?? 1)
        )

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(inTex, index: 0)
        encoder.setTexture(outTex, index: 1)
        encoder.setBytes(&params, length: MemoryLayout<GrainKernelParams>.stride, index: 0)

        let w = pipeline.threadExecutionWidth
        let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
        let threadsPerGroup = MTLSize(width: w, height: h, depth: 1)
        let threadgroups = MTLSize(
            width: (outTex.width + w - 1) / w,
            height: (outTex.height + h - 1) / h,
            depth: 1
        )
        encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        encoder.endEncoding()
    }
}

final class FilmDevelopmentProcessor: CIImageProcessorKernel {
    override class var outputFormat: CIFormat { .BGRA8 }
    override class var synchronizeInputs: Bool { false }

    override class func formatForInput(at input: Int32) -> CIFormat { .BGRA8 }

    override class func process(
        with inputs: [CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inTex = input.metalTexture,
              let outTex = output.metalTexture,
              let pipeline = MetalFilmKernelCache.shared.developmentPipeline,
              let cmdBuffer = output.metalCommandBuffer,
              let encoder = cmdBuffer.makeComputeCommandEncoder() else {
            return
        }

        var params = DevelopmentKernelParams(
            variation: Float((arguments?["variation"] as? Double) ?? 0.05),
            edgeIrregularity: Float((arguments?["edgeIrregularity"] as? Double) ?? 0.0),
            seed: UInt32(truncatingIfNeeded: (arguments?["seed"] as? UInt64) ?? 1),
            width: UInt32(outTex.width),
            height: UInt32(outTex.height)
        )

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(inTex, index: 0)
        encoder.setTexture(outTex, index: 1)
        encoder.setBytes(&params, length: MemoryLayout<DevelopmentKernelParams>.stride, index: 0)

        let w = pipeline.threadExecutionWidth
        let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
        let threadsPerGroup = MTLSize(width: w, height: h, depth: 1)
        let threadgroups = MTLSize(
            width: (outTex.width + w - 1) / w,
            height: (outTex.height + h - 1) / h,
            depth: 1
        )
        encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        encoder.endEncoding()
    }
}

private struct SeasonalKernelParams {
    var coldIntensity: Float
    var heatIntensity: Float
    var redGain: Float
    var greenGain: Float
    var blueGain: Float
    var blackPointLift: Float
    var highlightCompression: Float
    var defectType: UInt32
    var defectCenterX: Float
    var defectCenterY: Float
    var defectRadius: Float
    var defectStrength: Float
    var seed: UInt32
    var width: UInt32
    var height: UInt32
}

final class SeasonalDevelopmentProcessor: CIImageProcessorKernel {
    override class var outputFormat: CIFormat { .BGRA8 }
    override class var synchronizeInputs: Bool { false }

    override class func formatForInput(at input: Int32) -> CIFormat { .BGRA8 }

    override class func process(
        with inputs: [CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let inTex = input.metalTexture,
              let outTex = output.metalTexture,
              let pipeline = MetalFilmKernelCache.shared.seasonalPipeline,
              let cmdBuffer = output.metalCommandBuffer,
              let encoder = cmdBuffer.makeComputeCommandEncoder() else {
            return
        }

        var params = SeasonalKernelParams(
            coldIntensity: Float((arguments?["coldIntensity"] as? Double) ?? 0.0),
            heatIntensity: Float((arguments?["heatIntensity"] as? Double) ?? 0.0),
            redGain: Float((arguments?["redGain"] as? Double) ?? 1.0),
            greenGain: Float((arguments?["greenGain"] as? Double) ?? 1.0),
            blueGain: Float((arguments?["blueGain"] as? Double) ?? 1.0),
            blackPointLift: Float((arguments?["blackPointLift"] as? Double) ?? 0.0),
            highlightCompression: Float((arguments?["highlightCompression"] as? Double) ?? 0.0),
            defectType: UInt32((arguments?["defectType"] as? Int) ?? 0),
            defectCenterX: Float((arguments?["defectCenterX"] as? Double) ?? 0.5),
            defectCenterY: Float((arguments?["defectCenterY"] as? Double) ?? 0.5),
            defectRadius: Float((arguments?["defectRadius"] as? Double) ?? 0.0),
            defectStrength: Float((arguments?["defectStrength"] as? Double) ?? 0.0),
            seed: UInt32(truncatingIfNeeded: (arguments?["seed"] as? UInt64) ?? 1),
            width: UInt32(outTex.width),
            height: UInt32(outTex.height)
        )

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(inTex, index: 0)
        encoder.setTexture(outTex, index: 1)
        encoder.setBytes(&params, length: MemoryLayout<SeasonalKernelParams>.stride, index: 0)

        let w = pipeline.threadExecutionWidth
        let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
        let threadsPerGroup = MTLSize(width: w, height: h, depth: 1)
        let threadgroups = MTLSize(
            width: (outTex.width + w - 1) / w,
            height: (outTex.height + h - 1) / h,
            depth: 1
        )
        encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        encoder.endEncoding()
    }
}
