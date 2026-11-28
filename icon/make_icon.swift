// Dastur ikonkasini chizadi: swift make_icon.swift <chiqish.png>
// macOS ikonka to'ri: 1024 kanvas, 824x824 "squircle", soya bilan.

import AppKit
import CoreGraphics

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func linear(_ colors: [CGColor], _ from: CGPoint, _ to: CGPoint, locations: [CGFloat]? = nil) {
    let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// 4 uchli yulduz (sparkle)
func sparkle(center c: CGPoint, size s: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let k = s * 0.13   // bel qismining kengligi
    p.move(to: CGPoint(x: c.x, y: c.y + s))
    p.addQuadCurve(to: CGPoint(x: c.x + s, y: c.y), control: CGPoint(x: c.x + k, y: c.y + k))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - s), control: CGPoint(x: c.x + k, y: c.y - k))
    p.addQuadCurve(to: CGPoint(x: c.x - s, y: c.y), control: CGPoint(x: c.x - k, y: c.y - k))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + s), control: CGPoint(x: c.x - k, y: c.y + k))
    p.closeSubpath()
    return p
}

// ---- 1. Fon: squircle + soya
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = rounded(tile, 186)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.35))
ctx.addPath(tilePath); ctx.setFillColor(rgb(0x2B4BF2)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()
linear([rgb(0x43E3F5), rgb(0x2F7BF5), rgb(0x4B33D6)], CGPoint(x: 300, y: 924), CGPoint(x: 724, y: 100),
       locations: [0, 0.55, 1])
// yuqoridan yumshoq yorug'lik
linear([rgb(0xFFFFFF, 0.28), rgb(0xFFFFFF, 0)], CGPoint(x: 512, y: 924), CGPoint(x: 512, y: 560))
// pastki burchakda ichki nur
let glow = CGGradient(colorsSpace: cs, colors: [rgb(0x9CF6FF, 0.35), rgb(0x9CF6FF, 0)] as CFArray, locations: nil)!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 300, y: 260), startRadius: 0,
                       endCenter: CGPoint(x: 300, y: 260), endRadius: 420, options: [])
ctx.restoreGState()

// ---- 2. SSD (M.2 platasi)
let board = CGRect(x: 190, y: 330, width: 600, height: 270)
let boardPath = rounded(board, 54)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: rgb(0x10155A, 0.45))
ctx.addPath(boardPath); ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(boardPath); ctx.clip()
linear([rgb(0xFFFFFF), rgb(0xDCE8FF)], CGPoint(x: 0, y: board.maxY), CGPoint(x: 0, y: board.minY))
ctx.restoreGState()

// kontaktlar (o'ng qisqa tomoni)
let pinX = board.maxX - 4
for i in 0..<6 {
    let y = board.minY + 46 + CGFloat(i) * 32
    let pin = rounded(CGRect(x: pinX, y: y, width: 46, height: 20), 7)
    ctx.addPath(pin)
    ctx.saveGState(); ctx.clip()
    linear([rgb(0xFFE28A), rgb(0xF2B233)], CGPoint(x: 0, y: y + 20), CGPoint(x: 0, y: y))
    ctx.restoreGState()
}

// chiplar
func chip(_ r: CGRect) {
    let p = rounded(r, 16)
    ctx.saveGState()
    ctx.addPath(p); ctx.clip()
    linear([rgb(0x34407A), rgb(0x1B2150)], CGPoint(x: 0, y: r.maxY), CGPoint(x: 0, y: r.minY))
    ctx.restoreGState()
    // chip ustidagi yaltiroq chiziq
    ctx.addPath(rounded(r.insetBy(dx: 10, dy: 10), 9))
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.12)); ctx.setLineWidth(3); ctx.strokePath()
}
chip(CGRect(x: 232, y: 378, width: 150, height: 174))
chip(CGRect(x: 404, y: 378, width: 150, height: 174))
chip(CGRect(x: 576, y: 420, width: 110, height: 92))

// joy indikatori: plata pastidagi yashil chiziq
let barBG = rounded(CGRect(x: 232, y: 350, width: 454, height: 12), 6)
ctx.addPath(barBG); ctx.setFillColor(rgb(0x1B2150, 0.12)); ctx.fillPath()
let bar = rounded(CGRect(x: 232, y: 350, width: 300, height: 12), 6)
ctx.addPath(bar); ctx.saveGState(); ctx.clip()
linear([rgb(0x34E39A), rgb(0x20C3E8)], CGPoint(x: 232, y: 0), CGPoint(x: 532, y: 0))
ctx.restoreGState()

// ---- 3. Sparkle (tozalik belgisi)
func drawSparkle(_ c: CGPoint, _ s: CGFloat, glowAlpha: CGFloat) {
    let p = sparkle(center: c, size: s)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.45, color: rgb(0xFFF4B0, glowAlpha))
    ctx.addPath(p); ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(p); ctx.clip()
    linear([rgb(0xFFFFFF), rgb(0xFFF1A8)], CGPoint(x: c.x, y: c.y + s), CGPoint(x: c.x, y: c.y - s))
    ctx.restoreGState()
}
drawSparkle(CGPoint(x: 735, y: 700), 150, glowAlpha: 0.9)
drawSparkle(CGPoint(x: 575, y: 790), 58, glowAlpha: 0.8)
drawSparkle(CGPoint(x: 290, y: 780), 44, glowAlpha: 0.7)

// ---- Saqlash
let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("yozildi: \(out)")
