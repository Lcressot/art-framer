import Foundation

/// Preset shipped with the app. Each one also exists as JSON in the `Presets/` folder
/// (a test checks that both stay identical).
public struct BuiltInPreset: Identifiable, Sendable {
    /// Identifier, also the JSON file name and the name accepted by `artframe -p`.
    public let id: String
    public let englishName: String
    public let frenchName: String
    public let style: FrameStyle

    /// Name in the current language.
    public var name: String { L10n.tr(englishName, frenchName) }
}

public enum BuiltInPresets {
    public static let all: [BuiltInPreset] = [
        galerieBlanche, noirMat, boisClair, passePartoutLarge, cadreFin, sansCadre,
    ]

    public static func named(_ id: String) -> BuiltInPreset? {
        all.first { $0.id == id.lowercased() }
    }

    private static func color(_ hex: String) -> SRGBColor { SRGBColor(hex: hex)! }

    /// White mat border, soft shadow, near-black frame.
    static let galerieBlanche = BuiltInPreset(id: "galerie-blanche", englishName: "White gallery", frenchName: "Galerie blanche", style: {
        var s = FrameStyle()
        s.border.color = color("#FFFFFF")
        s.border.uniform = .percent(12)
        s.shadow.enabled = true
        s.shadow.opacity = 0.35
        s.shadow.offsetX = .percent(0.3)
        s.shadow.offsetY = .percent(0.5)
        s.shadow.blur = .percent(0.8)
        s.frame.enabled = true
        s.frame.color = color("#1A1A1A")
        s.frame.width = .percent(2.5)
        return s
    }())

    /// Black border and matte black frame.
    static let noirMat = BuiltInPreset(id: "noir-mat", englishName: "Matte black", frenchName: "Noir mat", style: {
        var s = FrameStyle()
        s.border.color = color("#141414")
        s.border.uniform = .percent(8)
        s.shadow.enabled = false
        s.frame.enabled = true
        s.frame.color = color("#050505")
        s.frame.width = .percent(2)
        return s
    }())

    /// Bevelled cream mat and light wood moulding.
    static let boisClair = BuiltInPreset(id: "bois-clair", englishName: "Light wood", frenchName: "Bois clair", style: {
        var s = FrameStyle()
        s.border.kind = .mat
        s.border.color = color("#F4EFE6")
        s.border.uniform = .percent(10)
        s.border.bevel = .percent(0.4)
        s.shadow.enabled = true
        s.shadow.color = color("#3A2A18")
        s.shadow.opacity = 0.3
        s.shadow.offsetX = .percent(0.2)
        s.shadow.offsetY = .percent(0.4)
        s.shadow.blur = .percent(0.7)
        s.frame.enabled = true
        s.frame.color = color("#C9A77C")
        s.frame.width = .percent(4)
        s.frame.relief = 0.15
        return s
    }())

    /// Large bevelled mat, taller than wide, with a thin black frame.
    static let passePartoutLarge = BuiltInPreset(id: "passe-partout-large", englishName: "Wide mat", frenchName: "Passe-partout large", style: {
        var s = FrameStyle()
        s.border.kind = .mat
        s.border.bevel = .percent(0.5)
        s.border.color = color("#FAF8F3")
        s.border.mode = .separate
        s.border.horizontal = .percent(15)
        s.border.vertical = .percent(18)
        s.shadow.enabled = true
        s.shadow.opacity = 0.3
        s.shadow.offsetX = .percent(0.25)
        s.shadow.offsetY = .percent(0.4)
        s.shadow.blur = .percent(0.6)
        s.frame.enabled = true
        s.frame.color = color("#111111")
        s.frame.width = .percent(1)
        return s
    }())

    /// Thin black frame around the image, no border.
    static let cadreFin = BuiltInPreset(id: "cadre-fin", englishName: "Thin frame", frenchName: "Cadre fin", style: {
        var s = FrameStyle()
        s.border.uniform = .zero
        s.shadow.enabled = false
        s.frame.enabled = true
        s.frame.color = color("#111111")
        s.frame.width = .percent(1.2)
        return s
    }())

    /// White margin and shadow, no frame.
    static let sansCadre = BuiltInPreset(id: "sans-cadre", englishName: "White margin, no frame", frenchName: "Marge blanche sans cadre", style: {
        var s = FrameStyle()
        s.border.color = color("#FFFFFF")
        s.border.uniform = .percent(6)
        s.shadow.enabled = true
        s.shadow.opacity = 0.4
        s.shadow.offsetX = .percent(0.3)
        s.shadow.offsetY = .percent(0.6)
        s.shadow.blur = .percent(1.2)
        s.frame.enabled = false
        return s
    }())
}
