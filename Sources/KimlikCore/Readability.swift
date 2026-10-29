import CoreGraphics

/// Why a cut card side may be hard to read. Advisory only: it suggests a rescan and never blocks saving.
public enum ReadabilityIssue: Int, Sendable, CaseIterable, Comparable {
    case blur, glare

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Cheap checks on a cut card side, made on a small copy so they cost a few milliseconds.
///
/// Sharpness is the variance of a Laplacian per tile divided by the tile's grey variance, so flat or plain sides
/// (no contrast, no verdict) never read as blurred. Glare counts compact blobs clipped to 255 in every channel that
/// stay inside the card: a white card or the lid's white margin forms one blob reaching the edge and is ignored.
/// Thresholds are deliberately loose so normal scans never warn.
public enum Readability {
    /// Long side of the copy measured; the card's physical size is fixed, so this also fixes the scale in mm.
    static let sampleLongSide = 512
    /// Share cut from every side before measuring: transparent corners and the cut edge are not content.
    static let inset = 0.07
    static let tile = 32
    /// Grey standard deviation (0...255) a tile needs to say anything about sharpness.
    static let minimumTileContrast = 20.0
    static let minimumContrastedTiles = 4
    /// 90th percentile of the per-tile Laplacian-to-grey variance ratio below this reads as blurred. Measured on eight
    /// real 300 dpi cards: sharp 1.15-5.2, Gaussian blur of sigma 2 px 0.045-0.48, sigma 4 px 0.009-0.045.
    static let blurredBelow = 0.05
    /// A glare blob covers at least this share of the measured area, at most `largestGlare`, and fills half its box.
    static let smallestGlare = 0.02
    static let largestGlare = 0.35
    static let minimumBlobFill = 0.5

    public static func issues(of image: ScanImage) -> Set<ReadabilityIssue> {
        guard let sample = Sample(image.cgImage) else { return [] }
        var issues: Set<ReadabilityIssue> = []
        if let score = sharpness(sample), score < blurredBelow { issues.insert(.blur) }
        if glareShare(sample) >= smallestGlare { issues.insert(.glare) }
        return issues
    }

    /// The measured region of a small RGBA copy; pixels with any transparency are left out.
    struct Sample {
        let width: Int, height: Int
        let grey: [Double]
        let opaque: [Bool]
        let clipped: [Bool]

        init?(_ cgImage: CGImage) {
            let scale = min(1, Double(sampleLongSide) / Double(max(cgImage.width, cgImage.height)))
            let fullWidth = max(1, Int(Double(cgImage.width) * scale)), fullHeight = max(1, Int(Double(cgImage.height) * scale))
            let left = Int(Double(fullWidth) * inset), top = Int(Double(fullHeight) * inset)
            width = fullWidth - 2 * left
            height = fullHeight - 2 * top
            guard width >= tile, height >= tile,
                  let context = CGContext(
                      data: nil, width: fullWidth, height: fullHeight, bitsPerComponent: 8, bytesPerRow: fullWidth * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return nil }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: fullWidth, height: fullHeight))
            guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            var grey = [Double](repeating: 0, count: width * height)
            var opaque = [Bool](repeating: false, count: width * height)
            var clipped = [Bool](repeating: false, count: width * height)
            for y in 0..<height {
                for x in 0..<width {
                    let pixel = ((y + top) * fullWidth + x + left) * 4
                    let red = data[pixel], green = data[pixel + 1], blue = data[pixel + 2]
                    let index = y * width + x
                    opaque[index] = data[pixel + 3] == 255
                    grey[index] = 0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue)
                    clipped[index] = opaque[index] && min(red, green, blue) >= 254
                }
            }
            self.grey = grey
            self.opaque = opaque
            self.clipped = clipped
        }
    }

    /// 90th percentile of the tiles' Laplacian-to-grey variance ratio; nil when too few tiles have contrast.
    static func sharpness(_ sample: Sample) -> Double? {
        let width = sample.width
        var ratios: [Double] = []
        for tileY in stride(from: 1, to: sample.height - tile, by: tile) {
            for tileX in stride(from: 1, to: width - tile, by: tile) {
                var count = 0.0, sum = 0.0, squares = 0.0, lapSum = 0.0, lapSquares = 0.0
                for y in tileY..<tileY + tile {
                    for x in tileX..<tileX + tile {
                        let index = y * width + x
                        guard sample.opaque[index], sample.opaque[index - 1], sample.opaque[index + 1],
                              sample.opaque[index - width], sample.opaque[index + width] else { continue }
                        let value = sample.grey[index]
                        let laplacian = 4 * value - sample.grey[index - 1] - sample.grey[index + 1]
                            - sample.grey[index - width] - sample.grey[index + width]
                        count += 1
                        sum += value
                        squares += value * value
                        lapSum += laplacian
                        lapSquares += laplacian * laplacian
                    }
                }
                // Mostly transparent tiles (corners) say nothing.
                guard count >= Double(tile * tile) / 2 else { continue }
                let variance = squares / count - (sum / count) * (sum / count)
                guard variance >= minimumTileContrast * minimumTileContrast else { continue }
                ratios.append((lapSquares / count - (lapSum / count) * (lapSum / count)) / variance)
            }
        }
        guard ratios.count >= minimumContrastedTiles else { return nil }
        return ratios.sorted()[Int(Double(ratios.count - 1) * 0.9)]
    }

    /// Share of the measured area in compact clipped blobs that do not reach its edge.
    static func glareShare(_ sample: Sample) -> Double {
        let width = sample.width, height = sample.height, total = Double(width * height)
        var seen = [Bool](repeating: false, count: width * height)
        var glare = 0
        for start in 0..<seen.count where sample.clipped[start] && !seen[start] {
            var stack = [start], area = 0, touchesEdge = false
            var minX = width, maxX = 0, minY = height, maxY = 0
            seen[start] = true
            while let index = stack.popLast() {
                let x = index % width, y = index / width
                area += 1
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                if x == 0 || y == 0 || x == width - 1 || y == height - 1 { touchesEdge = true }
                for next in [x > 0 ? index - 1 : -1, x < width - 1 ? index + 1 : -1,
                             y > 0 ? index - width : -1, y < height - 1 ? index + width : -1]
                where next >= 0 && sample.clipped[next] && !seen[next] {
                    seen[next] = true
                    stack.append(next)
                }
            }
            let share = Double(area) / total
            let fill = Double(area) / Double((maxX - minX + 1) * (maxY - minY + 1))
            if !touchesEdge, share >= smallestGlare, share <= largestGlare, fill >= minimumBlobFill { glare += area }
        }
        return Double(glare) / total
    }
}
