import FramerCore
import SwiftUI

/// Settings window (app menu > Settings…, ⌘,): interface language.
struct AppSettingsView: View {
    @Environment(FramerModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Picker(tr("Language", "Langue"), selection: $model.languageChoice) {
                let system = FramerModel.LanguageChoice.systemLanguage.displayName
                Text(tr("System (\(system))", "Système (\(system))")).tag(FramerModel.LanguageChoice.system)
                Text(AppLanguage.en.displayName).tag(FramerModel.LanguageChoice.en)
                Text(AppLanguage.fr.displayName).tag(FramerModel.LanguageChoice.fr)
            }
            .pickerStyle(.radioGroup)
            Text(tr("macOS menu items (Edit, Window…) switch language at the next launch.",
                    "Les éléments de menu de macOS (Édition, Fenêtre…) changent de langue au prochain lancement."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 420)
        .tint(.appAccent)
    }
}
