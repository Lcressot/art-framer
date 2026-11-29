import Foundation

// MARK: - Settings

/// Border around the image.
public struct BorderStyle: Hashable, Sendable {
    public enum Mode: String, Codable, Sendable, CaseIterable {
        /// Same width on all four sides (`uniform`).
        case uniform
        /// `horizontal` for left and right, `vertical` for top and bottom.
        case separate
    }

    /// How the border is placed relative to the image.
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Flat border UNDER the image: the image casts its shadow onto the border.
        case flat
        /// Mat OVER the image: recessed bevel around the window,
        /// the mat casts its shadow onto the image.
        case mat
    }

    public var kind: Kind = .flat
    public var color: SRGBColor = .white
    public var mode: Mode = .uniform
    public var uniform: Length = .percent(10)
    public var horizontal: Length = .percent(10)
    public var vertical: Length = .percent(10)
    /// Thickness of the mat bevel (`mat` kind), taken from the border.
    public var bevel: Length = .percent(0.5)
    /// Contrast of the bevel shades, 0…1 (0 = invisible bevel).
    public var bevelRelief = 0.2

    public init() {}

    /// True if the border is zero on all four sides (the shadow is then disabled).
    public var isZero: Bool {
        switch mode {
        case .uniform: uniform.value <= 0
        case .separate: horizontal.value <= 0 && vertical.value <= 0
        }
    }
}

/// Drop shadow: of the image onto the border (flat border),
/// or of the mat onto the image (`mat` border).
public struct ShadowStyle: Hashable, Sendable {
    public var enabled = false
    public var color: SRGBColor = .black
    /// Opacity 0…1.
    public var opacity = 0.5
    public var offsetX: Length = .percent(0.5)
    public var offsetY: Length = .percent(0.5)
    /// Blur radius (like CSS "blur": Gaussian standard deviation = blur / 2).
    public var blur: Length = .percent(1)
    /// Growth of the shadow before blurring.
    public var spread: Length = .zero

    public init() {}
}

/// Frame (moulding) around the border.
public struct FrameSettings: Hashable, Sendable {
    public var enabled = false
    public var color: SRGBColor = .black
    public var width: Length = .percent(3)
    /// Relief, 0…1: difference between the shades of the 4 sides (light from the top left:
    /// top darkest, then left, right, bottom lightest; sides separated by
    /// diagonals in the corners). 0 = flat frame.
    public var relief = 0.12

    public init() {}
}

/// Export settings.
public struct ExportSettings: Hashable, Sendable {
    public enum Format: String, Codable, Sendable, CaseIterable {
        case jpeg
        case png

        public var fileExtension: String {
            switch self {
            case .jpeg: "jpg"
            case .png: "png"
            }
        }
    }

    public var format: Format = .jpeg
    /// JPEG quality 0…100 (ignored for PNG).
    public var jpegQuality = 92

    public init() {}
}

/// All the settings of a framing: this is the content of a JSON preset.
public struct FrameStyle: Hashable, Sendable {
    /// Version 2: frame disabled by default, mat border and relief added.
    public static let currentVersion = 2

    public var version = FrameStyle.currentVersion
    public var border = BorderStyle()
    public var shadow = ShadowStyle()
    public var frame = FrameSettings()
    public var export = ExportSettings()

    public init() {}
}

// MARK: - Codable (missing keys take their default value)

extension KeyedDecodingContainer {
    fileprivate func decode<T: Decodable>(_ key: Key, default value: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? value
    }
}

extension BorderStyle: Codable {
    enum CodingKeys: String, CodingKey { case kind, color, mode, uniform, horizontal, vertical, bevel, bevelRelief }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BorderStyle()
        kind = try c.decode(.kind, default: d.kind)
        bevel = try c.decode(.bevel, default: d.bevel)
        bevelRelief = try c.decode(.bevelRelief, default: d.bevelRelief)
        color = try c.decode(.color, default: d.color)
        mode = try c.decode(.mode, default: d.mode)
        uniform = try c.decode(.uniform, default: d.uniform)
        horizontal = try c.decode(.horizontal, default: d.horizontal)
        vertical = try c.decode(.vertical, default: d.vertical)
    }
}

extension ShadowStyle: Codable {
    enum CodingKeys: String, CodingKey { case enabled, color, opacity, offsetX, offsetY, blur, spread }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ShadowStyle()
        enabled = try c.decode(.enabled, default: d.enabled)
        color = try c.decode(.color, default: d.color)
        opacity = try c.decode(.opacity, default: d.opacity)
        offsetX = try c.decode(.offsetX, default: d.offsetX)
        offsetY = try c.decode(.offsetY, default: d.offsetY)
        blur = try c.decode(.blur, default: d.blur)
        spread = try c.decode(.spread, default: d.spread)
    }
}

extension FrameSettings: Codable {
    enum CodingKeys: String, CodingKey { case enabled, color, width, relief }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FrameSettings()
        enabled = try c.decode(.enabled, default: d.enabled)
        relief = try c.decode(.relief, default: d.relief)
        color = try c.decode(.color, default: d.color)
        width = try c.decode(.width, default: d.width)
    }
}

extension ExportSettings: Codable {
    enum CodingKeys: String, CodingKey { case format, jpegQuality }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ExportSettings()
        format = try c.decode(.format, default: d.format)
        jpegQuality = try c.decode(.jpegQuality, default: d.jpegQuality)
    }
}

extension FrameStyle: Codable {
    enum CodingKeys: String, CodingKey { case version, border, shadow, frame, export }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FrameStyle()
        version = try c.decode(.version, default: d.version)
        border = try c.decode(.border, default: d.border)
        shadow = try c.decode(.shadow, default: d.shadow)
        frame = try c.decode(.frame, default: d.frame)
        export = try c.decode(.export, default: d.export)

        // Version 1: the frame was enabled by default and flat.
        if version < 2 {
            let f = try? c.nestedContainer(keyedBy: FrameSettings.CodingKeys.self, forKey: .frame)
            if f?.contains(.enabled) != true { frame.enabled = true }
            if f?.contains(.relief) != true { frame.relief = 0 }
        }
    }
}
