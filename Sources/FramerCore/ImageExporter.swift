import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct ExportError: Error, LocalizedError, Sendable {
    public let message: String
    public var errorDescription: String? { message }
}

public enum ImageExporter {
    /// Writes the image as 8-bit JPEG or PNG. The image's ICC profile is embedded and the
    /// source metadata is carried over (orientation reset to 1, dimensions updated).
    /// Writing goes through a temporary file: on failure, the destination is left intact.
    public static func write(
        _ image: CGImage, to url: URL, settings: ExportSettings, metadata: [String: Any] = [:]
    ) throws {
        let type: UTType = settings.format == .jpeg ? .jpeg : .png
        let fm = FileManager.default
        let temp = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")

        guard let destination = CGImageDestinationCreateWithURL(
            temp as CFURL, type.identifier as CFString, 1, nil
        ) else {
            throw ExportError(message: L10n.tr("Unable to create \"\(url.path)\".", "Impossible de créer « \(url.path) »."))
        }

        var properties = sanitizedMetadata(metadata, width: image.width, height: image.height)
        if settings.format == .jpeg {
            let quality = Double(min(100, max(0, settings.jpegQuality))) / 100
            properties[kCGImageDestinationLossyCompressionQuality as String] = quality
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? fm.removeItem(at: temp)
            throw ExportError(message: L10n.tr("Failed to write \"\(url.lastPathComponent)\".", "Échec de l'écriture de « \(url.lastPathComponent) »."))
        }

        do {
            if fm.fileExists(atPath: url.path) {
                _ = try fm.replaceItemAt(url, withItemAt: temp)
            } else {
                try fm.moveItem(at: temp, to: url)
            }
        } catch {
            try? fm.removeItem(at: temp)
            throw ExportError(message: L10n.tr("Unable to save \"\(url.path)\": \(error.localizedDescription)", "Impossible d'enregistrer « \(url.path) » : \(error.localizedDescription)"))
        }
    }

    /// Carries over the source metadata, removing what describes the old file.
    static func sanitizedMetadata(_ metadata: [String: Any], width: Int, height: Int) -> [String: Any] {
        var p = metadata
        let obsolete: [CFString] = [
            kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight, kCGImagePropertyDepth,
            kCGImagePropertyHasAlpha, kCGImagePropertyColorModel, kCGImagePropertyProfileName,
            kCGImagePropertyIsFloat, kCGImagePropertyIsIndexed, kCGImagePropertyFileSize,
            kCGImagePropertyPNGDictionary, kCGImagePropertyGIFDictionary,
            kCGImagePropertyPrimaryImage, kCGImagePropertyImageCount,
        ]
        for key in obsolete { p[key as String] = nil }

        // The orientation has been applied to the pixels.
        p[kCGImagePropertyOrientation as String] = 1
        if var tiff = p[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            p[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        if var exif = p[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            exif[kCGImagePropertyExifPixelXDimension as String] = width
            exif[kCGImagePropertyExifPixelYDimension as String] = height
            p[kCGImagePropertyExifDictionary as String] = exif
        }
        return p
    }
}
