import CoreGraphics
import BeamScanCore

extension CGImage {
    /// A copy whose longer side is at most `maxPixelSize` pixels (never upscales; returns `self` when already
    /// small enough). Call once at scan time and keep the result for rail/list thumbnails, instead of
    /// drawing the full-resolution scan at thumbnail size on every redraw.
    func downsampled(maxPixelSize: Int) -> CGImage {
        let longSide = max(width, height)
        guard maxPixelSize > 0, longSide > maxPixelSize else { return self }
        let ratio = Double(maxPixelSize) / Double(longSide)
        let newWidth = max(1, Int((Double(width) * ratio).rounded()))
        let newHeight = max(1, Int((Double(height) * ratio).rounded()))
        let space = colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)
        guard let space,
              let context = CGContext(
                data: nil, width: newWidth, height: newHeight, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) ?? CGContext(
                data: nil, width: newWidth, height: newHeight, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return self }
        context.interpolationQuality = .high
        context.draw(self, in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
        return context.makeImage() ?? self
    }
}

extension ScanImage {
    /// Small copy for thumbnails, see `CGImage.downsampled(maxPixelSize:)`. The DPI is not meaningful for a
    /// thumbnail, so only the pixels are returned.
    func thumbnail(maxPixelSize: Int = 320) -> CGImage {
        cgImage.downsampled(maxPixelSize: maxPixelSize)
    }
}
