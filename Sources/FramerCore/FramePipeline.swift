import CoreGraphics
import Foundation

/// Result of processing one image.
public struct ProcessResult: Sendable {
    public let output: URL
    public let width: Int
    public let height: Int
}

/// Full pipeline: loading → layout → rendering → export.
/// Used as is by the command line and by the app's export.
public enum FramePipeline {
    public static func process(
        input: URL, output: URL, style: FrameStyle, export: ExportSettings? = nil
    ) throws -> ProcessResult {
        try style.validate()
        guard input.standardizedFileURL.resolvingSymlinksInPath()
            != output.standardizedFileURL.resolvingSymlinksInPath() else {
            throw ExportError(message: L10n.tr("The output cannot replace the source image (\(input.lastPathComponent)).", "La sortie ne peut pas remplacer l'image source (\(input.lastPathComponent))."))
        }
        return try autoreleasepool {
            let source = try ImageLoader.load(input)
            let layout = try FrameLayout(style: style, imageWidth: source.width, imageHeight: source.height)
            let rendered = try FrameRenderer.render(source.image, orientation: source.orientation, layout: layout)
            try ImageExporter.write(rendered, to: output, settings: export ?? style.export, metadata: source.metadata)
            return ProcessResult(output: output, width: rendered.width, height: rendered.height)
        }
    }
}
