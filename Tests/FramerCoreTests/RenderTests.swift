import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import FramerCore

@Suite struct RenderTests {
    private func framedStyle() -> FrameStyle {
        var s = FrameStyle()
        s.border.uniform = .px(40)
        s.border.color = SRGBColor(hex: "#F0EAD6")!
        s.frame.enabled = true
        s.frame.width = .px(6)
        s.frame.color = SRGBColor(hex: "#3B2A1A")!
        s.frame.relief = 0
        s.shadow.enabled = true
        s.shadow.offsetX = .px(3)
        s.shadow.offsetY = .px(4)
        s.shadow.blur = .px(6)
        s.shadow.opacity = 0.6
        return s
    }

    @Test(arguments: [false, true])
    func imagePixelsAreCopiedExactly(displayP3: Bool) throws {
        let cs = displayP3 ? TestImages.displayP3 : TestImages.sRGB
        let source = TestImages.pattern(width: 37, height: 23, colorSpace: cs)
        let layout = try FrameLayout(style: framedStyle(), imageWidth: 37, imageHeight: 23)
        let out = try FrameRenderer.render(source, layout: layout)

        #expect(out.width == layout.canvas.width && out.height == layout.canvas.height)
        #expect(out.colorSpace?.name as String? == cs.name as String?)
        let src = TestImages.pixels(source), dst = TestImages.pixels(out)
        let r = layout.imageRect
        for y in 0..<23 {
            for x in 0..<37 {
                #expect(dst[r.x + x, r.y + y] == src[x, y])
            }
        }
    }

    @Test func frameBorderAndShadowColors() throws {
        let style = framedStyle()
        let source = TestImages.pattern(width: 60, height: 40)
        let layout = try FrameLayout(style: style, imageWidth: 60, imageHeight: 40)
        let dst = TestImages.pixels(try FrameRenderer.render(source, layout: layout))
        let frame = RGB(style.frame.color), border = RGB(style.border.color)

        // The whole frame ring has the frame color (the shadow does not spill over).
        let b = layout.borderRect
        for y in 0..<layout.canvas.height {
            for x in 0..<layout.canvas.width where !(x >= b.x && x < b.maxX && y >= b.y && y < b.maxY) {
                #expect(dst[x, y] == frame)
            }
        }
        // Top-left corner of the border: far from the shadow (offset to the bottom right).
        #expect(dst[b.x + 1, b.y + 1] == border)
        #expect(dst[b.x + 20, b.y + 20] == border)
        // Just below and to the right of the image: the shadow darkens the border.
        let i = layout.imageRect
        let below = dst[i.x + i.width / 2, i.maxY + 2]
        let right = dst[i.maxX + 1, i.y + i.height / 2]
        #expect(below.luminance < border.luminance - 60)
        #expect(right.luminance < border.luminance - 30)
        // Further away, the shadow fades.
        #expect(dst[i.x + i.width / 2, i.maxY + 25].luminance > below.luminance)
    }

    @Test func shadowIgnoredWithoutBorder() throws {
        var style = framedStyle()
        style.border.uniform = .zero
        let source = TestImages.pattern(width: 20, height: 10)
        let layout = try FrameLayout(style: style, imageWidth: 20, imageHeight: 10)
        #expect(layout.shadow == nil)
        let out = try FrameRenderer.render(source, layout: layout)
        #expect(out.width == 32 && out.height == 22)
        let dst = TestImages.pixels(out), src = TestImages.pixels(source)
        #expect(dst[6, 6] == src[0, 0])
        #expect(dst[0, 0] == RGB(style.frame.color))
    }

    @Test func borderColorIsConvertedToImageColorSpace() throws {
        var style = TestImages.emptyStyle
        style.border.uniform = .px(4)
        style.border.color = SRGBColor(hex: "#FF0000")!
        let source = TestImages.pattern(width: 8, height: 8, colorSpace: TestImages.displayP3)
        let layout = try FrameLayout(style: style, imageWidth: 8, imageHeight: 8)
        let dst = TestImages.pixels(try FrameRenderer.render(source, layout: layout))
        // Pure sRGB red is less saturated than P3 red: about (234, 51, 35) in P3.
        let c = dst[0, 0]
        #expect(c.r > 225 && c.r < 240 && c.g > 40 && c.g < 65 && c.b > 25 && c.b < 50, "\(c)")
    }

    @Test func previewScaleShrinksOutput() throws {
        let layout = try FrameLayout(style: framedStyle(), imageWidth: 400, imageHeight: 300)
        let thumb = TestImages.pattern(width: 100, height: 75)
        let out = try FrameRenderer.render(thumb, layout: layout, scale: 0.25)
        #expect(out.width == Int((Double(layout.canvas.width) * 0.25).rounded()))
        #expect(out.height == Int((Double(layout.canvas.height) * 0.25).rounded()))
    }

    /// Each EXIF orientation is compared to its definition and to ImageIO's rendering.
    @Test(arguments: UInt32(1)...8)
    func appliesExifOrientation(raw: UInt32) throws {
        let orientation = CGImagePropertyOrientation(rawValue: raw)!
        let w = 7, h = 4
        let source = TestImages.pattern(width: w, height: h)
        let src = TestImages.pixels(source)

        let dir = try TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("o\(raw).tiff")
        TestImages.write(source, to: file, orientation: raw)

        let loaded = try ImageLoader.load(file)
        #expect(loaded.orientation == orientation)
        let layout = try FrameLayout(style: TestImages.emptyStyle, imageWidth: loaded.width, imageHeight: loaded.height)
        let out = TestImages.pixels(try FrameRenderer.render(loaded.image, orientation: loaded.orientation, layout: layout))

        let swaps = raw >= 5
        #expect(out.width == (swaps ? h : w) && out.height == (swaps ? w : h))

        // EXIF definition: displayed pixel (x, y) ← raw pixel.
        for y in 0..<out.height {
            for x in 0..<out.width {
                let (u, v): (Int, Int) = switch raw {
                case 1: (x, y)
                case 2: (w - 1 - x, y)
                case 3: (w - 1 - x, h - 1 - y)
                case 4: (x, h - 1 - y)
                case 5: (y, x)
                case 6: (y, h - 1 - x)
                case 7: (w - 1 - y, h - 1 - x)
                default: (w - 1 - y, x)
                }
                #expect(out[x, y] == src[u, v], "orientation \(raw) en (\(x), \(y))")
            }
        }

        // Apple reference: full-size thumbnail with the transform applied.
        let isrc = CGImageSourceCreateWithURL(file as CFURL, nil)!
        let reference = CGImageSourceCreateThumbnailAtIndex(isrc, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(w, h),
        ] as CFDictionary)!
        let ref = TestImages.pixels(reference)
        #expect(ref.width == out.width && ref.height == out.height)
        #expect(ref.data == out.data, "orientation \(raw) différente d'ImageIO")
    }
}

@Suite struct ReliefTests {
    private func render(_ style: FrameStyle, _ w: Int = 60, _ h: Int = 40) throws -> (Bitmap, FrameLayout, Bitmap) {
        let source = TestImages.pattern(width: w, height: h)
        let layout = try FrameLayout(style: style, imageWidth: w, imageHeight: h)
        return (TestImages.pixels(try FrameRenderer.render(source, layout: layout)), layout, TestImages.pixels(source))
    }

    @Test func frameSidesHaveFourShades() throws {
        var s = TestImages.emptyStyle
        s.border.uniform = .px(10)
        s.frame.enabled = true
        s.frame.width = .px(20)
        s.frame.color = SRGBColor(hex: "#806040")!
        s.frame.relief = 0.2
        let (dst, l, _) = try render(s)
        let midX = l.canvas.width / 2, midY = l.canvas.height / 2
        let top = dst[midX, 10], bottom = dst[midX, l.canvas.height - 10]
        let left = dst[10, midY], right = dst[l.canvas.width - 10, midY]
        // Light from above: top darkest, bottom lightest.
        #expect(top.luminance < left.luminance)
        #expect(left.luminance < right.luminance)
        #expect(right.luminance < bottom.luminance)
        // Top-left corner: above the diagonal = top, below = left.
        #expect(dst[15, 3] == top)
        #expect(dst[3, 15] == left)
        // On the diagonal: mix of both shades.
        let diag = dst[8, 8]
        #expect(diag.luminance > top.luminance && diag.luminance < left.luminance)
        // Bottom-right corner: right on the vertical side of the diagonal, bottom on the horizontal side.
        #expect(dst[l.canvas.width - 3, l.canvas.height - 15] == right)
        #expect(dst[l.canvas.width - 15, l.canvas.height - 3] == bottom)
        // The border is untouched.
        #expect(dst[l.borderRect.x + 2, l.borderRect.y + 2] == RGB(s.border.color))
    }

    @Test func zeroReliefIsFlat() throws {
        var s = TestImages.emptyStyle
        s.frame.enabled = true
        s.frame.width = .px(8)
        s.frame.color = SRGBColor(hex: "#806040")!
        s.frame.relief = 0
        let (dst, l, _) = try render(s)
        let expected = RGB(s.frame.color)
        for (x, y) in [(4, 4), (l.canvas.width / 2, 2), (2, l.canvas.height / 2), (l.canvas.width - 2, l.canvas.height - 2)] {
            #expect(dst[x, y] == expected)
        }
    }

    @Test func matBevelAndInnerShadow() throws {
        var s = TestImages.emptyStyle
        s.border.kind = .mat
        s.border.uniform = .px(30)
        s.border.color = SRGBColor(hex: "#E0E0E0")!
        s.border.bevel = .px(4)
        s.border.bevelRelief = 0.3
        s.shadow.enabled = true
        s.shadow.opacity = 0.8
        s.shadow.offsetX = .px(3)
        s.shadow.offsetY = .px(3)
        s.shadow.blur = .px(4)
        let (dst, l, src) = try render(s)
        let face = RGB(s.border.color), i = l.imageRect

        // Recessed bevel: top and left darker, bottom and right lighter than the face.
        #expect(dst[i.x + i.width / 2, i.y - 2].luminance < face.luminance)
        #expect(dst[i.x - 2, i.y + i.height / 2].luminance < face.luminance)
        #expect(dst[i.x + i.width / 2, i.maxY + 1].luminance > face.luminance)
        #expect(dst[i.maxX + 1, i.y + i.height / 2].luminance > face.luminance)
        // No shadow on the border beyond the bevel.
        #expect(dst[i.x + i.width / 2, i.maxY + 8] == face)
        #expect(dst[i.maxX + 8, i.y + i.height / 2] == face)

        // Shadow on the image along the top and left edges.
        let topEdge = dst[i.x + i.width / 2, i.y], topSrc = src[i.width / 2, 0]
        #expect(topEdge.luminance < topSrc.luminance - 30)
        let leftEdge = dst[i.x, i.y + i.height / 2], leftSrc = src[0, i.height / 2]
        #expect(leftEdge.luminance < leftSrc.luminance - 30)
        // Bottom and right sides: only the penumbra (window offset by 3 px, 4 px blur).
        let rightEdge = dst[i.maxX - 1, i.y + i.height / 2], rightSrc = src[i.width - 1, i.height / 2]
        #expect(rightSrc.luminance - rightEdge.luminance < leftSrc.luminance - leftEdge.luminance)
        // In the center, the image is untouched.
        for y in 20..<(i.height - 10) {
            for x in 20..<(i.width - 10) {
                #expect(dst[i.x + x, i.y + y] == src[x, y])
            }
        }
    }
}

@Suite struct ExportTests {
    @Test func writesJPEGAndPNGWithProfile() throws {
        let dir = try TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let image = TestImages.pattern(width: 64, height: 48, colorSpace: TestImages.displayP3)

        for format in ExportSettings.Format.allCases {
            var settings = ExportSettings()
            settings.format = format
            let url = dir.appendingPathComponent("out.\(format.fileExtension)")
            try ImageExporter.write(image, to: url, settings: settings)
            let reloaded = try ImageLoader.load(url)
            #expect(reloaded.width == 64 && reloaded.height == 48)
            #expect(reloaded.image.colorSpace?.name as String? == CGColorSpace.displayP3 as String)
            if format == .png {
                #expect(TestImages.pixels(reloaded.image).data == TestImages.pixels(image).data)
            }
        }
        // No temporary file is left behind.
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".tmp") }
        #expect(leftovers.isEmpty)
    }

    @Test func jpegQualityChangesFileSize() throws {
        let dir = try TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let image = TestImages.pattern(width: 256, height: 256)
        func size(_ q: Int) throws -> Int {
            var s = ExportSettings()
            s.jpegQuality = q
            let url = dir.appendingPathComponent("q\(q).jpg")
            try ImageExporter.write(image, to: url, settings: s)
            return try FileManager.default.attributesOfItem(atPath: url.path)[.size] as! Int
        }
        #expect(try size(20) < size(95))
    }

    @Test func pipelineAppliesOrientationAndResetsIt() throws {
        let dir = try TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let input = dir.appendingPathComponent("in.tiff")
        TestImages.write(TestImages.pattern(width: 30, height: 20), to: input, orientation: 6)

        var style = TestImages.emptyStyle
        style.border.uniform = .px(5)
        style.export.format = .png
        let output = dir.appendingPathComponent("out.png")
        let result = try FramePipeline.process(input: input, output: output, style: style)
        #expect(result.width == 30 && result.height == 40)

        let props = CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithURL(output as CFURL, nil)!, 0, nil) as! [String: Any]
        let orientation = (props[kCGImagePropertyOrientation as String] as? NSNumber)?.intValue ?? 1
        #expect(orientation == 1)
        #expect(props[kCGImagePropertyPixelWidth as String] as? Int == 30)
    }

    @Test func pipelineRefusesToOverwriteSource() throws {
        let dir = try TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let input = dir.appendingPathComponent("in.png")
        TestImages.write(TestImages.pattern(width: 4, height: 4), to: input, type: .png)
        #expect(throws: ExportError.self) {
            try FramePipeline.process(input: input, output: input, style: FrameStyle())
        }
    }

    @Test func previewLoaderReportsFullSize() throws {
        let dir = try TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let input = dir.appendingPathComponent("big.tiff")
        TestImages.write(TestImages.pattern(width: 400, height: 100), to: input, orientation: 8)
        let preview = try ImageLoader.loadPreview(input, maxPixelSize: 50)
        #expect(preview.fullWidth == 100 && preview.fullHeight == 400)
        #expect(max(preview.image.width, preview.image.height) == 50)
        #expect(preview.image.height > preview.image.width)
    }
}

/// Performance test, run only if ARTFRAMER_PERF=1 (preferably in release):
///   ARTFRAMER_PERF=1 swift test -c release -Xswiftc -enable-testing --filter Performance
@Suite(.enabled(if: ProcessInfo.processInfo.environment["ARTFRAMER_PERF"] == "1"))
struct PerformanceTests {
    @Test func renders100Megapixels() throws {
        let w = 12_000, h = 8_400
        let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: TestImages.sRGB,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        ctx.setFillColor(red: 0.2, green: 0.4, blue: 0.7, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let image = ctx.makeImage()!

        var style = FrameStyle()
        style.shadow.enabled = true
        style.shadow.blur = .percent(2)
        let layout = try FrameLayout(style: style, imageWidth: w, imageHeight: h)

        let clock = ContinuousClock()
        var out: CGImage?
        let renderTime = try clock.measure { out = try FrameRenderer.render(image, layout: layout) }

        let dir = try TestImages.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let jpegTime = try clock.measure {
            try ImageExporter.write(out!, to: dir.appendingPathComponent("perf.jpg"), settings: ExportSettings())
        }
        print("Rendu \(layout.canvas.width)×\(layout.canvas.height) : \(renderTime) ; export JPEG : \(jpegTime)")
        #expect(renderTime < .seconds(5))
    }
}
