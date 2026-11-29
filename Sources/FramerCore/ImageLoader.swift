import CoreGraphics
import Foundation
import ImageIO

public struct ImageLoadError: Error, LocalizedError, Sendable {
    public let message: String
    public var errorDescription: String? { message }
}

/// Full-resolution source image.
public struct LoadedImage: @unchecked Sendable {
    /// Raw pixels, as stored in the file.
    public let image: CGImage
    /// EXIF orientation to apply when rendering.
    public let orientation: CGImagePropertyOrientation
    /// File metadata (EXIF, IPTC, TIFF, GPS…).
    public let metadata: [String: Any]

    /// Dimensions once the orientation is applied.
    public var width: Int { orientation.swapsDimensions ? image.height : image.width }
    public var height: Int { orientation.swapsDimensions ? image.width : image.height }
}

/// Reduced (and already oriented) version of an image, for the preview.
public struct PreviewImage: @unchecked Sendable {
    public let image: CGImage
    /// Oriented dimensions of the full-resolution image.
    public let fullWidth: Int
    public let fullHeight: Int

    /// Ratio between the preview and the full resolution.
    public var scale: Double { Double(image.width) / Double(fullWidth) }
}

public enum ImageLoader {
    /// Extensions recognized when scanning a folder.
    public static let supportedExtensions: Set<String> = ["jpg", "jpeg", "png", "tif", "tiff", "heic", "heif", "webp", "bmp"]

    /// Loads and decodes the image at full resolution.
    public static func load(_ url: URL) throws -> LoadedImage {
        let source = try imageSource(url)
        let metadata = properties(source)
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldAllowFloat: false,
        ] as CFDictionary) else {
            throw ImageLoadError(message: L10n.tr("Unable to decode the image \"\(url.lastPathComponent)\".", "Impossible de décoder l'image « \(url.lastPathComponent) »."))
        }
        return LoadedImage(image: image, orientation: orientation(metadata), metadata: metadata)
    }

    /// Loads a reduced, oriented version (max side `maxPixelSize`), without decoding the whole
    /// image when the file contains a usable thumbnail.
    public static func loadPreview(_ url: URL, maxPixelSize: Int) throws -> PreviewImage {
        let source = try imageSource(url)
        let metadata = properties(source)
        guard let w = (metadata[kCGImagePropertyPixelWidth as String] as? NSNumber)?.intValue,
              let h = (metadata[kCGImagePropertyPixelHeight as String] as? NSNumber)?.intValue,
              w > 0, h > 0
        else {
            throw ImageLoadError(message: L10n.tr("Unreadable dimensions for \"\(url.lastPathComponent)\".", "Dimensions illisibles pour « \(url.lastPathComponent) »."))
        }
        let swaps = orientation(metadata).swapsDimensions
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary) else {
            throw ImageLoadError(message: L10n.tr("Unable to decode the image \"\(url.lastPathComponent)\".", "Impossible de décoder l'image « \(url.lastPathComponent) »."))
        }
        return PreviewImage(image: thumbnail, fullWidth: swaps ? h : w, fullHeight: swaps ? w : h)
    }

    private static func imageSource(_ url: URL) throws -> CGImageSource {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImageLoadError(message: L10n.tr("File not found: \(url.path)", "Fichier introuvable : \(url.path)"))
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0
        else {
            throw ImageLoadError(message: L10n.tr("Unrecognized image format: \"\(url.lastPathComponent)\".", "Format d'image non reconnu : « \(url.lastPathComponent) »."))
        }
        return source
    }

    private static func properties(_ source: CGImageSource) -> [String: Any] {
        (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? [:]
    }

    static func orientation(_ metadata: [String: Any]) -> CGImagePropertyOrientation {
        let raw = (metadata[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value ?? 1
        return CGImagePropertyOrientation(rawValue: raw) ?? .up
    }
}
