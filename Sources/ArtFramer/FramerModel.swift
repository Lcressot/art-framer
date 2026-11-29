import AppKit
import FramerCore
import Observation
import UniformTypeIdentifiers

/// App state: open image, settings, preview and export.
@MainActor
@Observable
final class FramerModel {
    /// Maximum size (longest side) of the preview image.
    nonisolated static let previewMaxPixelSize = 2560

    var style: FrameStyle {
        didSet {
            guard style != oldValue else { return }
            registerUndo(previous: oldValue)
            saveLastStyle()
            schedulePreview()
        }
    }

    /// Preview zoom, relative to fit (1 = whole image visible).
    var zoom = 1.0

    init() {
        style = Self.loadLastStyle() ?? FrameStyle()
        // ARTFRAMER_LANG=en|fr forces the language for this launch (not saved).
        let forced = ProcessInfo.processInfo.environment["ARTFRAMER_LANG"].flatMap(LanguageChoice.init(rawValue:))
        let saved = UserDefaults.standard.string(forKey: Self.languageKey).flatMap(LanguageChoice.init(rawValue:))
        let choice = forced ?? saved ?? .system
        languageChoice = choice
        language = choice.resolved
        L10n.language = language
    }

    // MARK: - Language

    /// Language chosen in the settings: the system's, or a forced one.
    enum LanguageChoice: String, CaseIterable {
        case system, en, fr

        var resolved: AppLanguage {
            switch self {
            case .system: Self.systemLanguage
            case .en: .en
            case .fr: .fr
            }
        }

        /// Language of the macOS settings, ignoring this app's own override.
        static var systemLanguage: AppLanguage {
            let global = CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication,
                                                kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
            for identifier in global ?? Locale.preferredLanguages {
                if identifier.hasPrefix("fr") { return .fr }
                if identifier.hasPrefix("en") { return .en }
            }
            return .en
        }
    }

    private static let languageKey = "language"

    var languageChoice: LanguageChoice {
        didSet {
            guard languageChoice != oldValue else { return }
            UserDefaults.standard.set(languageChoice.rawValue, forKey: Self.languageKey)
            // macOS menu items (Edit, Window…) follow this setting at the next launch.
            if languageChoice == .system {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.set([languageChoice.rawValue], forKey: "AppleLanguages")
            }
            language = languageChoice.resolved
            L10n.language = language
        }
    }

    /// Interface language in use (the views are rebuilt when it changes).
    private(set) var language: AppLanguage

    private(set) var sourceURL: URL?
    private(set) var source: PreviewImage?
    private(set) var preview: CGImage?
    private(set) var isLoading = false
    private(set) var isExporting = false
    var errorMessage: String?
    var statusMessage: String?

    private var renderInFlight = false
    private var renderPending = false

    /// Shortest side of the full-resolution image (base for % values).
    var shortSide: Double {
        source.map { Double(min($0.fullWidth, $0.fullHeight)) } ?? 1000
    }

    var layout: FrameLayout? {
        guard let source else { return nil }
        return try? FrameLayout(style: style, imageWidth: source.fullWidth, imageHeight: source.fullHeight)
    }

    var canExport: Bool { source != nil && !isExporting }

    // MARK: - Opening

    func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if let sourceURL { panel.directoryURL = sourceURL.deletingLastPathComponent() }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    /// Opens an image, or loads a preset if it is a JSON file.
    func open(_ url: URL) {
        if url.pathExtension.lowercased() == "json" {
            loadPreset(from: url)
            return
        }
        isLoading = true
        statusMessage = tr("Loading \(url.lastPathComponent)…", "Chargement de \(url.lastPathComponent)…")
        let maxSize = Self.previewMaxPixelSize
        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try ImageLoader.loadPreview(url, maxPixelSize: maxSize)
                }.value
                sourceURL = url
                source = loaded
                preview = nil
                zoom = 1
                statusMessage = nil
                schedulePreview()
            } catch {
                errorMessage = error.localizedDescription
                statusMessage = nil
            }
            isLoading = false
        }
    }

    // MARK: - Preview

    /// Re-renders the preview. One render at a time: changes made during a render
    /// are coalesced into a single following render.
    func schedulePreview() {
        guard let source else {
            preview = nil
            return
        }
        if renderInFlight {
            renderPending = true
            return
        }
        renderInFlight = true
        let style = style
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<CGImage, any Error> in
                Result {
                    let layout = try FrameLayout(style: style, imageWidth: source.fullWidth, imageHeight: source.fullHeight)
                    return try FrameRenderer.render(source.image, layout: layout, scale: source.scale)
                }
            }.value
            renderInFlight = false
            // Ignore a stale render if another image was opened in the meantime.
            if self.source?.image === source.image {
                switch result {
                case .success(let image): preview = image
                case .failure(let error): statusMessage = error.localizedDescription
                }
            }
            if renderPending {
                renderPending = false
                schedulePreview()
            }
        }
    }

    // MARK: - Export

    func chooseExportDestination() {
        guard let sourceURL, canExport else { return }
        let format = style.export.format
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format == .jpeg ? .jpeg : .png]
        panel.directoryURL = sourceURL.deletingLastPathComponent()
        panel.nameFieldStringValue = sourceURL.deletingPathExtension().lastPathComponent
            + L10n.defaultSuffix + "." + format.fileExtension
        guard panel.runModal() == .OK, let output = panel.url else { return }
        export(from: sourceURL, to: output)
    }

    private func export(from input: URL, to output: URL) {
        isExporting = true
        statusMessage = tr("Exporting \(output.lastPathComponent)…", "Export de \(output.lastPathComponent)…")
        let style = style
        Task {
            let start = ContinuousClock.now
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try FramePipeline.process(input: input, output: output, style: style)
                }.value
                let d = (ContinuousClock.now - start).components
                let seconds = Double(d.seconds) + Double(d.attoseconds) / 1e18
                let size = "\(result.width) × \(result.height) px", time = L10n.number(seconds) + " s"
                statusMessage = tr("Exported: \(output.lastPathComponent) — \(size) in \(time)",
                                   "Exporté : \(output.lastPathComponent) — \(size) en \(time)")
            } catch {
                errorMessage = error.localizedDescription
                statusMessage = nil
            }
            isExporting = false
        }
    }

    // MARK: - Presets

    func choosePresetToLoad() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadPreset(from: url)
    }

    func loadPreset(from url: URL) {
        do {
            setStyle(try FrameStyle.load(from: url), undoActionName: tr("Load Preset", "Chargement du préréglage"))
            statusMessage = tr("Preset loaded: \(url.lastPathComponent)", "Préréglage chargé : \(url.lastPathComponent)")
        } catch {
            errorMessage = tr("Preset \"\(url.lastPathComponent)\": \(error.localizedDescription)", "Préréglage « \(url.lastPathComponent) » : \(error.localizedDescription)")
        }
    }

    func choosePresetToSave() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "preset.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try style.save(to: url)
            statusMessage = tr("Preset saved: \(url.lastPathComponent)", "Préréglage enregistré : \(url.lastPathComponent)")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func apply(_ preset: BuiltInPreset) {
        setStyle(preset.style, undoActionName: tr("Preset \"\(preset.name)\"", "Préréglage « \(preset.name) »"))
        statusMessage = tr("Preset: \(preset.name)", "Préréglage : \(preset.name)")
    }

    func resetStyle() {
        setStyle(FrameStyle(), undoActionName: tr("Reset Settings", "Réinitialisation des réglages"))
    }

    // MARK: - Zoom

    func zoomIn() { zoom = min(ZoomableImageView.zoomRange.upperBound, zoom * 1.25) }
    func zoomOut() { zoom = max(ZoomableImageView.zoomRange.lowerBound, zoom / 1.25) }
    func zoomToFit() { zoom = 1 }

    // MARK: - Undo / Redo

    /// The window's undo manager (Edit > Undo / Redo menu).
    weak var undoManager: UndoManager?

    /// Changes close in time (dragging a slider, typing) form a single undo step.
    private static let undoCoalescingDelay: Duration = .milliseconds(800)
    private var lastUndoRegistration: ContinuousClock.Instant?
    private var isRestoringStyle = false
    private var pendingUndoActionName: String?

    /// "One-shot" change (preset, reset): always a separate undo step.
    private func setStyle(_ newStyle: FrameStyle, undoActionName: String) {
        lastUndoRegistration = nil
        pendingUndoActionName = undoActionName
        style = newStyle
        pendingUndoActionName = nil
        lastUndoRegistration = nil
    }

    private func registerUndo(previous: FrameStyle) {
        guard !isRestoringStyle, let undoManager else { return }
        let now = ContinuousClock.now
        if let last = lastUndoRegistration, now - last < Self.undoCoalescingDelay {
            lastUndoRegistration = now  // same step as the previous change
            return
        }
        lastUndoRegistration = now
        undoManager.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.restoreStyle(previous) }
        }
        undoManager.setActionName(pendingUndoActionName ?? tr("Change Settings", "Modification des réglages"))
    }

    /// Restores settings (undo / redo) and registers the inverse operation.
    private func restoreStyle(_ restored: FrameStyle) {
        let current = style
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.restoreStyle(current) }
        }
        isRestoringStyle = true
        style = restored
        isRestoringStyle = false
        lastUndoRegistration = nil
    }

    // MARK: - Remembering the last settings

    private static let lastStyleKey = "lastStyle"

    private static func loadLastStyle() -> FrameStyle? {
        guard let data = UserDefaults.standard.data(forKey: lastStyleKey) else { return nil }
        return try? FrameStyle.decode(from: data)
    }

    private func saveLastStyle() {
        if let data = try? style.encoded() {
            UserDefaults.standard.set(data, forKey: Self.lastStyleKey)
        }
    }
}
