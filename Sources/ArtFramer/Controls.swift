import AppKit
import FramerCore
import SwiftUI

/// Returns the string for the current interface language.
func tr(_ en: String, _ fr: String) -> String { L10n.tr(en, fr) }

extension SRGBColor {
    var color: Color {
        let c = components
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b)
    }

    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(1, max(0, v)) * 255).rounded()) }
        self.init(red: byte(ns.redComponent), green: byte(ns.greenComponent), blue: byte(ns.blueComponent))
    }
}

/// sRGB color picker (no transparency).
struct ColorRow: View {
    let title: String
    @Binding var value: SRGBColor

    var body: some View {
        ColorPicker(selection: Binding(get: { value.color }, set: { value = SRGBColor($0) }), supportsOpacity: false) {
            HStack {
                Text(title)
                Spacer()
                Text(value.hex).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }
    }
}

/// Dimension control: slider + numeric field + unit (px / %).
/// The slider range is given in % of the short side; in px it is converted.
struct LengthControl: View {
    @Environment(\.locale) private var locale
    let title: String
    @Binding var length: Length
    let percentRange: ClosedRange<Double>
    let shortSide: Double

    private var range: ClosedRange<Double> {
        switch length.unit {
        case .percent: percentRange
        case .px: (percentRange.lowerBound * shortSide / 100).rounded()...(percentRange.upperBound * shortSide / 100).rounded()
        }
    }

    private var value: Binding<Double> {
        Binding(
            get: { length.value },
            set: { newValue in
                var v = max(percentRange.lowerBound < 0 ? -.greatestFiniteMagnitude : 0, newValue)
                v = length.unit == .px ? v.rounded() : (v * 100).rounded() / 100
                length.value = v
            }
        )
    }

    private var unit: Binding<LengthUnit> {
        Binding(
            get: { length.unit },
            set: { newUnit in
                guard newUnit != length.unit, shortSide > 0 else { return }
                // Convert to keep the same visible size.
                let px = length.pixels(shortSide: shortSide)
                length = newUnit == .px
                    ? Length(px.rounded(), .px)
                    : Length((px * 100 / shortSide * 100).rounded() / 100, .percent)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title)
                Spacer()
                TextField(title, value: value, format: .number.precision(.fractionLength(0...2)).locale(locale))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                Picker(title, selection: unit) {
                    Text("px").tag(LengthUnit.px)
                    Text("%").tag(LengthUnit.percent)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 72)
            }
            Slider(value: value, in: range)
                .controlSize(.small)
        }
    }
}

/// Simple slider with its value displayed.
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    let display: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(display(value)).monospacedDigit().foregroundStyle(.secondary)
            }
            if let step {
                Slider(value: $value, in: range, step: step).controlSize(.small)
            } else {
                Slider(value: $value, in: range).controlSize(.small)
            }
        }
    }
}

extension Color {
    /// App accent color: light gray (instead of the system blue) for sliders,
    /// switches and selected segments. Slightly darker in dark mode.
    static let appAccent = Color(nsColor: NSColor(name: "ArtFramerAccent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.62, alpha: 1)
            : NSColor(white: 0.76, alpha: 1)
    })
}
