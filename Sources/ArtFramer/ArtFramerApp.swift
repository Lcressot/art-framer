import AppKit
import FramerCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = FramerModel()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Dictation and "Emoji & Symbols": added by macOS to the Edit menu unless disabled.
        UserDefaults.standard.register(defaults: [
            "NSDisabledDictationMenuItem": true,
            "NSDisabledCharacterPaletteMenuItem": true,
        ])
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MenuCleaner.install()

        // When launched from the bare executable (swift run), the app must explicitly declare
        // itself a "regular" app to get a window in the foreground.
        if Bundle.main.bundleIdentifier == nil {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            // `ArtFramer image.jpg [preset.json]`: opens the files passed as arguments.
            for path in CommandLine.arguments.dropFirst() where !path.hasPrefix("-") {
                model.open(URL(fileURLWithPath: path))
            }
        }
        DevTools.runIfRequested()
    }

    /// Files opened from the Finder ("Open With", drop on the Dock icon).
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { model.open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct ArtFramerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        let model = appDelegate.model
        // Reading the language here rebuilds the menus when it changes.
        let language = model.language
        Window("Art Framer", id: "main") {
            ContentView()
                .environment(model)
                .environment(\.locale, language.locale)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(tr("Open Image…", "Ouvrir une image…")) { model.chooseImage() }
                    .keyboardShortcut("o")
                Button(tr("Export…", "Exporter…")) { model.chooseExportDestination() }
                    .keyboardShortcut("e")
                    .disabled(!model.canExport)
            }
            // View menu: only the preview zoom.
            CommandGroup(replacing: .toolbar) {
                Button(tr("Zoom In", "Zoom avant")) { model.zoomIn() }
                    .keyboardShortcut("+")
                Button(tr("Zoom Out", "Zoom arrière")) { model.zoomOut() }
                    .keyboardShortcut("-")
                Button(tr("Fit to Window", "Ajuster à la fenêtre")) { model.zoomToFit() }
                    .keyboardShortcut("0")
            }
            CommandGroup(replacing: .sidebar) {}
            CommandGroup(replacing: .textEditing) {}
            CommandGroup(replacing: .textFormatting) {}
            CommandGroup(replacing: .windowArrangement) {}
            CommandGroup(replacing: .windowList) {}
            CommandGroup(replacing: .help) {}
            CommandMenu(tr("Presets", "Préréglages")) {
                ForEach(BuiltInPresets.all) { preset in
                    Button(preset.name) { model.apply(preset) }
                }
                Divider()
                Button(tr("Load Preset…", "Charger un préréglage…")) { model.choosePresetToLoad() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                Button(tr("Save Preset…", "Enregistrer le préréglage…")) { model.choosePresetToSave() }
                    .keyboardShortcut("s")
                Divider()
                Button(tr("Reset Settings", "Réinitialiser les réglages")) { model.resetStyle() }
            }
        }

        Settings {
            AppSettingsView()
                .environment(model)
                .environment(\.locale, language.locale)
        }
    }
}
