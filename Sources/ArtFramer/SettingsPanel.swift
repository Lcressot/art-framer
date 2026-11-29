import FramerCore
import SwiftUI

struct SettingsPanel: View {
    @Environment(FramerModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let _ = model.language  // re-render when the interface language changes
        let shortSide = model.shortSide
        let noBorder = model.style.border.isZero

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                section(tr("Border", "Bordure")) {
                    Picker(tr("Kind", "Type"), selection: $model.style.border.kind) {
                        Text(tr("Flat", "Plate")).tag(BorderStyle.Kind.flat)
                        Text(tr("Mat", "Passe-partout")).tag(BorderStyle.Kind.mat)
                    }
                    .pickerStyle(.segmented)
                    Text(model.style.border.kind == .flat
                         ? tr("Under the image: the image casts its shadow onto the border.",
                              "Sous l'image : l'image projette son ombre sur la bordure.")
                         : tr("Over the image: recessed bevel, the mat casts its shadow onto the image.",
                              "Sur l'image : biseau en creux, le passe-partout projette son ombre sur l'image."))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ColorRow(title: tr("Color", "Couleur"), value: $model.style.border.color)
                    Picker(tr("Width", "Largeur"), selection: $model.style.border.mode) {
                        Text(tr("Uniform", "Uniforme")).tag(BorderStyle.Mode.uniform)
                        Text(tr("Separate", "Séparée")).tag(BorderStyle.Mode.separate)
                    }
                    .pickerStyle(.segmented)
                    if model.style.border.mode == .uniform {
                        LengthControl(title: tr("All sides", "Tous les côtés"), length: $model.style.border.uniform,
                                      percentRange: 0...40, shortSide: shortSide)
                    } else {
                        LengthControl(title: tr("Left / right", "Gauche / droite"), length: $model.style.border.horizontal,
                                      percentRange: 0...40, shortSide: shortSide)
                        LengthControl(title: tr("Top / bottom", "Haut / bas"), length: $model.style.border.vertical,
                                      percentRange: 0...40, shortSide: shortSide)
                    }
                    if model.style.border.kind == .mat {
                        LengthControl(title: tr("Bevel", "Biseau"), length: $model.style.border.bevel,
                                      percentRange: 0...2, shortSide: shortSide)
                        ValueSlider(title: tr("Bevel relief", "Relief du biseau"), value: $model.style.border.bevelRelief, range: 0...1) {
                            "\(Int(($0 * 100).rounded())) %"
                        }
                    }
                }

                section(model.style.border.kind == .flat ? tr("Image shadow", "Ombre de l'image") : tr("Mat shadow", "Ombre du passe-partout")) {
                    Toggle(tr("Enable", "Activer"), isOn: $model.style.shadow.enabled)
                        .toggleStyle(.switch)
                        .disabled(noBorder)
                    if noBorder {
                        Text(tr("The shadow requires a border.", "L'ombre nécessite une bordure."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Group {
                        ColorRow(title: tr("Color", "Couleur"), value: $model.style.shadow.color)
                        ValueSlider(title: tr("Opacity", "Opacité"), value: $model.style.shadow.opacity, range: 0...1) {
                            "\(Int(($0 * 100).rounded())) %"
                        }
                        LengthControl(title: tr("Horizontal offset", "Décalage horizontal"), length: $model.style.shadow.offsetX,
                                      percentRange: -3...3, shortSide: shortSide)
                        LengthControl(title: tr("Vertical offset", "Décalage vertical"), length: $model.style.shadow.offsetY,
                                      percentRange: -3...3, shortSide: shortSide)
                        LengthControl(title: tr("Blur", "Flou"), length: $model.style.shadow.blur,
                                      percentRange: 0...10, shortSide: shortSide)
                        LengthControl(title: tr("Spread", "Étendue"), length: $model.style.shadow.spread,
                                      percentRange: 0...3, shortSide: shortSide)
                    }
                    .disabled(noBorder || !model.style.shadow.enabled)
                }

                section(tr("Frame", "Cadre")) {
                    Toggle(tr("Enable", "Activer"), isOn: $model.style.frame.enabled)
                        .toggleStyle(.switch)
                    Group {
                        ColorRow(title: tr("Color", "Couleur"), value: $model.style.frame.color)
                        LengthControl(title: tr("Width", "Largeur"), length: $model.style.frame.width,
                                      percentRange: 0...15, shortSide: shortSide)
                        ValueSlider(title: tr("Relief", "Relief"), value: $model.style.frame.relief, range: 0...0.5) {
                            "\(Int(($0 * 100).rounded())) %"
                        }
                    }
                    .disabled(!model.style.frame.enabled)
                }

                section(tr("Export", "Export")) {
                    Picker(tr("Format", "Format"), selection: $model.style.export.format) {
                        Text("JPEG").tag(ExportSettings.Format.jpeg)
                        Text("PNG").tag(ExportSettings.Format.png)
                    }
                    .pickerStyle(.segmented)
                    if model.style.export.format == .jpeg {
                        ValueSlider(
                            title: tr("Quality", "Qualité"),
                            value: Binding(
                                get: { Double(model.style.export.jpegQuality) },
                                set: { model.style.export.jpegQuality = Int($0.rounded()) }
                            ),
                            range: 0...100, step: 1
                        ) { "\(Int($0))" }
                    }
                    Button {
                        model.chooseExportDestination()
                    } label: {
                        Label(tr("Export…", "Exporter…"), systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.bordered)
                    .disabled(!model.canExport)
                }
            }
            .padding(14)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10, content: content)
                .padding(6)
        } label: {
            Text(title).font(.headline)
        }
    }
}
