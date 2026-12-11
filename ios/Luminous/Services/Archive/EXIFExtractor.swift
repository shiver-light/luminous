import Foundation
import ImageIO

enum EXIFExtractor {
    static func extract(from data: Data) -> CameraEXIFMetadata? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }

        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]

        let focalLength = (exif[kCGImagePropertyExifFocalLength] as? NSNumber)?.doubleValue
        let focal35 = (exif[kCGImagePropertyExifFocalLenIn35mmFilm] as? NSNumber)?.intValue
        let aperture = (exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue
        let exposureTime = (exif[kCGImagePropertyExifExposureTime] as? NSNumber)?.doubleValue
        let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first?.intValue
        let exposureBias = (exif[kCGImagePropertyExifExposureBiasValue] as? NSNumber)?.doubleValue
        let flashRaw = (exif[kCGImagePropertyExifFlash] as? NSNumber)?.intValue
        let flashFired = flashRaw.map { ($0 & 0x1) != 0 }
        let lensModel = exif[kCGImagePropertyExifLensModel] as? String
        let cameraModel = tiff[kCGImagePropertyTIFFModel] as? String

        let meta = CameraEXIFMetadata(
            focalLengthMM: focalLength,
            focalLength35mm: focal35,
            aperture: aperture,
            exposureTimeSeconds: exposureTime,
            iso: iso,
            exposureBias: exposureBias,
            flashFired: flashFired,
            lensModel: lensModel,
            cameraType: cameraModel
        )

        if meta.focalLengthMM == nil, meta.focalLength35mm == nil, meta.aperture == nil,
           meta.exposureTimeSeconds == nil, meta.iso == nil, meta.lensModel == nil {
            return nil
        }
        return meta
    }
}
