import Foundation

/// Settings converted to pixels for an image of a given size.
public struct ResolvedStyle: Hashable, Sendable {
    public struct Insets: Hashable, Sendable {
        public var top: Double
        public var left: Double
        public var bottom: Double
        public var right: Double

        public var isZero: Bool { top == 0 && left == 0 && bottom == 0 && right == 0 }
    }

    public struct Shadow: Hashable, Sendable {
        public var color: SRGBColor
        public var opacity: Double
        public var offsetX: Double
        /// Vertical offset, positive downwards.
        public var offsetY: Double
        public var blur: Double
        public var spread: Double
    }

    public var border: Insets
    public var borderColor: SRGBColor
    public var borderKind: BorderStyle.Kind
    /// Bevel thickness in px (0 for a flat border).
    public var bevel: Double
    public var bevelRelief: Double
    /// `nil` if the shadow is disabled or there is no border.
    public var shadow: Shadow?
    /// Frame width in px (0 if disabled).
    public var frameWidth: Double
    public var frameColor: SRGBColor
    public var frameRelief: Double
}

extension FrameStyle {
    /// Converts all dimensions to pixels for a `width` × `height` image.
    public func resolved(imageWidth width: Double, imageHeight height: Double) -> ResolvedStyle {
        let shortSide = min(width, height)
        func px(_ l: Length) -> Double { max(0, l.pixels(shortSide: shortSide)) }

        let h: Double, v: Double
        switch border.mode {
        case .uniform:
            h = px(border.uniform)
            v = h
        case .separate:
            h = px(border.horizontal)
            v = px(border.vertical)
        }
        let insets = ResolvedStyle.Insets(top: v, left: h, bottom: v, right: h)

        var resolvedShadow: ResolvedStyle.Shadow?
        if shadow.enabled && !insets.isZero && shadow.opacity > 0 {
            resolvedShadow = ResolvedStyle.Shadow(
                color: shadow.color,
                opacity: min(1, shadow.opacity),
                offsetX: shadow.offsetX.pixels(shortSide: shortSide),
                offsetY: shadow.offsetY.pixels(shortSide: shortSide),
                blur: px(shadow.blur),
                spread: px(shadow.spread)
            )
        }

        return ResolvedStyle(
            border: insets,
            borderColor: border.color,
            borderKind: border.kind,
            bevel: border.kind == .mat && !insets.isZero ? px(border.bevel) : 0,
            bevelRelief: min(1, max(0, border.bevelRelief)),
            shadow: resolvedShadow,
            frameWidth: frame.enabled ? px(frame.width) : 0,
            frameColor: frame.color,
            frameRelief: min(1, max(0, frame.relief))
        )
    }
}
