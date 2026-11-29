import Foundation
import Testing
@testable import FramerCore

@Suite struct ColorTests {
    @Test func parsesHex() {
        #expect(SRGBColor(hex: "#FF8000") == SRGBColor(red: 255, green: 128, blue: 0))
        #expect(SRGBColor(hex: "ff8000") == SRGBColor(red: 255, green: 128, blue: 0))
        #expect(SRGBColor(hex: "#FFF") == nil)
        #expect(SRGBColor(hex: "#GG0000") == nil)
        #expect(SRGBColor(red: 1, green: 2, blue: 255).hex == "#0102FF")
    }
}

@Suite struct LengthTests {
    @Test func convertsToPixels() {
        #expect(Length.px(42).pixels(shortSide: 1000) == 42)
        #expect(Length.percent(5).pixels(shortSide: 2000) == 100)
    }
}

@Suite struct PresetTests {
    @Test func roundTripsJSON() throws {
        var style = FrameStyle()
        style.border.mode = .separate
        style.border.horizontal = .px(120)
        style.border.vertical = .percent(8)
        style.border.color = SRGBColor(hex: "#F4F1EA")!
        style.shadow.enabled = true
        style.shadow.offsetX = .px(-5)
        style.frame.color = SRGBColor(hex: "#3B2A1A")!
        style.export.format = .png

        let decoded = try FrameStyle.decode(from: style.encoded())
        #expect(decoded == style)
    }

    @Test func missingKeysUseDefaults() throws {
        let json = ##"{ "border": { "color": "#112233" } }"##
        let style = try FrameStyle.decode(from: Data(json.utf8))
        #expect(style.border.color == SRGBColor(red: 0x11, green: 0x22, blue: 0x33))
        #expect(style.border.uniform == BorderStyle().uniform)
        #expect(style.frame == FrameSettings())
        #expect(style.version == FrameStyle.currentVersion)
    }

    @Test func rejectsBadColor() {
        let json = #"{ "frame": { "color": "rouge" } }"#
        #expect(throws: DecodingError.self) { try FrameStyle.decode(from: Data(json.utf8)) }
    }

    @Test func rejectsInvalidValues() {
        let json = #"""
        { "border": { "uniform": { "value": -3, "unit": "px" } },
          "shadow": { "opacity": 1.5 },
          "export": { "jpegQuality": 120 } }
        """#
        do {
            _ = try FrameStyle.decode(from: Data(json.utf8))
            Issue.record("La validation aurait dû échouer")
        } catch let error as StyleValidationError {
            let paths = Set(error.issues.map(\.path))
            #expect(paths == ["border.uniform", "shadow.opacity", "export.jpegQuality"])
        } catch {
            Issue.record("Erreur inattendue : \(error)")
        }
    }

    @Test func loadsBundledPresets() throws {
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Presets")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        #expect(!files.isEmpty)
        for file in files {
            _ = try FrameStyle.load(from: file)
        }
    }
}

@Suite struct ResolutionTests {
    @Test func uniformBorderInPercent() {
        var style = FrameStyle()
        style.border.mode = .uniform
        style.border.uniform = .percent(10)
        style.frame.enabled = true
        style.frame.width = .px(30)
        let r = style.resolved(imageWidth: 3000, imageHeight: 2000)
        #expect(r.border == .init(top: 200, left: 200, bottom: 200, right: 200))
        #expect(r.frameWidth == 30)
    }

    @Test func separateBorders() {
        var style = FrameStyle()
        style.border.mode = .separate
        style.border.horizontal = .px(50)
        style.border.vertical = .percent(5)
        let r = style.resolved(imageWidth: 1000, imageHeight: 4000)
        #expect(r.border == .init(top: 50, left: 50, bottom: 50, right: 50))
        style.border.vertical = .px(80)
        let r2 = style.resolved(imageWidth: 1000, imageHeight: 4000)
        #expect(r2.border == .init(top: 80, left: 50, bottom: 80, right: 50))
    }

    @Test func shadowDisabledWithoutBorder() {
        var style = FrameStyle()
        style.shadow.enabled = true
        #expect(style.resolved(imageWidth: 100, imageHeight: 100).shadow != nil)
        style.border.uniform = .zero
        #expect(style.resolved(imageWidth: 100, imageHeight: 100).shadow == nil)
    }

    @Test func shadowKeepsNegativeOffsets() throws {
        var style = FrameStyle()
        style.shadow.enabled = true
        style.shadow.offsetX = .px(-10)
        style.shadow.offsetY = .percent(1)
        let shadow = try #require(style.resolved(imageWidth: 2000, imageHeight: 1000).shadow)
        #expect(shadow.offsetX == -10)
        #expect(shadow.offsetY == 10)
    }

    @Test func frameDisabledHasZeroWidth() {
        var style = FrameStyle()
        style.frame.enabled = false
        #expect(style.resolved(imageWidth: 100, imageHeight: 100).frameWidth == 0)
    }
}

@Suite struct VersionTests {
    @Test func frameIsDisabledByDefault() {
        #expect(FrameStyle().frame.enabled == false)
        #expect(FrameStyle().border.kind == .flat)
    }

    @Test func version1KeepsFramedFlatBehaviour() throws {
        // v1 preset without "enabled" or "relief": frame enabled and flat as before.
        let json = ##"{ "version": 1, "frame": { "color": "#222222" } }"##
        let style = try FrameStyle.decode(from: Data(json.utf8))
        #expect(style.frame.enabled)
        #expect(style.frame.relief == 0)
        let noFrameKey = try FrameStyle.decode(from: Data(#"{ "version": 1 }"#.utf8))
        #expect(noFrameKey.frame.enabled)
    }

    @Test func version2UsesNewDefaults() throws {
        let style = try FrameStyle.decode(from: Data(##"{ "version": 2, "frame": { "color": "#222222" } }"##.utf8))
        #expect(!style.frame.enabled)
        #expect(style.frame.relief == FrameSettings().relief)
    }

    @Test func rejectsOutOfRangeReliefs() {
        var s = FrameStyle()
        s.frame.relief = 1.5
        s.border.bevelRelief = -0.1
        s.border.bevel = .px(-2)
        #expect(Set(s.validationIssues().map(\.path)) == ["frame.relief", "border.bevelRelief", "border.bevel"])
    }
}

@Suite struct BuiltInPresetTests {
    private var presetsDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Presets")
    }

    @Test func idsAreUniqueAndValid() throws {
        #expect(Set(BuiltInPresets.all.map(\.id)).count == BuiltInPresets.all.count)
        for p in BuiltInPresets.all { try p.style.validate() }
    }

    /// The files in `Presets/` must match the built-in presets exactly.
    @Test func jsonFilesMatchBuiltIns() throws {
        for p in BuiltInPresets.all {
            let file = presetsDirectory.appendingPathComponent("\(p.id).json")
            #expect(try FrameStyle.load(from: file) == p.style, "Presets/\(p.id).json diffère du préréglage fourni")
        }
        let files = try FileManager.default.contentsOfDirectory(atPath: presetsDirectory.path).filter { $0.hasSuffix(".json") }
        #expect(files.count == BuiltInPresets.all.count)
    }
}
