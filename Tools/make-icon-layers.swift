import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Renders the Beam Scan icon layers (1024 x 1024, transparent) for Icon Composer.
let size = 1024.0
let outDir = CommandLine.arguments[1]

func render(_ name: String, _ draw: (CGContext) -> Void) {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Flip to a top-left origin.
    ctx.translateBy(x: 0, y: size)
    ctx.scaleBy(x: 1, y: -1)
    draw(ctx)
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Rotates the drawing in `body` by `degrees` around `center`.
func rotated(_ ctx: CGContext, _ degrees: CGFloat, around center: CGPoint, _ body: () -> Void) {
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: degrees * .pi / 180)
    ctx.translateBy(x: -center.x, y: -center.y)
    body()
    ctx.restoreGState()
}

// 1. A4 document at the back, tilted left.
render("document.png") { ctx in
    let page = CGRect(x: 250, y: 150, width: 420, height: 594)  // A4 ratio
    rotated(ctx, -9, around: CGPoint(x: page.midX, y: page.midY)) {
        ctx.addPath(rounded(page, 34))
        ctx.setFillColor(color(0xFFFFFF))
        ctx.fillPath()
        ctx.addPath(rounded(page.insetBy(dx: 3, dy: 3), 31))
        ctx.setStrokeColor(color(0xC9D5D1))
        ctx.setLineWidth(6)
        ctx.strokePath()
        ctx.setFillColor(color(0xB9C6C2))
        for row in 0..<7 {
            let width = row == 0 ? 220.0 : (row % 3 == 2 ? 250.0 : 330.0)
            ctx.addPath(rounded(CGRect(x: page.minX + 46, y: page.minY + 70 + Double(row) * 58, width: width, height: 20), 10))
        }
        ctx.fillPath()
    }
}

// 2. Photo in the middle, tilted right, white border, sun and hills.
render("photo.png") { ctx in
    let frame = CGRect(x: 400, y: 230, width: 400, height: 330)
    rotated(ctx, 8, around: CGPoint(x: frame.midX, y: frame.midY)) {
        ctx.addPath(rounded(frame, 26))
        ctx.setFillColor(color(0xFFFFFF))
        ctx.fillPath()
        let picture = frame.insetBy(dx: 24, dy: 24)
        ctx.saveGState()
        ctx.addPath(rounded(picture, 12))
        ctx.clip()
        let sky = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                             colors: [color(0xF6C58B), color(0xE9897A)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: picture.minY), end: CGPoint(x: 0, y: picture.maxY), options: [])
        ctx.setFillColor(color(0xFFF1D6))
        ctx.fillEllipse(in: CGRect(x: picture.maxX - 120, y: picture.minY + 40, width: 74, height: 74))
        ctx.setFillColor(color(0x2E7D6E))
        ctx.move(to: CGPoint(x: picture.minX, y: picture.maxY))
        ctx.addLine(to: CGPoint(x: picture.minX, y: picture.maxY - 90))
        ctx.addQuadCurve(to: CGPoint(x: picture.midX + 20, y: picture.maxY - 60), control: CGPoint(x: picture.minX + 110, y: picture.maxY - 200))
        ctx.addQuadCurve(to: CGPoint(x: picture.maxX, y: picture.maxY - 110), control: CGPoint(x: picture.maxX - 60, y: picture.maxY - 170))
        ctx.addLine(to: CGPoint(x: picture.maxX, y: picture.maxY))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }
}

// 3. ID card in front: teal, portrait and text lines.
render("card.png") { ctx in
    let card = CGRect(x: 190, y: 470, width: 560, height: 353)  // ID-1 ratio 85.6 x 54
    ctx.addPath(rounded(card, 44))
    ctx.setFillColor(color(0x14A38B))
    ctx.fillPath()
    let portrait = CGRect(x: card.minX + 48, y: card.minY + 70, width: 150, height: 190)
    ctx.addPath(rounded(portrait, 22))
    ctx.setFillColor(color(0xFFFFFF, 0.92))
    ctx.fillPath()
    ctx.setFillColor(color(0x14A38B))
    ctx.fillEllipse(in: CGRect(x: portrait.midX - 34, y: portrait.minY + 34, width: 68, height: 68))
    ctx.addPath(rounded(CGRect(x: portrait.midX - 56, y: portrait.minY + 116, width: 112, height: 90), 50))
    ctx.fillPath()
    ctx.setFillColor(color(0xFFFFFF, 0.9))
    for (row, width) in [250.0, 200.0, 280.0].enumerated() {
        ctx.addPath(rounded(CGRect(x: card.minX + 236, y: card.minY + 92 + Double(row) * 56, width: width, height: 24), 12))
    }
    ctx.fillPath()
    // MRZ hint along the bottom.
    ctx.setFillColor(color(0xFFFFFF, 0.55))
    ctx.addPath(rounded(CGRect(x: card.minX + 48, y: card.maxY - 64, width: card.width - 96, height: 18), 9))
    ctx.fillPath()
}

// 4. Scan beam across everything.
render("beam.png") { ctx in
    let beam = CGRect(x: 120, y: 600, width: 784, height: 34)
    ctx.addPath(rounded(beam, 17))
    ctx.setFillColor(color(0xFFFFFF))
    ctx.setShadow(offset: .zero, blur: 40, color: color(0x8FF5E0, 0.9))
    ctx.fillPath()
}
print("ok")
