import Foundation

/// Rectangle in whole pixels. Origin at the top left, y pointing down.
public struct PixelRect: Hashable, Sendable, CustomStringConvertible {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Int { x + width }
    public var maxY: Int { y + height }
    public var isEmpty: Bool { width <= 0 || height <= 0 }

    public func inset(top: Int, left: Int, bottom: Int, right: Int) -> PixelRect {
        PixelRect(x: x + left, y: y + top, width: width - left - right, height: height - top - bottom)
    }

    public func inset(by d: Int) -> PixelRect { inset(top: d, left: d, bottom: d, right: d) }

    public var description: String { "(\(x), \(y), \(width)×\(height))" }
}

/// Rectangle in real coordinates (for the shadow, positioned with sub-pixel precision).
/// Same coordinate system as `PixelRect`.
public struct ExactRect: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ r: PixelRect) {
        self.init(x: Double(r.x), y: Double(r.y), width: Double(r.width), height: Double(r.height))
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
}

/// Complete geometry of a framing, in output pixels.
///
/// Layers, from back to front:
///   1. frame    : ring between `canvas` and `borderRect`, 4 shades if `frameRelief` > 0
///   2. border   : `borderRect`
///   3. bevel    : ring between `bevelRect` and `imageRect` (mat only)
///   4. shadow   : on the border, under the image (flat border)
///   5. image    : `imageRect`, at 1:1 scale
///   6. shadow   : on the image, cast by the mat (`mat` border)
public struct FrameLayout: Hashable, Sendable {
    public struct Shadow: Hashable, Sendable {
        public enum Kind: Hashable, Sendable {
            /// Shadow of the image on the border: intensity = blurred `rect` rectangle.
            case onBorder
            /// Shadow of the mat on the image: intensity = 1 − blurred `rect` rectangle,
            /// `rect` being the mat window, offset and shrunk by `spread`.
            case onImage
        }

        public var kind: Kind
        /// Reference rectangle before blurring (see `Kind`).
        public var rect: ExactRect
        /// Blur radius in px.
        public var blur: Double
        public var color: SRGBColor
        public var opacity: Double
        /// Area where the shadow is visible (the border or the image).
        public var clip: PixelRect
    }

    /// Size of the source image.
    public let imageWidth: Int
    public let imageHeight: Int

    /// Final size of the produced image.
    public let canvas: PixelRect
    public let frameWidth: Int
    public let frameColor: SRGBColor
    public let borderRect: PixelRect
    public let borderColor: SRGBColor
    public let borderKind: BorderStyle.Kind
    /// Outer edge of the mat bevel (`nil` if no bevel). It surrounds `imageRect`
    /// and stays within the border: the image is never covered.
    public let bevelRect: PixelRect?
    public let bevelRelief: Double
    public let imageRect: PixelRect
    public let shadow: Shadow?
    public let frameRelief: Double

    public var hasFrame: Bool { frameWidth > 0 }
}

public struct LayoutError: Error, LocalizedError, Sendable {
    public let message: String
    public var errorDescription: String? { message }
}

extension FrameLayout {
    /// Maximum size of the produced image, per side (Core Image / ImageIO limit).
    public static let maxCanvasSide = 65_000

    /// Computes the geometry for a `width` × `height` px image.
    /// Margins are rounded to whole pixels so that edges stay sharp.
    public init(style: FrameStyle, imageWidth width: Int, imageHeight height: Int) throws {
        guard width > 0, height > 0 else {
            throw LayoutError(message: L10n.tr("Invalid image size: \(width)×\(height).", "Taille d'image invalide : \(width)×\(height)."))
        }
        let r = style.resolved(imageWidth: Double(width), imageHeight: Double(height))

        func round(_ v: Double) -> Int { Int(v.rounded()) }
        let top = round(r.border.top), left = round(r.border.left)
        let bottom = round(r.border.bottom), right = round(r.border.right)
        let f = round(r.frameWidth)

        let canvasW = width + left + right + 2 * f
        let canvasH = height + top + bottom + 2 * f
        guard canvasW <= Self.maxCanvasSide, canvasH <= Self.maxCanvasSide else {
            throw LayoutError(message:
                L10n.tr("Final image too large: \(canvasW)×\(canvasH) px (max \(Self.maxCanvasSide) px per side).",
                        "Image finale trop grande : \(canvasW)×\(canvasH) px (max \(Self.maxCanvasSide) px par côté)."))
        }

        let canvas = PixelRect(x: 0, y: 0, width: canvasW, height: canvasH)
        let borderRect = canvas.inset(by: f)
        let imageRect = borderRect.inset(top: top, left: left, bottom: bottom, right: right)

        let hasBorder = top + left + bottom + right > 0
        let isMat = r.borderKind == .mat && hasBorder

        var bevelRect: PixelRect?
        let b = round(r.bevel)
        if isMat, b > 0 {
            bevelRect = imageRect.inset(
                top: -min(b, top), left: -min(b, left), bottom: -min(b, bottom), right: -min(b, right))
        }

        var shadow: Shadow?
        if let s = r.shadow, hasBorder {
            let base = ExactRect(imageRect)
            // Flat border: the image (grown by spread) casts its shadow.
            // Mat: everything but the window (shrunk by spread) casts its shadow.
            let grow = isMat ? -s.spread : s.spread
            shadow = Shadow(
                kind: isMat ? .onImage : .onBorder,
                rect: ExactRect(
                    x: base.x + s.offsetX - grow,
                    y: base.y + s.offsetY - grow,
                    width: max(0, base.width + 2 * grow),
                    height: max(0, base.height + 2 * grow)
                ),
                blur: s.blur,
                color: s.color,
                opacity: s.opacity,
                clip: isMat ? imageRect : borderRect
            )
        }

        self.imageWidth = width
        self.imageHeight = height
        self.canvas = canvas
        self.frameWidth = f
        self.frameColor = r.frameColor
        self.borderRect = borderRect
        self.borderColor = r.borderColor
        self.borderKind = isMat ? .mat : .flat
        self.bevelRect = bevelRect
        self.bevelRelief = r.bevelRelief
        self.imageRect = imageRect
        self.shadow = shadow
        self.frameRelief = r.frameRelief
    }
}
