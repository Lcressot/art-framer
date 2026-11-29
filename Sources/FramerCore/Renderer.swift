import CoreGraphics
import Foundation
import ImageIO

public struct RenderError: Error, LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Composition of the framing.
///
/// Rendering is done directly into an 8-bit buffer (CPU, multi-core):
///   - frame and border: solid fills (only the visible rings);
///   - frame relief and mat bevel: 4 shades, mitered corners;
///   - shadow: analytic computation, limited to the area where it is visible;
///   - image: 1:1 copy through Core Graphics, with no resampling and no color
///     conversion (the output color space is the image's own).
/// The artwork's pixels are therefore copied unchanged.
public enum FrameRenderer {
    /// Produces the framed image.
    /// - Parameters:
    ///   - image: raw pixels of the source image.
    ///   - orientation: EXIF orientation to apply (`.up` if already oriented).
    ///   - layout: geometry computed for the *oriented* size of the full-resolution image.
    ///   - scale: output scale factor (1 for export, < 1 for a reduced preview).
    public static func render(
        _ image: CGImage,
        orientation: CGImagePropertyOrientation = .up,
        layout: FrameLayout,
        scale: Double = 1
    ) throws -> CGImage {
        guard scale.isFinite, scale > 0 else { throw RenderError(L10n.tr("Invalid render scale (\(scale)).", "Échelle de rendu invalide (\(scale)).")) }

        let geo = Geometry(layout: layout, scale: scale)
        let colorSpace = outputColorSpace(for: image)
        let imageHasAlpha = image.hasAlpha
        // The background is transparent only with neither border nor frame around a transparent image.
        let transparentCanvas = imageHasAlpha && geo.imageRect == geo.canvas
        let alphaInfo: CGImageAlphaInfo = transparentCanvas ? .premultipliedLast : .noneSkipLast

        let width = geo.canvas.width, height = geo.canvas.height
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | alphaInfo.rawValue
        ), let data = ctx.data else {
            throw RenderError(L10n.tr("Not enough memory for a \(width)×\(height) px image.", "Mémoire insuffisante pour une image de \(width)×\(height) px."))
        }
        let pixels = PixelBuffer(data: data, bytesPerRow: ctx.bytesPerRow, width: width, height: height)

        if transparentCanvas {
            ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        } else {
            let borderPixel = Pixel(layout.borderColor, in: colorSpace)
            if layout.hasFrame {
                let framePixel = Pixel(layout.frameColor, in: colorSpace)
                if layout.frameRelief > 0 {
                    // Light from above (top left), as for the drop shadow and the bevel:
                    // the frame faces slope towards the artwork, so the top and left ones
                    // are in shade, the bottom and right ones in the light.
                    let k = layout.frameRelief
                    pixels.fillMitered(outer: geo.canvas, inner: geo.borderRect, sides: SideColors(
                        top: framePixel.shaded(-k), left: framePixel.shaded(-k / 2),
                        right: framePixel.shaded(k / 2), bottom: framePixel.shaded(k)))
                } else {
                    pixels.fill(geo.canvas, excluding: geo.borderRect, with: framePixel.packed)
                }
            }
            // No need to fill under an opaque image: it will cover everything.
            pixels.fill(geo.borderRect, excluding: imageHasAlpha ? nil : geo.imageRect,
                        with: borderPixel.packed)

            if let bevel = geo.bevelRect, layout.bevelRelief > 0 {
                // Recessed bevel (cut-out window) lit from the top left:
                // the top and left faces are in shade, the bottom and right ones in the light.
                let k = layout.bevelRelief
                pixels.fillMitered(outer: bevel, inner: geo.imageRect, sides: SideColors(
                    top: borderPixel.shaded(-k), left: borderPixel.shaded(-k / 2),
                    right: borderPixel.shaded(k / 2), bottom: borderPixel.shaded(k)))
            }

            if let shadow = layout.shadow, shadow.kind == .onBorder {
                drawShadow(shadow, scale: scale, clip: geo.borderRect,
                           skip: imageHasAlpha ? nil : geo.imageRect,
                           base: borderPixel, colorSpace: colorSpace, into: pixels)
            }
        }

        drawImage(image, orientation: orientation, into: geo.imageRect, canvasHeight: height,
                  context: ctx, exact: scale == 1)

        if !transparentCanvas, let shadow = layout.shadow, shadow.kind == .onImage {
            drawInnerShadow(shadow, scale: scale, clip: geo.imageRect, colorSpace: colorSpace, into: pixels)
        }

        guard let output = ctx.makeImage() else { throw RenderError(L10n.tr("Failed to create the final image.", "Échec de la création de l'image finale.")) }
        return output
    }

    // MARK: - Color space

    /// Output space: the image's own if it is RGB (so the ICC profile is kept),
    /// otherwise sRGB (grayscale, CMYK, indexed, extended or linear spaces).
    static func outputColorSpace(for image: CGImage) -> CGColorSpace {
        if let cs = image.colorSpace, cs.model == .rgb, cs.numberOfComponents == 3,
           cs.supportsOutput, !CGColorSpaceUsesExtendedRange(cs) {
            return cs
        }
        return CGColorSpace(name: CGColorSpace.sRGB)!
    }

    // MARK: - Image

    private static func drawImage(
        _ image: CGImage, orientation: CGImagePropertyOrientation, into rect: PixelRect,
        canvasHeight: Int, context ctx: CGContext, exact: Bool
    ) {
        guard !rect.isEmpty else { return }
        let w = Double(image.width), h = Double(image.height)
        let oriented = orientation.swapsDimensions ? (w: h, h: w) : (w: w, h: h)
        ctx.saveGState()
        ctx.interpolationQuality = exact ? .none : .high
        ctx.setBlendMode(.normal)
        // Core Graphics coordinates: origin at the bottom left.
        ctx.translateBy(x: CGFloat(rect.x), y: CGFloat(canvasHeight - rect.maxY))
        ctx.scaleBy(x: CGFloat(Double(rect.width) / oriented.w), y: CGFloat(Double(rect.height) / oriented.h))
        ctx.concatenate(orientation.drawingTransform(rawWidth: w, rawHeight: h))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    // MARK: - Shadow

    private static func drawShadow(
        _ shadow: FrameLayout.Shadow, scale: Double, clip: PixelRect, skip: PixelRect?,
        base: Pixel, colorSpace: CGColorSpace, into pixels: PixelBuffer
    ) {
        guard shadow.opacity > 0, !clip.isEmpty else { return }
        let r = shadow.rect
        let sigma = shadow.blur * scale / 2
        let profileX = ShadowProfile.values(count: pixels.width, from: r.x * scale, to: r.maxX * scale, sigma: sigma)
        let profileY = ShadowProfile.values(count: pixels.height, from: r.y * scale, to: r.maxY * scale, sigma: sigma)

        let opacity = Float(shadow.opacity)
        let minAlpha: Float = 1 / 1024
        guard let xs = ShadowProfile.activeRange(profileX, within: clip.x..<clip.maxX, threshold: minAlpha / opacity),
              let ys = ShadowProfile.activeRange(profileY, within: clip.y..<clip.maxY, threshold: minAlpha / opacity)
        else { return }

        let shadowPixel = Pixel(shadow.color, in: colorSpace)
        let br = Float(base.r), bg = Float(base.g), bb = Float(base.b)
        let dr = Float(shadowPixel.r) - br, dg = Float(shadowPixel.g) - bg, db = Float(shadowPixel.b) - bb

        profileX.withUnsafeBufferPointer { px in
            parallelRows(ys) { y in
                let ay = opacity * profileY[y]
                if ay < minAlpha { return }
                let row = pixels.row(y)

                func span(_ lo: Int, _ hi: Int) {
                    guard lo < hi else { return }
                    for x in lo..<hi {
                        let a = ay * px[x]
                        if a < minAlpha { continue }
                        // Light dithering to avoid banding in 8-bit gradients.
                        let n = dither(x, y) + 0.5
                        let red = UInt32(min(255, max(0, br + dr * a + n)))
                        let green = UInt32(min(255, max(0, bg + dg * a + n)))
                        let blue = UInt32(min(255, max(0, bb + db * a + n)))
                        row[x] = red | green << 8 | blue << 16 | 0xFF00_0000
                    }
                }

                if let skip, y >= skip.y, y < skip.maxY {
                    span(xs.lowerBound, min(xs.upperBound, skip.x))
                    span(max(xs.lowerBound, skip.maxX), xs.upperBound)
                } else {
                    span(xs.lowerBound, xs.upperBound)
                }
            }
        }
    }

    /// Shadow of the mat on the image: intensity = opacity × (1 − blurred window).
    /// Only the bands along the image edges where the shadow is visible are computed.
    private static func drawInnerShadow(
        _ shadow: FrameLayout.Shadow, scale: Double, clip: PixelRect,
        colorSpace: CGColorSpace, into pixels: PixelBuffer
    ) {
        guard shadow.opacity > 0, !clip.isEmpty else { return }
        let r = shadow.rect
        let sigma = shadow.blur * scale / 2
        let profileX = ShadowProfile.values(count: pixels.width, from: r.x * scale, to: r.maxX * scale, sigma: sigma)
        let profileY = ShadowProfile.values(count: pixels.height, from: r.y * scale, to: r.maxY * scale, sigma: sigma)

        let opacity = Float(shadow.opacity)
        let minAlpha: Float = 1 / 1024
        let threshold = minAlpha / opacity

        // 1 − profile is "bowl"-shaped: the shadow area is limited to two side bands
        // (or the whole row if the window is narrower than the blur).
        var leftEnd = clip.x
        while leftEnd < clip.maxX, 1 - profileX[leftEnd] >= threshold { leftEnd += 1 }
        var rightStart = clip.maxX
        while rightStart > leftEnd, 1 - profileX[rightStart - 1] >= threshold { rightStart -= 1 }

        let shadowPixel = Pixel(shadow.color, in: colorSpace)
        let sr = Float(shadowPixel.r), sg = Float(shadowPixel.g), sb = Float(shadowPixel.b)

        profileX.withUnsafeBufferPointer { px in
            parallelRows(clip.y..<clip.maxY) { y in
                let qy = profileY[y]
                let row = pixels.row(y)

                func span(_ lo: Int, _ hi: Int) {
                    guard lo < hi else { return }
                    for x in lo..<hi {
                        let a = opacity * (1 - qy * px[x])
                        if a < minAlpha { continue }
                        let v = row[x]
                        let r0 = Float(v & 0xFF), g0 = Float((v >> 8) & 0xFF), b0 = Float((v >> 16) & 0xFF)
                        let n = dither(x, y) + 0.5
                        let red = UInt32(min(255, max(0, r0 + (sr - r0) * a + n)))
                        let green = UInt32(min(255, max(0, g0 + (sg - g0) * a + n)))
                        let blue = UInt32(min(255, max(0, b0 + (sb - b0) * a + n)))
                        row[x] = red | green << 8 | blue << 16 | (v & 0xFF00_0000)
                    }
                }

                if 1 - qy >= threshold {
                    span(clip.x, clip.maxX)
                } else {
                    span(clip.x, leftEnd)
                    span(rightStart, clip.maxX)
                }
            }
        }
    }

    /// Deterministic noise in [−0.5, 0.5).
    @inline(__always) private static func dither(_ x: Int, _ y: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 73_856_093 ^ y &* 19_349_663)
        h ^= h >> 13
        h = h &* 0x5BD1_E995
        h ^= h >> 15
        return Float(h & 0xFFFF) / 65536 - 0.5
    }
}

// MARK: - Geometry at output scale

struct Geometry: Equatable {
    let canvas: PixelRect
    let borderRect: PixelRect
    let bevelRect: PixelRect?
    let imageRect: PixelRect

    init(layout: FrameLayout, scale: Double) {
        guard scale != 1 else {
            canvas = layout.canvas
            borderRect = layout.borderRect
            bevelRect = layout.bevelRect
            imageRect = layout.imageRect
            return
        }
        let w = max(1, Int((Double(layout.canvas.width) * scale).rounded()))
        let h = max(1, Int((Double(layout.canvas.height) * scale).rounded()))
        func scaled(_ r: PixelRect) -> PixelRect {
            func s(_ v: Int, _ limit: Int) -> Int { min(limit, max(0, Int((Double(v) * scale).rounded()))) }
            let x0 = s(r.x, w), y0 = s(r.y, h), x1 = s(r.maxX, w), y1 = s(r.maxY, h)
            return PixelRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
        }
        canvas = PixelRect(x: 0, y: 0, width: w, height: h)
        borderRect = scaled(layout.borderRect)
        bevelRect = layout.bevelRect.map(scaled)
        imageRect = scaled(layout.imageRect)
    }
}

// MARK: - Direct pixel access

/// Color in the output space, 8 bits per component.
struct Pixel: Equatable {
    var r: UInt8, g: UInt8, b: UInt8

    init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// Converts an sRGB preset color into the output space.
    init(_ color: SRGBColor, in colorSpace: CGColorSpace) {
        if (colorSpace.name as String?) == (CGColorSpace.sRGB as String) {
            self.init(r: color.red, g: color.green, b: color.blue)
            return
        }
        let c = color.components
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let source = CGColor(colorSpace: srgb, components: [c.r, c.g, c.b, 1]),
              let converted = source.converted(to: colorSpace, intent: .relativeColorimetric, options: nil),
              let comps = converted.components, comps.count >= 3
        else {
            self.init(r: color.red, g: color.green, b: color.blue)
            return
        }
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(1, max(0, v)) * 255).rounded()) }
        self.init(r: byte(comps[0]), g: byte(comps[1]), b: byte(comps[2]))
    }

    /// 32-bit value for an RGBA buffer (bytes R, G, B, A in memory).
    var packed: UInt32 { UInt32(r) | UInt32(g) << 8 | UInt32(b) << 16 | 0xFF00_0000 }

    /// Shade: `k` > 0 lightens (mix with white), `k` < 0 darkens (mix with black).
    func shaded(_ k: Double) -> Pixel {
        func f(_ c: UInt8) -> UInt8 {
            let v = Double(c)
            let out = k >= 0 ? v + (255 - v) * k : v * (1 + k)
            return UInt8(min(255, max(0, out.rounded())))
        }
        return Pixel(r: f(r), g: f(g), b: f(b))
    }

    /// Mix `self` × w + `other` × (1 − w).
    func mixed(with other: Pixel, weight w: Float) -> Pixel {
        func f(_ a: UInt8, _ b: UInt8) -> UInt8 {
            UInt8(min(255, max(0, (Float(a) * w + Float(b) * (1 - w)).rounded())))
        }
        return Pixel(r: f(r, other.r), g: f(g, other.g), b: f(b, other.b))
    }
}

/// Colors of the 4 sides of a ring (frame or bevel).
struct SideColors {
    var top: Pixel
    var left: Pixel
    var right: Pixel
    var bottom: Pixel
}

/// 8-bit RGBA buffer; the first row in memory is the top of the image.
struct PixelBuffer: @unchecked Sendable {
    let base: UnsafeMutablePointer<UInt32>
    let stride: Int
    let width: Int
    let height: Int

    init(data: UnsafeMutableRawPointer, bytesPerRow: Int, width: Int, height: Int) {
        stride = bytesPerRow / 4
        base = data.bindMemory(to: UInt32.self, capacity: stride * height)
        self.width = width
        self.height = height
    }

    @inline(__always) func row(_ y: Int) -> UnsafeMutablePointer<UInt32> { base + y * stride }

    /// Fills `rect`, except `inner` if given.
    func fill(_ rect: PixelRect, excluding inner: PixelRect?, with value: UInt32) {
        guard !rect.isEmpty else { return }
        let inner = inner.flatMap { $0.isEmpty ? nil : $0 }
        parallelRows(rect.y..<rect.maxY) { y in
            let row = row(y)
            if let inner, y >= inner.y, y < inner.maxY {
                let leftEnd = min(inner.x, rect.maxX), rightStart = max(inner.maxX, rect.x)
                if leftEnd > rect.x { (row + rect.x).update(repeating: value, count: leftEnd - rect.x) }
                if rect.maxX > rightStart { (row + rightStart).update(repeating: value, count: rect.maxX - rightStart) }
            } else {
                (row + rect.x).update(repeating: value, count: rect.width)
            }
        }
    }
}

extension PixelBuffer {
    /// Fills the ring between `outer` and `inner` with one color per side. In each corner,
    /// the two sides meet along the diagonal joining the outer corner to the inner
    /// corner (miter cut), with an antialiased edge.
    func fillMitered(outer o: PixelRect, inner i: PixelRect, sides: SideColors) {
        guard !o.isEmpty else { return }
        let leftW = Float(i.x - o.x), rightW = Float(o.maxX - i.maxX)
        let topW = Float(i.y - o.y), bottomW = Float(o.maxY - i.maxY)
        let top = sides.top.packed, left = sides.left.packed
        let right = sides.right.packed, bottom = sides.bottom.packed

        /// Share of the horizontal side (top/bottom) for a corner pixel.
        /// u: distance to the outer vertical edge, v: distance to the outer horizontal edge,
        /// dx, dy: widths of the vertical and horizontal sides of this corner.
        @inline(__always) func horizontalWeight(_ u: Float, _ v: Float, _ dx: Float, _ dy: Float) -> Float {
            let d = (u * dy - v * dx) / (dx * dx + dy * dy).squareRoot()
            return min(1, max(0, 0.5 + d))
        }

        parallelRows(o.y..<o.maxY) { y in
            let row = row(y)
            let cy = Float(y) + 0.5
            let inTop = y < i.y, inBottom = y >= i.maxY
            guard inTop || inBottom else {
                if i.x > o.x { (row + o.x).update(repeating: left, count: i.x - o.x) }
                if o.maxX > i.maxX { (row + i.maxX).update(repeating: right, count: o.maxX - i.maxX) }
                return
            }
            let horizontal = inTop ? sides.top : sides.bottom
            let v = inTop ? cy - Float(o.y) : Float(o.maxY) - cy
            let dy = inTop ? topW : bottomW

            // Left corner.
            for x in o.x..<min(i.x, o.maxX) {
                let w = horizontalWeight(Float(x) + 0.5 - Float(o.x), v, leftW, dy)
                row[x] = horizontal.mixed(with: sides.left, weight: w).packed
            }
            // Middle part.
            let midStart = max(i.x, o.x), midEnd = min(i.maxX, o.maxX)
            if midEnd > midStart {
                (row + midStart).update(repeating: inTop ? top : bottom, count: midEnd - midStart)
            }
            // Right corner.
            for x in max(i.maxX, o.x)..<o.maxX {
                let w = horizontalWeight(Float(o.maxX) - Float(x) - 0.5, v, rightW, dy)
                row[x] = horizontal.mixed(with: sides.right, weight: w).packed
            }
        }
    }
}

/// Runs `body` for each row, spread over all cores.
func parallelRows(_ range: Range<Int>, _ body: (Int) -> Void) {
    let count = range.count
    guard count > 0 else { return }
    let chunk = max(32, count / (ProcessInfo.processInfo.activeProcessorCount * 4))
    let chunks = (count + chunk - 1) / chunk
    if chunks == 1 {
        range.forEach(body)
        return
    }
    // `body` only writes to distinct rows: parallel execution is safe.
    withoutActuallyEscaping(body) { body in
        let task = UncheckedSendable(body)
        DispatchQueue.concurrentPerform(iterations: chunks) { i in
            let start = range.lowerBound + i * chunk
            for y in start..<min(start + chunk, range.upperBound) { task.value(y) }
        }
    }
}

private struct UncheckedSendable<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

// MARK: - EXIF orientation

extension CGImagePropertyOrientation {
    /// True for the orientations that swap width and height (5 to 8).
    public var swapsDimensions: Bool {
        switch self {
        case .leftMirrored, .right, .rightMirrored, .left: true
        default: false
        }
    }

    /// Transform (Core Graphics coordinates, y up) that maps the raw image
    /// drawn in (0, 0, w, h) to the oriented image in (0, 0, W, H).
    ///
    /// Derivation, in top-left coordinates, raw (u, v) → oriented (X, Y):
    ///   1 up            X = u,      Y = v
    ///   2 upMirrored    X = w − u,  Y = v
    ///   3 down          X = w − u,  Y = h − v
    ///   4 downMirrored  X = u,      Y = h − v
    ///   5 leftMirrored  X = v,      Y = u
    ///   6 right         X = h − v,  Y = u
    ///   7 rightMirrored X = h − v,  Y = w − u
    ///   8 left          X = v,      Y = w − u
    /// then conversion to y-up coordinates (v' = h − v, Y' = H − Y).
    func drawingTransform(rawWidth w: Double, rawHeight h: Double) -> CGAffineTransform {
        // X = α·u + β·v + e ; Y = γ·u + δ·v + f
        let (alpha, beta, e, gamma, delta, f): (Double, Double, Double, Double, Double, Double) =
            switch self {
            case .up: (1, 0, 0, 0, 1, 0)
            case .upMirrored: (-1, 0, w, 0, 1, 0)
            case .down: (-1, 0, w, 0, -1, h)
            case .downMirrored: (1, 0, 0, 0, -1, h)
            case .leftMirrored: (0, 1, 0, 1, 0, 0)
            case .right: (0, -1, h, 1, 0, 0)
            case .rightMirrored: (0, -1, h, -1, 0, w)
            case .left: (0, 1, 0, -1, 0, w)
            @unknown default: (1, 0, 0, 0, 1, 0)
            }
        let orientedHeight = swapsDimensions ? w : h
        return CGAffineTransform(
            a: alpha, b: -gamma,
            c: -beta, d: delta,
            tx: beta * h + e, ty: orientedHeight - delta * h - f
        )
    }
}

extension CGImage {
    var hasAlpha: Bool {
        switch alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: false
        default: true
        }
    }
}
