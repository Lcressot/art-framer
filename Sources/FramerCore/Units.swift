import Foundation

/// Unit of a settings dimension.
public enum LengthUnit: String, Codable, Sendable, CaseIterable {
    /// Pixels of the source image.
    case px
    /// Percentage of the shortest side of the source image.
    case percent
}

/// A dimension expressed in pixels or in % of the image's short side.
public struct Length: Codable, Hashable, Sendable {
    public var value: Double
    public var unit: LengthUnit

    public init(_ value: Double, _ unit: LengthUnit = .px) {
        self.value = value
        self.unit = unit
    }

    public static func px(_ value: Double) -> Length { Length(value, .px) }
    public static func percent(_ value: Double) -> Length { Length(value, .percent) }
    public static let zero = Length(0, .px)

    /// Value in pixels for an image whose shortest side is `shortSide` px.
    public func pixels(shortSide: Double) -> Double {
        switch unit {
        case .px: value
        case .percent: value * shortSide / 100
        }
    }
}
