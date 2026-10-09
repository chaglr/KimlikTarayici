import AppKit
import CoreGraphics

// Usage: swift Tools/make-icon.swift <outdir>
// Writes <outdir>/AppIcon.iconset/*.png and <outdir>/AppIcon-1024.png

let lime = CGColor(red: 0xC6/255.0, green: 0xF4/255.0, blue: 0x32/255.0, alpha: 1)
func limeA(_ a: CGFloat) -> CGColor { CGColor(red: 0xC6/255.0, green: 0xF4/255.0, blue: 0x32/255.0, alpha: a) }
let rgb = CGColorSpaceCreateDeviceRGB()

struct RNG { var s: UInt64
    mutating func next() -> CGFloat {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((s >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF)
    }
}

func squircle(_ r: CGRect, n: CGFloat = 4.4) -> CGPath {
    let p = CGMutablePath()
    let a = r.width / 2, b = r.height / 2, cx = r.midX, cy = r.midY
    let steps = 360
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = cy + b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
    }
    p.closeSubpath()
    return p
}

func render(size S: Int) -> CGImage {
    let small = S <= 64
    let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0,
                        space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(S) / 1024
    ctx.scaleBy(x: k, y: k)
    ctx.interpolationQuality = .high

    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = squircle(body)

    // Drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: CGColor(gray: 0, alpha: 0.5))
    ctx.addPath(bodyPath); ctx.setFillColor(CGColor(gray: 0.05, alpha: 1)); ctx.fillPath()
    ctx.restoreGState()

    // Body
    ctx.saveGState()
    ctx.addPath(bodyPath); ctx.clip()
    let g = CGGradient(colorsSpace: rgb, colors: [
        CGColor(red: 0.105, green: 0.125, blue: 0.105, alpha: 1),
        CGColor(red: 0.035, green: 0.043, blue: 0.035, alpha: 1)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // lime ambient glow
    let rg = CGGradient(colorsSpace: rgb, colors: [limeA(small ? 0.20 : 0.16), limeA(0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(rg, startCenter: CGPoint(x: 512, y: 530), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 530), endRadius: 430, options: [])

    var rng = RNG(s: 42)
    if !small {
        // starfield
        for _ in 0..<70 {
            let x = 100 + rng.next() * 824, y = 100 + rng.next() * 824
            let r = 0.8 + rng.next() * 1.8, a = 0.15 + rng.next() * 0.45
            ctx.setFillColor(CGColor(gray: 1, alpha: a))
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }
        // ring of fine lime particles
        for i in 0..<220 {
            let t = CGFloat(i) / 220 * 2 * .pi + rng.next() * 0.05
            let rad = 372 + (rng.next() - 0.5) * 34
            let x = 512 + cos(t) * rad, y = 512 + sin(t) * rad
            let r = 1.2 + rng.next() * 2.4
            ctx.setFillColor(limeA(0.18 + rng.next() * 0.5))
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }
    }

    // Card (tilted -8 degrees)
    let cw: CGFloat = 540, ch = cw / 1.586
    let beamY: CGFloat = 572
    let card = CGRect(x: -cw / 2, y: -ch / 2, width: cw, height: ch)
    let cardPath = CGPath(roundedRect: card, cornerWidth: 36, cornerHeight: 36, transform: nil)

    func inCardSpace(_ body: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: 512, y: 500)
        ctx.rotate(by: -8 * .pi / 180)
        body()
        ctx.restoreGState()
    }

    // card shadow
    inCardSpace {
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: CGColor(gray: 0, alpha: 0.55))
        ctx.addPath(cardPath); ctx.setFillColor(CGColor(gray: 0.8, alpha: 1)); ctx.fillPath()
    }
    // card body + contents
    inCardSpace {
        ctx.addPath(cardPath); ctx.clip()
        let cg = CGGradient(colorsSpace: rgb, colors: [
            CGColor(red: 0.97, green: 0.98, blue: 0.96, alpha: 1),
            CGColor(red: 0.74, green: 0.78, blue: 0.74, alpha: 1)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(cg, start: CGPoint(x: 0, y: ch / 2), end: CGPoint(x: 0, y: -ch / 2), options: [])
        let ink = CGColor(red: 0.16, green: 0.2, blue: 0.16, alpha: 0.85)
        ctx.setFillColor(ink)
        // portrait
        let px: CGFloat = -cw / 2 + 130, py: CGFloat = 18
        ctx.setFillColor(CGColor(red: 0.16, green: 0.2, blue: 0.16, alpha: 0.18))
        ctx.fillEllipse(in: CGRect(x: px - 78, y: py - 82, width: 156, height: 156))
        ctx.setFillColor(ink)
        ctx.fillEllipse(in: CGRect(x: px - 27, y: py + 2, width: 54, height: 54))
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: px - 78, y: py - 82, width: 156, height: 156)); ctx.clip()
        ctx.fillEllipse(in: CGRect(x: px - 52, y: py - 74, width: 104, height: 66))
        ctx.restoreGState()
        // text lines
        let lx: CGFloat = 40
        for (i, w) in [205.0, 165.0, 120.0].enumerated() {
            let y = 22 - CGFloat(i) * 46
            let rr = CGRect(x: lx, y: y, width: CGFloat(w), height: i == 0 ? 20 : 14)
            ctx.addPath(CGPath(roundedRect: rr, cornerWidth: rr.height / 2, cornerHeight: rr.height / 2, transform: nil))
            ctx.setFillColor(i == 0 ? ink : CGColor(red: 0.16, green: 0.2, blue: 0.16, alpha: 0.5))
            ctx.fillPath()
        }
        // thin border highlight
        ctx.resetClip()
    }
    // lime tint above beam, clipped to the card (screen-space beam)
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 500); ctx.rotate(by: -8 * .pi / 180)
    ctx.addPath(cardPath); ctx.clip()
    ctx.rotate(by: 8 * .pi / 180); ctx.translateBy(x: -512, y: -500)
    let tint = CGGradient(colorsSpace: rgb, colors: [limeA(0.20), limeA(0.78)] as CFArray, locations: [0, 1])!
    ctx.setBlendMode(.multiply)
    ctx.drawLinearGradient(tint, start: CGPoint(x: 0, y: 800), end: CGPoint(x: 0, y: beamY), options: [])
    ctx.setBlendMode(.normal)
    ctx.restoreGState()
    // glassy card edge
    inCardSpace {
        ctx.addPath(cardPath)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.55)); ctx.setLineWidth(3); ctx.strokePath()
    }

    // Scan beam with glow
    let bx0: CGFloat = 170, bx1: CGFloat = 854
    let bt: CGFloat = small ? 18 : 11
    // soft elliptical glow
    ctx.saveGState()
    ctx.translateBy(x: 512, y: beamY); ctx.scaleBy(x: 1, y: 0.16)
    let vg = CGGradient(colorsSpace: rgb, colors: [limeA(small ? 0.7 : 0.55), limeA(0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(vg, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 400, options: [])
    ctx.restoreGState()
    // core with horizontal fade
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 34, color: limeA(0.95))
    ctx.addPath(CGPath(roundedRect: CGRect(x: bx0, y: beamY - bt / 2, width: bx1 - bx0, height: bt),
                       cornerWidth: bt / 2, cornerHeight: bt / 2, transform: nil))
    ctx.clip()
    let hg = CGGradient(colorsSpace: rgb, colors: [limeA(0), lime, CGColor(red: 0.93, green: 1, blue: 0.7, alpha: 1), lime, limeA(0)] as CFArray,
                        locations: [0, 0.14, 0.5, 0.86, 1])!
    ctx.drawLinearGradient(hg, start: CGPoint(x: bx0, y: 0), end: CGPoint(x: bx1, y: 0), options: [])
    ctx.restoreGState()
    ctx.restoreGState() // body clip

    // Top highlight (inside body)
    ctx.saveGState()
    ctx.addPath(bodyPath); ctx.clip()
    let hl = CGGradient(colorsSpace: rgb, colors: [CGColor(gray: 1, alpha: 0.13), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(hl, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 640), options: [])
    ctx.restoreGState()
    // rim
    ctx.saveGState()
    ctx.addPath(bodyPath); ctx.clip()
    ctx.addPath(bodyPath)
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.16)); ctx.setLineWidth(3); ctx.strokePath()
    ctx.restoreGState()

    return ctx.makeImage()!
}

func writePNG(_ img: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: img)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let set = out.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        writePNG(render(size: px), to: set.appendingPathComponent("icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"))
    }
}
writePNG(render(size: 1024), to: out.appendingPathComponent("AppIcon-1024.png"))
print("done")
