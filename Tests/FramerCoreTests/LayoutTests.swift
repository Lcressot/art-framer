import Testing
@testable import FramerCore

@Suite struct LayoutTests {
    private func style(border: Length, frame: Length?) -> FrameStyle {
        var s = FrameStyle()
        s.border.mode = .uniform
        s.border.uniform = border
        if let frame {
            s.frame.enabled = true
            s.frame.width = frame
        } else {
            s.frame.enabled = false
        }
        return s
    }

    @Test func uniformBorderWithFrame() throws {
        let l = try FrameLayout(style: style(border: .px(100), frame: .px(20)), imageWidth: 800, imageHeight: 600)
        #expect(l.canvas == PixelRect(x: 0, y: 0, width: 1040, height: 840))
        #expect(l.borderRect == PixelRect(x: 20, y: 20, width: 1000, height: 800))
        #expect(l.imageRect == PixelRect(x: 120, y: 120, width: 800, height: 600))
        #expect(l.hasFrame)
    }

    @Test func separateBorders() throws {
        var s = style(border: .zero, frame: nil)
        s.border.mode = .separate
        s.border.horizontal = .px(50)
        s.border.vertical = .px(10)
        let l = try FrameLayout(style: s, imageWidth: 300, imageHeight: 200)
        #expect(l.canvas == PixelRect(x: 0, y: 0, width: 400, height: 220))
        #expect(l.borderRect == l.canvas)
        #expect(l.imageRect == PixelRect(x: 50, y: 10, width: 300, height: 200))
        #expect(!l.hasFrame)
    }

    @Test func noBorderFrameOnly() throws {
        var s = style(border: .zero, frame: .px(15))
        s.shadow.enabled = true
        let l = try FrameLayout(style: s, imageWidth: 100, imageHeight: 100)
        #expect(l.canvas.width == 130)
        #expect(l.borderRect == l.imageRect)
        #expect(l.imageRect == PixelRect(x: 15, y: 15, width: 100, height: 100))
        #expect(l.shadow == nil)
    }

    @Test func nothingAtAll() throws {
        let l = try FrameLayout(style: style(border: .zero, frame: nil), imageWidth: 640, imageHeight: 480)
        #expect(l.canvas == PixelRect(x: 0, y: 0, width: 640, height: 480))
        #expect(l.imageRect == l.canvas)
    }

    @Test func percentValuesAreRoundedToWholePixels() throws {
        // 7.3% of 333 px = 24.309 px → 24; 1.5% = 4.995 → 5
        let l = try FrameLayout(style: style(border: .percent(7.3), frame: .percent(1.5)), imageWidth: 500, imageHeight: 333)
        #expect(l.frameWidth == 5)
        #expect(l.imageRect == PixelRect(x: 29, y: 29, width: 500, height: 333))
        #expect(l.canvas.width == 500 + 2 * 29)
    }

    @Test func shadowGeometry() throws {
        var s = style(border: .px(100), frame: .px(10))
        s.shadow.enabled = true
        s.shadow.offsetX = .px(4)
        s.shadow.offsetY = .px(-6)
        s.shadow.spread = .px(2)
        s.shadow.blur = .px(12)
        let l = try FrameLayout(style: s, imageWidth: 200, imageHeight: 100)
        let shadow = try #require(l.shadow)
        #expect(shadow.rect == ExactRect(x: 110 + 4 - 2, y: 110 - 6 - 2, width: 204, height: 104))
        #expect(shadow.blur == 12)
        #expect(shadow.clip == l.borderRect)
    }

    @Test func rejectsInvalidImageSize() {
        #expect(throws: LayoutError.self) {
            try FrameLayout(style: FrameStyle(), imageWidth: 0, imageHeight: 100)
        }
    }

    @Test func rejectsOversizedCanvas() {
        #expect(throws: LayoutError.self) {
            try FrameLayout(style: style(border: .px(1000), frame: nil), imageWidth: 64_000, imageHeight: 100)
        }
    }

    @Test func matBevelStaysInsideBorder() throws {
        var s = style(border: .zero, frame: nil)
        s.border.kind = .mat
        s.border.mode = .separate
        s.border.horizontal = .px(3)
        s.border.vertical = .px(20)
        s.border.bevel = .px(6)
        let l = try FrameLayout(style: s, imageWidth: 100, imageHeight: 50)
        #expect(l.borderKind == .mat)
        // Bevel limited to 3 px on the left and right (border width).
        #expect(l.bevelRect == PixelRect(x: 0, y: 14, width: 106, height: 62))
        #expect(l.imageRect == PixelRect(x: 3, y: 20, width: 100, height: 50))
    }

    @Test func matShadowFallsOnImage() throws {
        var s = style(border: .px(30), frame: nil)
        s.border.kind = .mat
        s.shadow.enabled = true
        s.shadow.offsetX = .px(4)
        s.shadow.offsetY = .px(5)
        s.shadow.spread = .px(1)
        let l = try FrameLayout(style: s, imageWidth: 100, imageHeight: 80)
        let shadow = try #require(l.shadow)
        #expect(shadow.kind == .onImage)
        #expect(shadow.clip == l.imageRect)
        // Window offset, then shrunk by the spread.
        #expect(shadow.rect == ExactRect(x: 30 + 4 + 1, y: 30 + 5 + 1, width: 98, height: 78))
    }

    @Test func matWithoutBorderIsFlat() throws {
        var s = style(border: .zero, frame: .px(10))
        s.border.kind = .mat
        s.shadow.enabled = true
        let l = try FrameLayout(style: s, imageWidth: 40, imageHeight: 40)
        #expect(l.borderKind == .flat)
        #expect(l.bevelRect == nil)
        #expect(l.shadow == nil)
    }
}
