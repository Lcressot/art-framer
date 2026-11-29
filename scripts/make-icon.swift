// Generates the app icon (1024 × 1024 PNG): a framed artwork.
// Usage: swift scripts/make-icon.swift output.png
import CoreGraphics
import Foundation
import ImageIO

let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255,
                                         CGFloat(hex & 0xFF) / 255, a])!
}

// Background: rounded square (macOS grid: 824 px, radius ~185 px).
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.35))
ctx.addPath(tilePath)
ctx.setFillColor(rgb(0xE9E4DA))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()
let wall = CGGradient(colorsSpace: cs, colors: [rgb(0xF2EEE6), rgb(0xD9D2C5)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(wall, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])

// Wooden frame.
let frame = CGRect(x: 232, y: 196, width: 560, height: 660)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 30, color: rgb(0x2A1C0E, 0.45))
ctx.setFillColor(rgb(0x8A5A32))
ctx.fill(frame)
ctx.restoreGState()
let wood = CGGradient(colorsSpace: cs, colors: [rgb(0xB07A48), rgb(0x7A4E2A)] as CFArray, locations: [0, 1])!
ctx.saveGState()
ctx.clip(to: frame)
ctx.drawLinearGradient(wood, start: CGPoint(x: frame.minX, y: frame.maxY), end: CGPoint(x: frame.maxX, y: frame.minY), options: [])
ctx.restoreGState()

// Mat.
let mat = frame.insetBy(dx: 34, dy: 34)
ctx.setFillColor(rgb(0xFBF9F4))
ctx.fill(mat)

// Artwork with a drop shadow on the mat.
let art = mat.insetBy(dx: 70, dy: 80)
ctx.saveGState()
ctx.clip(to: mat)
ctx.setShadow(offset: CGSize(width: 5, height: -8), blur: 14, color: rgb(0x000000, 0.4))
ctx.setFillColor(rgb(0x000000))
ctx.fill(art)
ctx.restoreGState()
ctx.saveGState()
ctx.clip(to: art)
let sky = CGGradient(colorsSpace: cs, colors: [rgb(0x1E3C72), rgb(0xE96443), rgb(0xF6C35B)] as CFArray, locations: [0, 0.65, 1])!
ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: art.maxY), end: CGPoint(x: 0, y: art.minY), options: [])
ctx.setFillColor(rgb(0xFFF1C9))
ctx.fillEllipse(in: CGRect(x: art.midX - 55, y: art.minY + 150, width: 110, height: 110))
ctx.setFillColor(rgb(0x1B2238))
ctx.move(to: CGPoint(x: art.minX, y: art.minY))
ctx.addLine(to: CGPoint(x: art.minX, y: art.minY + 120))
ctx.addLine(to: CGPoint(x: art.minX + 120, y: art.minY + 190))
ctx.addLine(to: CGPoint(x: art.midX + 10, y: art.minY + 95))
ctx.addLine(to: CGPoint(x: art.maxX - 70, y: art.minY + 210))
ctx.addLine(to: CGPoint(x: art.maxX, y: art.minY + 150))
ctx.addLine(to: CGPoint(x: art.maxX, y: art.minY))
ctx.closePath()
ctx.fillPath()
ctx.restoreGState()
ctx.restoreGState()

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("Unable to write the icon") }
