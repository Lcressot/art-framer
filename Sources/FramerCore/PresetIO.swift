import Foundation

extension FrameStyle {
    /// Decodes a JSON preset and validates it.
    public static func decode(from data: Data) throws -> FrameStyle {
        let style = try JSONDecoder().decode(FrameStyle.self, from: data)
        try style.validate()
        return style
    }

    /// Loads a JSON preset from a file and validates it.
    public static func load(from url: URL) throws -> FrameStyle {
        try decode(from: Data(contentsOf: url))
    }

    /// Readable JSON (indented, sorted keys).
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public func save(to url: URL) throws {
        try encoded().write(to: url, options: .atomic)
    }
}
