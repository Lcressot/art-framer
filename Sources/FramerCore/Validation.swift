import Foundation

/// Problem found in a preset.
public struct StyleIssue: Hashable, Sendable, CustomStringConvertible {
    /// Path of the setting concerned, e.g. "border.uniform".
    public let path: String
    public let message: String

    public var description: String { L10n.tr("\(path): \(message)", "\(path) : \(message)") }
}

public struct StyleValidationError: Error, LocalizedError, Sendable {
    public let issues: [StyleIssue]

    public var errorDescription: String? {
        L10n.tr("Invalid preset:\n", "Préréglage invalide :\n") + issues.map { "  - \($0)" }.joined(separator: "\n")
    }
}

extension FrameStyle {
    /// Lists the inconsistent settings (empty if everything is correct).
    public func validationIssues() -> [StyleIssue] {
        var issues: [StyleIssue] = []

        func check(_ length: Length, _ path: String, allowNegative: Bool = false) {
            if !length.value.isFinite {
                issues.append(StyleIssue(path: path, message: L10n.tr("non-finite value", "valeur non finie")))
            } else if !allowNegative && length.value < 0 {
                issues.append(StyleIssue(path: path, message: L10n.tr("must be zero or positive (\(length.value))", "doit être positive ou nulle (\(length.value))")))
            }
        }

        if version < 1 || version > FrameStyle.currentVersion {
            issues.append(StyleIssue(
                path: "version",
                message: L10n.tr("version \(version) not supported (max \(FrameStyle.currentVersion))", "version \(version) non prise en charge (max \(FrameStyle.currentVersion))")
            ))
        }

        check(border.uniform, "border.uniform")
        check(border.horizontal, "border.horizontal")
        check(border.vertical, "border.vertical")

        if !(0...1).contains(shadow.opacity) {
            issues.append(StyleIssue(path: "shadow.opacity", message: L10n.tr("must be between 0 and 1 (\(shadow.opacity))", "doit être entre 0 et 1 (\(shadow.opacity))")))
        }
        check(shadow.offsetX, "shadow.offsetX", allowNegative: true)
        check(shadow.offsetY, "shadow.offsetY", allowNegative: true)
        check(shadow.blur, "shadow.blur")
        check(shadow.spread, "shadow.spread")

        check(border.bevel, "border.bevel")
        if !(0...1).contains(border.bevelRelief) {
            issues.append(StyleIssue(path: "border.bevelRelief", message: L10n.tr("must be between 0 and 1 (\(border.bevelRelief))", "doit être entre 0 et 1 (\(border.bevelRelief))")))
        }

        check(frame.width, "frame.width")
        if !(0...1).contains(frame.relief) {
            issues.append(StyleIssue(path: "frame.relief", message: L10n.tr("must be between 0 and 1 (\(frame.relief))", "doit être entre 0 et 1 (\(frame.relief))")))
        }

        if !(0...100).contains(export.jpegQuality) {
            issues.append(StyleIssue(path: "export.jpegQuality", message: L10n.tr("must be between 0 and 100 (\(export.jpegQuality))", "doit être entre 0 et 100 (\(export.jpegQuality))")))
        }

        return issues
    }

    public func validate() throws {
        let issues = validationIssues()
        if !issues.isEmpty { throw StyleValidationError(issues: issues) }
    }
}
