// Renders the Sigil app icon (1024x1024 PNG) using AppKit + CoreGraphics only.
// Usage: swift scripts/make-icon.swift out.png
import AppKit
import CoreGraphics

let args = CommandLine.arguments
guard args.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift out.png\n".utf8))
    exit(2)
}
let outURL = URL(fileURLWithPath: args[1])
let S = 1024

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: S, pixelsHigh: S,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
    let gctx = NSGraphicsContext(bitmapImageRep: rep)
else {
    FileHandle.standardError.write(Data("cannot create bitmap\n".utf8))
    exit(1)
}
rep.size = NSSize(width: S, height: S)   // 72 dpi: 1 point == 1 pixel

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = gctx
let ctx = gctx.cgContext
let cs = CGColorSpaceCreateDeviceRGB()

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r, g, b, a])!
}

ctx.clear(CGRect(x: 0, y: 0, width: S, height: S))

// --- Body: ~824 px rounded square with ~100 px margin --------------------
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let radius: CGFloat = 824 * 0.2237
let bodyPath = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

// Soft drop shadow under the body.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0, 0, 0, 0.45))
ctx.setFillColor(rgb(0.05, 0.05, 0.07))
ctx.addPath(bodyPath)
ctx.fillPath()
ctx.restoreGState()

// Near-black vertical gradient fill.
ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()
let bg = CGGradient(colorsSpace: cs,
                    colors: [rgb(0.115, 0.115, 0.150), rgb(0.030, 0.030, 0.050)] as CFArray,
                    locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
ctx.restoreGState()

// Faint 1-px light rim.
ctx.saveGState()
ctx.setStrokeColor(rgb(1, 1, 1, 0.14))
ctx.setLineWidth(1)
ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 0.5, dy: 0.5),
                   cornerWidth: radius - 0.5, cornerHeight: radius - 0.5, transform: nil))
ctx.strokePath()
ctx.restoreGState()

// --- Flourish ----------------------------------------------------------------
let tip = CGPoint(x: 790, y: 410)
let flourish = CGMutablePath()
flourish.move(to: CGPoint(x: 236, y: 330))
flourish.addCurve(to: CGPoint(x: 600, y: 420),
                  control1: CGPoint(x: 330, y: 200), control2: CGPoint(x: 520, y: 230))
flourish.addCurve(to: CGPoint(x: 620, y: 780),
                  control1: CGPoint(x: 670, y: 580), control2: CGPoint(x: 760, y: 760))
flourish.addCurve(to: CGPoint(x: 480, y: 520),
                  control1: CGPoint(x: 490, y: 810), control2: CGPoint(x: 400, y: 650))
flourish.addCurve(to: tip,
                  control1: CGPoint(x: 540, y: 400), control2: CGPoint(x: 700, y: 320))

let coreWidth: CGFloat = 30
ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()   // keep glow inside the icon body

// Outer glow: wide shadow passes.
for (blur, alpha, width) in [(90.0, 0.55, 30.0), (36.0, 0.8, 30.0)] as [(CGFloat, CGFloat, CGFloat)] {
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: blur, color: rgb(0.55, 0.40, 1.0, alpha))
    ctx.setStrokeColor(rgb(0.55, 0.40, 1.0, 1))
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(flourish)
    ctx.strokePath()
    ctx.restoreGState()
}

// Gradient core: stroke -> outline path -> clip -> gradient.
ctx.saveGState()
ctx.setLineWidth(coreWidth)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.addPath(flourish)
ctx.replacePathWithStrokedPath()
ctx.clip()
let ink = CGGradient(colorsSpace: cs,
                     colors: [rgb(0.10, 0.90, 1.00), rgb(0.55, 0.38, 1.00), rgb(1.00, 0.30, 0.72)] as CFArray,
                     locations: [0, 0.5, 1])!
ctx.drawLinearGradient(ink, start: CGPoint(x: 236, y: 330), end: CGPoint(x: 800, y: 560), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
ctx.restoreGState()

// Thin white highlight along the core.
ctx.saveGState()
ctx.setStrokeColor(rgb(1, 1, 1, 0.55))
ctx.setLineWidth(3)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.addPath(flourish)
ctx.strokePath()
ctx.restoreGState()

// Bright pen-tip dot with its own glow.
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 40, color: rgb(1.0, 0.45, 0.80, 1))
ctx.setFillColor(rgb(1, 0.92, 0.97))
ctx.fillEllipse(in: CGRect(x: tip.x - 20, y: tip.y - 20, width: 40, height: 40))
ctx.restoreGState()
ctx.setFillColor(rgb(1, 1, 1))
ctx.fillEllipse(in: CGRect(x: tip.x - 11, y: tip.y - 11, width: 22, height: 22))

ctx.restoreGState()   // body clip
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write(Data("PNG encode failed\n".utf8))
    exit(1)
}
do {
    try png.write(to: outURL, options: .atomic)
    print("wrote \(outURL.path) (\(S)x\(S))")
} catch {
    FileHandle.standardError.write(Data("write failed: \(error)\n".utf8))
    exit(1)
}
