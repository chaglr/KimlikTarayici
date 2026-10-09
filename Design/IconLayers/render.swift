// Renders the app icon layers (1024 x 1024, transparent) for Resources/AppIcon.icon.
// Usage: cd Design/IconLayers && swift render.swift
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let canvas = 1024.0
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [
        CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, alpha
    ])!
}

func layer(size: Int = 1024, _ draw: (CGContext) -> Void) -> CGContext {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: CGFloat(size) / canvas, y: -CGFloat(size) / canvas)
    draw(context)
    return context
}

func save(_ context: CGContext, _ name: String) {
    let url = URL(fileURLWithPath: name)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(destination))
}

// ID-1 card, 85.6 x 54 mm.
let cardWidth = 640.0
let cardHeight = cardWidth * 54 / 85.6
let cardRect = CGRect(x: 512 - cardWidth / 2, y: 512 - cardHeight / 2, width: cardWidth, height: cardHeight)

func rotated(_ context: CGContext, degrees: CGFloat, offset: CGPoint, _ draw: () -> Void) {
    context.saveGState()
    context.translateBy(x: 512 + offset.x, y: 512 + offset.y)
    context.rotate(by: degrees * .pi / 180)
    context.translateBy(x: -512, y: -512)
    draw()
    context.restoreGState()
}

func cardShape(_ context: CGContext) {
    context.addPath(CGPath(roundedRect: cardRect, cornerWidth: 52, cornerHeight: 52, transform: nil))
}

// Back card: the second side / the next card in a batch, lighter and offset behind.
let backCard = layer { context in
    rotated(context, degrees: -16, offset: CGPoint(x: 14, y: -34)) {
        cardShape(context)
        context.setFillColor(color(0xBFF3E4))
        context.fillPath()
    }
}

// Front card: brand teal with an abstract portrait and text lines in white.
let frontCard = layer { context in
    rotated(context, degrees: -6, offset: CGPoint(x: -28, y: 76)) {
        context.saveGState()
        cardShape(context)
        context.clip()
        let gradient = CGGradient(colorsSpace: space, colors: [color(0x34E3B9), color(0x0C9C7A)] as CFArray,
                                  locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: cardRect.minY),
                                   end: CGPoint(x: 512, y: cardRect.maxY), options: [])
        context.restoreGState()
        context.setFillColor(color(0xFFFFFF, 0.95))
        let photo = CGRect(x: cardRect.minX + 64, y: cardRect.midY - 92, width: 150, height: 184)
        context.addPath(CGPath(roundedRect: photo, cornerWidth: 30, cornerHeight: 30, transform: nil))
        context.fillPath()
        context.setFillColor(color(0xFFFFFF, 0.85))
        for (index, width) in [250.0, 210.0, 160.0].enumerated() {
            let line = CGRect(x: photo.maxX + 48, y: photo.minY + 22 + Double(index) * 62, width: width, height: 28)
            context.addPath(CGPath(roundedRect: line, cornerWidth: 14, cornerHeight: 14, transform: nil))
            context.fillPath()
        }
    }
}

// Scan beam: a white band of light crossing the front card, fading at both ends.
let beam = layer { context in
    let band = CGRect(x: 140, y: 596, width: 704, height: 30)
    context.saveGState()
    context.addPath(CGPath(roundedRect: band, cornerWidth: 15, cornerHeight: 15, transform: nil))
    context.clip()
    let gradient = CGGradient(colorsSpace: space,
                              colors: [color(0xFFFFFF, 0), color(0xFFFFFF), color(0xFFFFFF), color(0xFFFFFF, 0)] as CFArray,
                              locations: [0, 0.18, 0.82, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: band.minX, y: 0), end: CGPoint(x: band.maxX, y: 0), options: [])
    context.restoreGState()
}

save(backCard, "back-card.png")
save(frontCard, "front-card.png")
save(beam, "beam.png")

// Flat previews on the light and dark fills (the system adds the glass).
for (name, top, bottom) in [("preview-light.png", 0xFAFCFB as UInt32, 0xDDE6E2 as UInt32),
                            ("preview-dark.png", 0x0B0E0D, 0x161B1A)] {
    let preview = layer { context in
        let gradient = CGGradient(colorsSpace: space, colors: [color(top), color(bottom)] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: canvas), options: [])
        for part in [backCard, frontCard, beam] {
            context.saveGState()
            context.translateBy(x: 0, y: canvas)
            context.scaleBy(x: 1, y: -1)
            context.draw(part.makeImage()!, in: CGRect(x: 0, y: 0, width: canvas, height: canvas))
            context.restoreGState()
        }
    }
    save(preview, name)
}
