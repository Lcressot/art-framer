import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import FramerCore

enum TestImages {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    static let displayP3 = CGColorSpace(name: CGColorSpace.displayP3)!

    /// Opaque 8-bit image whose pixels are given by `pixel(x, y)` (origin at the top left).
    static func make(
        width: Int, height: Int, colorSpace: CGColorSpace = sRGB,
        pixel: (Int, Int) -> (UInt8, UInt8, UInt8)
    ) -> CGImage {
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        let bytes = ctx.data!.assumingMemoryBound(to: UInt8.self)
        for y in 0..<height {
            for x in 0..<width {
                let (r, g, b) = pixel(x, y)
                let o = y * ctx.bytesPerRow + x * 4
                bytes[o] = r; bytes[o + 1] = g; bytes[o + 2] = b; bytes[o + 3] = 255
            }
        }
        return ctx.makeImage()!
    }

    /// Pattern where every pixel is different.
    static func pattern(width: Int, height: Int, colorSpace: CGColorSpace = sRGB) -> CGImage {
        make(width: width, height: height, colorSpace: colorSpace) { x, y in
            (UInt8((x * 37 + y * 11) & 0xFF), UInt8((x * 5 + y * 53) & 0xFF), UInt8((x * y + 17) & 0xFF))
        }
    }

    /// Reads the (R, G, B) pixels of an image in its own color space.
    static func pixels(_ image: CGImage) -> Bitmap {
        let cs = image.colorSpace ?? sRGB
        let ctx = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = ctx.data!.assumingMemoryBound(to: UInt8.self)
        var data = [RGB](repeating: RGB(0, 0, 0), count: image.width * image.height)
        for y in 0..<image.height {
            for x in 0..<image.width {
                let o = y * ctx.bytesPerRow + x * 4
                data[y * image.width + x] = RGB(bytes[o], bytes[o + 1], bytes[o + 2])
            }
        }
        return Bitmap(width: image.width, height: image.height, data: data)
    }

    static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("artframer-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Writes an image (lossless TIFF, or another type) with a given EXIF orientation.
    static func write(_ image: CGImage, to url: URL, type: UTType = .tiff, orientation: UInt32 = 1) {
        let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        precondition(CGImageDestinationFinalize(dest))
    }

    /// Style with no border, shadow or frame.
    static var emptyStyle: FrameStyle {
        var s = FrameStyle()
        s.border.uniform = .zero
        s.frame.enabled = false
        s.shadow.enabled = false
        return s
    }
}

struct RGB: Equatable, CustomStringConvertible {
    var r: UInt8, g: UInt8, b: UInt8
    init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { self.r = r; self.g = g; self.b = b }
    init(_ c: SRGBColor) { self.init(c.red, c.green, c.blue) }
    var luminance: Int { Int(r) + Int(g) + Int(b) }
    var description: String { "(\(r), \(g), \(b))" }
}

struct Bitmap {
    let width: Int
    let height: Int
    let data: [RGB]
    subscript(x: Int, y: Int) -> RGB { data[y * width + x] }
}
