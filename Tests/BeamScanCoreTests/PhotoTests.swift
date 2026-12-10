import CoreGraphics
import Foundation
import ImageIO
@testable import BeamScanCore
import Testing

/// A photo on the glass: centre and size in millimetres (top-left origin), and its tilt.
private struct PhotoPlacement {
    let x: Double, y: Double, width: Double, height: Double, degrees: Double
}

/// Old photographs (pale border, sepia picture) drawn at `dpi` on a white lid of `size` millimetres.
private func render(_ photos: [PhotoPlacement], dpi: Double, size: CGSize, dust: Bool = false) -> ScanImage {
    let millimetre = dpi / 25.4
    let width = Int(size.width * millimetre), height = Int(size.height * millimetre)
    let context = ScanImage.makeContext(width: width, height: height)!
    context.setFillColor(gray: 0.99, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for photo in photos {
        context.saveGState()
        context.translateBy(x: photo.x * millimetre, y: Double(height) - photo.y * millimetre)
        context.rotate(by: photo.degrees * .pi / 180)
        let frame = CGRect(
            x: -photo.width * millimetre / 2, y: -photo.height * millimetre / 2,
            width: photo.width * millimetre, height: photo.height * millimetre
        )
        context.setFillColor(red: 0.9, green: 0.87, blue: 0.78, alpha: 1)
        context.fill(frame)
        context.setFillColor(red: 0.55, green: 0.45, blue: 0.35, alpha: 1)
        context.fill(frame.insetBy(dx: 3 * millimetre, dy: 3 * millimetre))
        context.restoreGState()
    }
    if dust {
        context.setFillColor(gray: 0.2, alpha: 1)
        for (x, y) in [(15.0, 280.0), (195.0, 20.0), (120.0, 200.0)] {
            context.fillEllipse(in: CGRect(x: x * millimetre, y: Double(height) - y * millimetre, width: 2, height: 2))
        }
    }
    return ScanImage(cgImage: context.makeImage()!, dpi: dpi)
}

private let a4 = CGSize(width: 210, height: 297)

private func hpCapabilities() throws -> ScannerCapabilities {
    let url = try #require(Bundle.module.url(forResource: "ScannerCapabilities", withExtension: "xml", subdirectory: "Fixtures/HP"))
    return ScannerCapabilities(xml: try String(contentsOf: url, encoding: .utf8))
}

@Suite("Photos mode", .serialized)
struct PhotoTests {
    // MARK: Detection

    /// A small square print, a tilted 10 x 15 cm photo and a landscape 9 x 6 cm photo, plus dust.
    private let mixed = [
        PhotoPlacement(x: 40, y: 35, width: 35, height: 35, degrees: 0),
        PhotoPlacement(x: 140, y: 100, width: 100, height: 150, degrees: 4),
        PhotoPlacement(x: 55, y: 240, width: 90, height: 60, degrees: -3)
    ]

    @Test func findsPhotosOfDifferentSizesInReadingOrder() {
        let preview = render(mixed, dpi: 75, size: a4, dust: true)
        let rects = PhotoScan.detectPhotos(in: preview)
        #expect(rects.count == 3)
        let millimetre = 75 / 25.4
        for (rect, photo) in zip(rects, mixed) {
            #expect(abs(rect.midX / millimetre - photo.x) < 3)
            #expect(abs(rect.midY / millimetre - photo.y) < 3)
            // The box of a tilted photo is a little larger than the photo, never smaller.
            #expect(rect.width / millimetre >= photo.width - 1 && rect.width / millimetre < photo.width + 15)
            #expect(rect.height / millimetre >= photo.height - 1 && rect.height / millimetre < photo.height + 15)
        }
    }

    @Test func sizeLimitsAreAParameter() {
        let preview = render(mixed, dpi: 75, size: a4)
        let noSmallPrints = PhotoSizeLimits(minimumSide: 45, maximumLongSide: 305, maximumShortSide: 218)
        #expect(PhotoScan.detectPhotos(in: preview, limits: noSmallPrints).count == 2)
        let onlySmall = PhotoSizeLimits(minimumSide: 25, maximumLongSide: 80, maximumShortSide: 80)
        let small = PhotoScan.detectPhotos(in: preview, limits: onlySmall)
        #expect(small.count == 1)
        #expect(abs((small.first?.midX ?? 0) / (75 / 25.4) - 40) < 3)
    }

    @Test func anA4PhotoIsStillOnePhoto() {
        let preview = render([PhotoPlacement(x: 105, y: 148, width: 200, height: 285, degrees: 0)], dpi: 75, size: a4)
        #expect(PhotoScan.detectPhotos(in: preview).count == 1)
    }

    @Test func emptyGlassHasNoPhotos() {
        #expect(PhotoScan.detectPhotos(in: render([], dpi: 75, size: a4, dust: true)).isEmpty)
    }

    // MARK: Regions and resolution

    @Test func eachPhotoIsScannedAloneAtTheHighestResolution() throws {
        let caps = try hpCapabilities()
        let preview = render(mixed, dpi: 75, size: a4)
        let rects = PhotoScan.detectPhotos(in: preview)
        let jobs = PhotoScan.jobs(for: rects, previewDPI: preview.dpi, capabilities: caps)
        #expect(jobs.count == 3)
        #expect(jobs.allSatisfy { $0.dpi == 1200 })
        let unitsPerMillimetre = Units.esclUnitsPerInch / Units.millimetresPerInch
        for (job, photo) in zip(jobs, mixed) {
            let region = try #require(job.region)
            // The region covers the whole photo plus padding.
            #expect(region.minX <= (photo.x - photo.width / 2) * unitsPerMillimetre)
            #expect(region.maxX >= (photo.x + photo.width / 2) * unitsPerMillimetre)
            #expect(region.minY <= (photo.y - photo.height / 2) * unitsPerMillimetre)
            #expect(region.maxY >= (photo.y + photo.height / 2) * unitsPerMillimetre)
            // A 1200 dpi region at 10 x 15 cm is about 4700 x 7100 px: within the decoder's limits.
            #expect(PhotoScan.pixelCount(of: region, dpi: job.dpi) < Double(ImageLoader.maxPixelCount))
        }
    }

    @Test func noPhotoScansTheWholeGlassAt600() throws {
        let jobs = PhotoScan.jobs(for: [], previewDPI: 75, capabilities: try hpCapabilities())
        #expect(jobs == [PhotoScanJob(region: nil, dpi: 600, previewRect: nil)])
        let lowEnd = ScannerCapabilities(version: "2.0", platenResolutions: [150, 300], maxWidth: 2480, maxHeight: 3508)
        #expect(PhotoScan.jobs(for: [], previewDPI: 75, capabilities: lowEnd).first?.dpi == 300)
    }

    @Test func resolutionStaysWithinThePixelLimit() {
        let caps = ScannerCapabilities(version: "2.0", platenResolutions: [300, 600, 1200, 2400], maxWidth: 2480, maxHeight: 3508)
        let wholeGlass = CGRect(x: 0, y: 0, width: 620, height: 877)
        // A4 at 2400 dpi would be about 570 MP; 1200 dpi (about 143 MP) fits.
        #expect(PhotoScan.jobs(for: [wholeGlass], previewDPI: 75, capabilities: caps).first?.dpi == 1200)
        let small = CGRect(x: 100, y: 100, width: 120, height: 150)
        #expect(PhotoScan.jobs(for: [small], previewDPI: 75, capabilities: caps).first?.dpi == 2400)
    }

    @Test func longScansGetALongerTimeout() {
        #expect(PhotoScan.requestTimeout(forDPI: 1200) == 300)
        #expect(PhotoScan.requestTimeout(forDPI: 600) == PhotoScan.longScanRequestTimeout)
        #expect(PhotoScan.requestTimeout(forDPI: 300) == ESCLClient.stallTimeout)
    }

    // MARK: Cutting out

    @Test func tiltedPhotoIsStraightenedAtFullResolution() throws {
        // A region scan around a 60 x 90 mm photo tilted by 5 degrees.
        let scan = render([PhotoPlacement(x: 40, y: 55, width: 60, height: 90, degrees: 5)], dpi: 300, size: CGSize(width: 80, height: 110))
        let photo = PhotoScan.extractPhoto(from: scan)
        #expect(photo.foundEdges)
        #expect(photo.image.dpi == 300)
        let size = photo.image.sizeInMillimeters
        #expect(abs(size.width - 60) < 1.5)
        #expect(abs(size.height - 90) < 1.5)
        #expect(abs(abs(photo.correctedAngle) - 5) < 0.5)
        // Cutting again along the stored corners gives the same photo: a hand crop starts from what was cut.
        let corners = try #require(photo.corners)
        let again = try #require(Deskew.cutOut(scan, corners: corners)).sizeInMillimeters
        #expect(abs(again.width - size.width) < 1 && abs(again.height - size.height) < 1)
    }

    @Test func blankRegionIsKeptAsScanned() {
        let scan = render([], dpi: 300, size: CGSize(width: 80, height: 110))
        let photo = PhotoScan.extractPhoto(from: scan)
        #expect(!photo.foundEdges)
        #expect(photo.image.pixelSize == scan.pixelSize)
    }

    // MARK: Output

    @Test func fileNamesCarryTheDateAndANumber() {
        let date = Date(timeIntervalSince1970: 1_791_504_000) // 2026-10-09 00:00 UTC
        let utc = TimeZone(identifier: "UTC")!
        #expect(PhotoNaming.dateStamp(date, timeZone: utc) == "2026-10-09")
        #expect(PhotoNaming.fileName(date: date, number: 2, format: .jpeg, timeZone: utc) == "Photo_2026-10-09_2.jpg")
        #expect(PhotoNaming.fileName(date: date, number: 1, format: .tiff, timeZone: utc) == "Photo_2026-10-09_1.tif")
        let taken: Set = ["Photo_2026-10-09_1.jpg", "Photo_2026-10-09_3.jpg"]
        let names = PhotoNaming.uniqueNames(count: 3, date: date, format: .jpeg, timeZone: utc) { taken.contains($0) }
        #expect(names == ["Photo_2026-10-09_2.jpg", "Photo_2026-10-09_4.jpg", "Photo_2026-10-09_5.jpg"])
    }

    @Test(arguments: PhotoFormat.allCases)
    func savedFilesKeepFullSizeAndResolution(format: PhotoFormat) throws {
        let photo = PhotoPlacement(x: 20, y: 20, width: 30, height: 30, degrees: 0)
        let image = render([photo], dpi: 1200, size: CGSize(width: 40, height: 40))
        let data = try #require(image.photoData(format))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect((properties[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue == 1200)
        #expect((properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue == image.cgImage.width)
        #expect((properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue == image.cgImage.height)
        let type = CGImageSourceGetType(source) as String?
        #expect(type == (format == .jpeg ? "public.jpeg" : "public.tiff"))
    }
}
