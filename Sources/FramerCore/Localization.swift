import Foundation
import os

/// Interface language. English is the reference language; French is also available.
public enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case en
    case fr

    /// Language from the `ARTFRAMER_LANG` environment variable (`en` or `fr`) if set,
    /// otherwise the first supported language in the user's system preferences (English if none).
    public static var preferred: AppLanguage {
        if let forced = ProcessInfo.processInfo.environment["ARTFRAMER_LANG"].flatMap(AppLanguage.init(rawValue:)) {
            return forced
        }
        for identifier in Locale.preferredLanguages {
            if identifier.hasPrefix("fr") { return .fr }
            if identifier.hasPrefix("en") { return .en }
        }
        return .en
    }

    /// Language name, written in that language.
    public var displayName: String {
        switch self {
        case .en: "English"
        case .fr: "Français"
        }
    }

    public var locale: Locale { Locale(identifier: rawValue) }
}

/// Minimal localization: each user-facing string is written in both languages at its call site.
public enum L10n {
    private static let current = OSAllocatedUnfairLock(initialState: AppLanguage.preferred)

    /// Current language (thread-safe; read when a message is built).
    public static var language: AppLanguage {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }

    /// Returns the string for the current language.
    public static func tr(_ en: String, _ fr: String) -> String {
        language == .fr ? fr : en
    }

    /// Number formatted for the current language (e.g. "1.5" / "1,5").
    public static func number(_ value: Double, fractionDigits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)).locale(language.locale))
    }

    /// Default suffix of framed output files.
    public static var defaultSuffix: String { tr("_framed", "_encadre") }

    /// Every suffix used by default, in any language (to recognize already framed files).
    public static let knownSuffixes = ["_framed", "_encadre"]
}
