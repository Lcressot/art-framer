import Foundation

/// 8-bit sRGB color, serialized in JSON as "#RRGGBB".
public struct SRGBColor: Hashable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let white = SRGBColor(red: 255, green: 255, blue: 255)
    public static let black = SRGBColor(red: 0, green: 0, blue: 0)

    /// Accepts "#RRGGBB" or "RRGGBB" (case-insensitive).
    public init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: UInt8((v >> 16) & 0xFF), green: UInt8((v >> 8) & 0xFF), blue: UInt8(v & 0xFF))
    }

    public var hex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    /// Normalized components 0…1.
    public var components: (r: Double, g: Double, b: Double) {
        (Double(red) / 255, Double(green) / 255, Double(blue) / 255)
    }
}

extension SRGBColor: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let color = SRGBColor(hex: string) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: L10n.tr("Invalid color \"\(string)\" (expected format: #RRGGBB).", "Couleur invalide « \(string) » (format attendu : #RRGGBB).")
            )
        }
        self = color
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(hex)
    }
}
