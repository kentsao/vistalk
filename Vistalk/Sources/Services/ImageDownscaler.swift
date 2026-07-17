import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Downscales an image to at most `maxSide` pixels on its long edge and
/// re-encodes as JPEG. Full-resolution photos explode into thousands of
/// vision tokens and thrash the model (pipeline lesson: 0.05 tok/s → 11 tok/s
/// after capping at 1024). ImageIO only — no UIKit/AppKit divergence.
enum ImageDownscaler {
    static let maxSide = 1024

    enum DownscaleError: LocalizedError {
        case unreadable
        case encodingFailed

        var errorDescription: String? {
            switch self {
            case .unreadable: "That file couldn't be read as an image."
            case .encodingFailed: "The image couldn't be converted for the model."
            }
        }
    }

    static func jpegData(from imageData: Data, maxSide: Int = maxSide) throws -> Data {
        guard
            let source = CGImageSourceCreateWithData(imageData as CFData, nil),
            CGImageSourceGetCount(source) > 0
        else { throw DownscaleError.unreadable }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,  // bake in EXIF rotation
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        guard
            let cgImage = CGImageSourceCreateThumbnailAtIndex(
                source, 0, thumbnailOptions as CFDictionary)
        else { throw DownscaleError.unreadable }

        let output = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw DownscaleError.encodingFailed }
        CGImageDestinationAddImage(
            destination, cgImage,
            [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw DownscaleError.encodingFailed
        }
        return output as Data
    }

    static func base64JPEG(from imageData: Data, maxSide: Int = maxSide) throws -> String {
        try jpegData(from: imageData, maxSide: maxSide).base64EncodedString()
    }
}
