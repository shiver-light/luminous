import CoreImage
import Foundation

enum CubeLUTError: Error {
    case invalidFormat
    case mismatchedDataCount
}

struct CubeLUTData: Sendable {
    let dimension: Int
    let cubeData: Data
}

enum CubeLUTLoader {
    static func parse(contents: String) throws -> CubeLUTData {
        var dimension = 0
        var floats: [Float] = []

        for rawLine in contents.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("TITLE") || line.hasPrefix("DOMAIN_MIN") || line.hasPrefix("DOMAIN_MAX") {
                continue
            }
            if line.hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 2, let size = Int(parts[1]), size >= 2, size <= 64 {
                    dimension = size
                } else {
                    throw CubeLUTError.invalidFormat
                }
                continue
            }
            let components = line.split(whereSeparator: { $0.isWhitespace })
            if components.count == 3,
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                floats.append(r)
                floats.append(g)
                floats.append(b)
                floats.append(1.0)
            }
        }

        guard dimension >= 2 else { throw CubeLUTError.invalidFormat }
        let expectedCount = dimension * dimension * dimension * 4
        guard floats.count == expectedCount else { throw CubeLUTError.mismatchedDataCount }

        let data = floats.withUnsafeBufferPointer { Data(buffer: $0) }
        return CubeLUTData(dimension: dimension, cubeData: data)
    }

    static func makeFilter(named fileName: String, bundle: Bundle = .main) -> CIFilter? {
        let url = bundle.url(forResource: fileName, withExtension: nil)
            ?? bundle.url(forResource: (fileName as NSString).deletingPathExtension, withExtension: "cube")
        guard let url,
              let contents = try? String(contentsOf: url, encoding: .utf8),
              let parsed = try? parse(contents: contents) else {
            return nil
        }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        return CIFilter(
            name: "CIColorCubeWithColorSpace",
            parameters: [
                "inputCubeDimension": parsed.dimension,
                "inputCubeData": parsed.cubeData,
                "inputColorSpace": colorSpace
            ]
        )
    }
}
