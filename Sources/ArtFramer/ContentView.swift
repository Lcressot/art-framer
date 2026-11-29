import FramerCore
import SwiftUI

struct ContentView: View {
    @Environment(FramerModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let _ = model.language  // re-render when the interface language changes
        HSplitView {
            SettingsPanel()
                .frame(minWidth: 300, idealWidth: 340, maxWidth: 440)
            PreviewPane()
                .frame(minWidth: 480)
        }
        .frame(minWidth: 900, minHeight: 620)
        .tint(.appAccent)
        .onAppear { model.undoManager = undoManager }
        .onChange(of: undoManager) { _, newValue in model.undoManager = newValue }
        .navigationTitle(model.sourceURL?.lastPathComponent ?? "Art Framer")
        .toolbar {
            ToolbarItemGroup {
                Menu {
                    ForEach(BuiltInPresets.all) { preset in
                        Button(preset.name) { model.apply(preset) }
                    }
                    Divider()
                    Button(tr("Load Preset…", "Charger un préréglage…")) { model.choosePresetToLoad() }
                    Button(tr("Save Preset…", "Enregistrer le préréglage…")) { model.choosePresetToSave() }
                } label: {
                    Label(tr("Presets", "Préréglages"), systemImage: "square.stack")
                }
                .help(tr("Framing presets", "Préréglages d'encadrement"))
                Button {
                    model.chooseImage()
                } label: {
                    Label(tr("Open", "Ouvrir"), systemImage: "photo")
                }
                .help(tr("Open an image (⌘O)", "Ouvrir une image (⌘O)"))
                Button {
                    model.chooseExportDestination()
                } label: {
                    Label(tr("Export", "Exporter"), systemImage: "square.and.arrow.up")
                }
                .help(tr("Export at full resolution (⌘E)", "Exporter en pleine résolution (⌘E)"))
                .disabled(!model.canExport)
            }
        }
        .alert(
            tr("Error", "Erreur"),
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
