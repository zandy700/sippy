// Draws Sippy's app icon (a glass with a drink and a bendy straw) as a 1024×1024 PNG.
// Usage: swift tools/make_icon.swift <output.png>
import AppKit
import CoreGraphics

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Sippy-1024.png"

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// Work in top-left coordinates.
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

func linear(_ colors: [CGColor], from a: CGPoint, to b: CGPoint) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

// Background tile, on Apple's macOS icon grid: 824×824 with a continuous-looking corner.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: rgb(0x000000, 0.35))
ctx.addPath(tilePath); ctx.setFillColor(rgb(0x18212D)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()
linear([rgb(0x2C3D57), rgb(0x131B27)], from: CGPoint(x: 512, y: 100), to: CGPoint(x: 512, y: 924))
// Soft glow behind the glass.
let glow = CGGradient(colorsSpace: space, colors: [rgb(0x89B8FF, 0.22), rgb(0x89B8FF, 0)] as CFArray, locations: nil)!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 560), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 560), endRadius: 400, options: [])
ctx.restoreGState()

// The glass: a tumbler that narrows slightly toward a rounded base.
let top: CGFloat = 330, bottom: CGFloat = 800, radius: CGFloat = 46
let topL: CGFloat = 300, topR: CGFloat = 724, botL: CGFloat = 345, botR: CGFloat = 679
let glass = CGMutablePath()
glass.move(to: CGPoint(x: topL, y: top))
glass.addLine(to: CGPoint(x: botL, y: bottom - radius))
glass.addQuadCurve(to: CGPoint(x: botL + radius, y: bottom), control: CGPoint(x: botL + 2, y: bottom))
glass.addLine(to: CGPoint(x: botR - radius, y: bottom))
glass.addQuadCurve(to: CGPoint(x: botR, y: bottom - radius), control: CGPoint(x: botR - 2, y: bottom))
glass.addLine(to: CGPoint(x: topR, y: top))
glass.closeSubpath()

// Straw, drawn first so the drink and glass sit in front of its lower part.
func strawPath() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 548, y: 740))
    p.addLine(to: CGPoint(x: 600, y: 268))
    p.addQuadCurve(to: CGPoint(x: 668, y: 214), control: CGPoint(x: 606, y: 214))
    p.addLine(to: CGPoint(x: 752, y: 214))
    return p
}
func strokeStraw(alpha: CGFloat) {
    ctx.saveGState()
    ctx.addPath(strawPath()); ctx.setLineWidth(50); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.replacePathWithStrokedPath(); ctx.clip()
    linear([rgb(0xB5D2FF, alpha), rgb(0x6E9FF0, alpha)], from: CGPoint(x: 540, y: 0), to: CGPoint(x: 640, y: 0))
    // Stripes across the straw.
    ctx.setFillColor(rgb(0xFFFFFF, 0.55 * alpha))
    for i in 0..<9 {
        let y = 230 + CGFloat(i) * 62
        ctx.fill(CGRect(x: 500, y: y, width: 300, height: 22))
    }
    ctx.restoreGState()
}
strokeStraw(alpha: 1)

// Glass body tint.
ctx.saveGState()
ctx.addPath(glass); ctx.clip()
ctx.setFillColor(rgb(0xFFFFFF, 0.08)); ctx.fill(tile)

// The drink, with a wavy surface.
let surface: CGFloat = 486
let drink = CGMutablePath()
drink.move(to: CGPoint(x: 260, y: surface))
drink.addCurve(to: CGPoint(x: 512, y: surface), control1: CGPoint(x: 340, y: surface - 34), control2: CGPoint(x: 430, y: surface + 30))
drink.addCurve(to: CGPoint(x: 764, y: surface), control1: CGPoint(x: 594, y: surface - 30), control2: CGPoint(x: 684, y: surface + 34))
drink.addLine(to: CGPoint(x: 764, y: 840)); drink.addLine(to: CGPoint(x: 260, y: 840)); drink.closeSubpath()
ctx.saveGState()
ctx.addPath(drink); ctx.clip()
linear([rgb(0xFF6F91), rgb(0xC2185B)], from: CGPoint(x: 512, y: surface - 20), to: CGPoint(x: 512, y: bottom))
ctx.restoreGState()
// The straw shows faintly through the drink.
ctx.saveGState(); ctx.addPath(drink); ctx.clip(); strokeStraw(alpha: 0.35); ctx.restoreGState()
// Bubbles.
ctx.setFillColor(rgb(0xFFFFFF, 0.42))
for (x, y, r) in [(420.0, 600.0, 16.0), (465.0, 690.0, 11.0), (395.0, 735.0, 9.0), (640.0, 640.0, 12.0)] {
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}
// Glossy highlight down the left side.
let shine = CGMutablePath()
shine.move(to: CGPoint(x: 346, y: 372)); shine.addLine(to: CGPoint(x: 384, y: 740))
ctx.addPath(shine); ctx.setLineWidth(26); ctx.setLineCap(.round)
ctx.setStrokeColor(rgb(0xFFFFFF, 0.30)); ctx.strokePath()
ctx.restoreGState()

// Glass outline.
ctx.addPath(glass); ctx.setLineWidth(22); ctx.setLineJoin(.round)
ctx.setStrokeColor(rgb(0xEAF2FF)); ctx.strokePath()
// Rim.
ctx.setFillColor(rgb(0xEAF2FF))
ctx.addPath(CGPath(roundedRect: CGRect(x: topL - 18, y: top - 14, width: topR - topL + 36, height: 28),
                   cornerWidth: 14, cornerHeight: 14, transform: nil))
ctx.fillPath()

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
