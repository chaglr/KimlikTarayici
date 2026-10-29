import CoreGraphics
import Foundation
import ImageIO
@testable import KimlikCore
import PDFKit
import Testing

private let idCard = CGSize(width: 85.6, height: 53.98)

/// White A4-ish page at `dpi` with a dark card-sized rectangle near the top-left corner.
private func syntheticScan(dpi: Double = 100, dust: Bool = false) -> ScanImage {
    let width = Int(210 / 25.4 * dpi), height = Int(297 / 25.4 * dpi)
    let context = ScanImage.makeContext(width: width, height: height)!
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(red: 0.2, green: 0.3, blue: 0.5, alpha: 1)
    let card = CGSize(width: idCard.width / 25.4 * dpi, height: idCard.height / 25.4 * dpi)
    context.fill(CGRect(x: 0.1 * Double(width), y: Double(height) * 0.8 - card.height, width: card.width, height: card.height))
    if dust {
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: Double(width) * 0.6, y: Double(height) * 0.1, width: dpi / 25, height: dpi / 25))
    }
    return ScanImage(cgImage: context.makeImage()!, dpi: dpi)
}

@Suite("Page layout")
struct PageLayoutTests {
    /// Regression: two columns of margined cards were 1.2 mm wider than A4 with the full gap, so every
    /// document went on its own page.
    @Test func stackedMarginedCardsShareAPageInTwoColumns() {
        let margin = 2 * ScanTuning.cardMarginMillimetres
        let card = CGSize(width: CardGeometry.id1LongSide + margin, height: CardGeometry.id1ShortSide + margin)
        do {
            let plan = PagePlan(cards: Array(repeating: [card, card], count: 6), arrangement: .stacked)
            #expect(plan.cardCounts == [4, 2])
            #expect(plan.pages.allSatisfy { $0.scale == 1 })
            let frames = plan.pages[0].frames
            let printable = PageLayout.defaultMargin - 0.001...PageLayout.a4.width - PageLayout.defaultMargin + 0.001
            #expect(frames.allSatisfy { printable.contains($0.minX) && printable.contains($0.maxX) })
            #expect(frames[2].minX > frames[0].maxX)  // second document in the right column
        }
    }

    @Test func automaticPutsIDCardsSideBySide() {
        let layout = PageLayout(sizes: [idCard, idCard], arrangement: .automatic)
        #expect(layout.arrangement == .sideBySide)
        #expect(layout.frames[0].maxX < layout.frames[1].minX)
        #expect(abs(layout.frames[0].width - 85.6) < 0.01)
    }

    @Test func automaticStacksWideDocuments() {
        let passport = CGSize(width: 125, height: 88)
        let layout = PageLayout(sizes: [passport, passport], arrangement: .automatic)
        #expect(layout.arrangement == .stacked)
        #expect(layout.frames[0].maxY < layout.frames[1].minY)
        #expect(abs(layout.frames[0].width - 125) < 0.01)
    }

    @Test func stackedIsHorizontallyCentred() {
        let layout = PageLayout(sizes: [idCard, idCard], arrangement: .stacked)
        #expect(abs(layout.frames[0].midX - 105) < 0.01)
        #expect(abs(layout.frames[1].midX - 105) < 0.01)
    }

    @Test func oversizedItemsShrinkToFitPage() {
        let page = CGSize(width: 210, height: 297)
        let layout = PageLayout(sizes: [page, page], arrangement: .sideBySide)
        for frame in layout.frames {
            #expect(frame.minX >= 10 - 0.01 && frame.maxX <= 200 + 0.01)
            #expect(frame.minY >= 10 - 0.01 && frame.maxY <= 287 + 0.01)
        }
    }

    @Test func fourCardsStackWithBacksOnTheRightAtRealSize() {
        let cards = Array(repeating: [idCard, idCard], count: 4)
        let layout = PageLayout(cards: cards, arrangement: .automatic)
        #expect(layout.arrangement == .sideBySide)
        #expect(layout.frames.count == 8)
        for row in 0..<4 {
            let front = layout.frames[row * 2], back = layout.frames[row * 2 + 1]
            #expect(front.maxX < back.minX, "back is to the right of front")
            #expect(abs(front.midY - back.midY) < 0.01, "front and back share a row")
            #expect(abs(front.width - 85.6) < 0.01, "four ID cards fit at real size")
            if row > 0 { #expect(layout.frames[(row - 1) * 2].maxY < front.minY, "rows go downwards") }
        }
        #expect(layout.frames.allSatisfy { $0.minY >= 10 && $0.maxY <= 287 })
    }

    @Test func frontAndBackSitFlushSideBySide() {
        // Front and back measured a little differently, as real scans are.
        let layout = PageLayout(
            cards: [[CGSize(width: 89.6, height: 58.0), CGSize(width: 90.4, height: 58.9)]],
            arrangement: .sideBySide
        )
        let front = layout.frames[0], back = layout.frames[1]
        #expect(abs(back.minX - front.maxX - 3) < 0.01, "fixed 3 mm gap between front and back")
        #expect(abs(front.minY - back.minY) < 0.01, "top edges line up")
    }

    @Test func mixedCardsAlignColumnsAndShrinkWhenTooMany() {
        let passport = CGSize(width: 125, height: 88)
        let cards: [[CGSize]] = [[idCard, idCard], [idCard], Array(repeating: idCard, count: 2)]
        let layout = PageLayout(cards: cards, arrangement: .sideBySide)
        #expect(abs(layout.frames[0].minX - layout.frames[3].minX) < 0.01, "front column aligned")
        #expect(abs(layout.frames[2].midX - 105) < 0.01, "single-sided card centred")

        let crowded = PageLayout(cards: Array(repeating: [passport, passport], count: 4), arrangement: .automatic)
        #expect(crowded.frames.allSatisfy { $0.minX >= 9.99 && $0.maxX <= 200.01 && $0.minY >= 9.99 && $0.maxY <= 287.01 })
    }

    @Test func cardsAreFurtherApartThanTheirSides() {
        let cards = Array(repeating: [idCard, idCard], count: 3)
        let rows = PageLayout(cards: cards, arrangement: .sideBySide).frames
        let sideGap = rows[1].minX - rows[0].maxX, cardGap = rows[2].minY - rows[0].maxY
        #expect(cardGap >= sideGap * 3, "a card's back is clearly closer to its front than to the next card")
    }

    @Test func stackedUsesTwoColumnsWithBackUnderFront() {
        let cards = Array(repeating: [idCard, idCard], count: 4)
        let layout = PageLayout(cards: cards, arrangement: .stacked)
        #expect(layout.arrangement == .stacked)
        #expect(layout.frames.count == 8)
        let first = Array(layout.frames[0...1]), second = Array(layout.frames[2...3]), third = Array(layout.frames[4...5])
        #expect(abs(first[0].midX - first[1].midX) < 0.01, "back sits under its front")
        #expect(first[1].minY - first[0].maxY < 4, "front and back close together")
        #expect(first[0].maxX < second[0].minX, "second card in the right column")
        #expect(abs(first[0].minY - second[0].minY) < 0.01, "first row lines up")
        #expect(third[0].minY - first[1].maxY >= 10, "next row of cards clearly apart")
        #expect(abs(layout.frames[0].width - 85.6) < 0.01, "four ID cards fit at real size")
        #expect(layout.frames.allSatisfy { $0.minX >= 10 && $0.maxX <= 200 && $0.minY >= 10 && $0.maxY <= 287 })
    }

    @Test func moreThanFourCardsGoOnTheNextPageAtRealSize() {
        let cards = Array(repeating: [idCard, idCard], count: 6)
        let plan = PagePlan(cards: cards, arrangement: .automatic)
        #expect(plan.cardCounts == [4, 2])
        #expect(plan.pages.allSatisfy { $0.scale == 1 })
        #expect(plan.split(cards).map(\.count) == [8, 4])
    }
}

@Suite("Images", .serialized)
struct ImageTests {
    @Test func physicalSizeFollowsDPI() {
        let image = syntheticScan(dpi: 100)
        #expect(abs(image.sizeInMillimeters.width - 210) < 0.5)
    }

    @Test func rotationSwapsDimensionsAndKeepsDPI() throws {
        let image = syntheticScan()
        let rotated = try #require(image.rotatedClockwise())
        #expect(rotated.pixelSize == CGSize(width: image.pixelSize.height, height: image.pixelSize.width))
        #expect(rotated.dpi == image.dpi)
    }

    @Test(arguments: [100.0, 300.0])
    func autoCropFindsCard(dpi: Double) throws {
        let image = syntheticScan(dpi: dpi)
        let rect = try #require(AutoCrop.detectCard(in: image))
        let card = try #require(image.cropped(to: rect))
        #expect(abs(card.sizeInMillimeters.width - idCard.width) < 3)
        #expect(abs(card.sizeInMillimeters.height - idCard.height) < 3)
    }

    @Test func contentBoundsFallbackFindsCard() throws {
        let image = syntheticScan()
        let rect = try #require(AutoCrop.contentBounds(in: image))
        #expect(abs(rect.width / image.dpi * 25.4 - idCard.width) < 3)
    }

    @Test func dustElsewhereOnGlassIsIgnored() throws {
        let image = syntheticScan(dpi: 300, dust: true)
        let rect = try #require(AutoCrop.detectCard(in: image))
        #expect(abs(rect.height / image.dpi * 25.4 - idCard.height) < 3)
        #expect(abs(rect.width / image.dpi * 25.4 - idCard.width) < 3)
    }

    @Test func cardPushedIntoCornerIsReported() throws {
        let image = syntheticScan(dpi: 75)
        let inside = try #require(AutoCrop.detectCard(in: image))
        #expect(AutoCrop.touchedEdges(inside, of: image).isEmpty)
        #expect(!AutoCrop.touchedEdges(CGRect(x: 0, y: 0, width: 250, height: 160), of: image).isEmpty)
        #expect(AutoCrop.touchedEdges(CGRect(x: 0, y: 300, width: 250, height: 160), of: image) == [.left])
        #expect(AutoCrop.touchedEdges(inside, of: image).isEmpty)
    }

    @Test(arguments: [0.0, 9.3, 30.0, -44.0])
    func previewRegionKeepsTiltedCardCorners(degrees: Double) throws {
        // 75 dpi preview of the glass with a tilted card; its sharp tips hold very few pixels.
        let dpi = 75.0, width = 620, height = 877
        let context = ScanImage.makeContext(width: width, height: height)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 300, y: 500)
        context.rotate(by: degrees * .pi / 180)
        // Like the real licence: a pale body (just darker than the lid) with the print well inside the edge.
        let card = CGSize(width: 85.6 / 25.4 * dpi, height: 53.98 / 25.4 * dpi)
        context.setFillColor(red: 0.88, green: 0.93, blue: 0.9, alpha: 1)
        context.fill(CGRect(x: -card.width / 2, y: -card.height / 2, width: card.width, height: card.height))
        context.setFillColor(red: 0.35, green: 0.35, blue: 0.6, alpha: 1)
        context.fill(CGRect(x: -card.width / 2 + 15, y: -card.height / 2 + 15, width: card.width - 30, height: card.height - 30))
        let preview = ScanImage(cgImage: context.makeImage()!, dpi: dpi)

        let found = try #require(AutoCrop.detectCard(in: preview))
        let region = ESCLClient.region(forPixelRect: found, dpi: dpi)
        let scanned = CGRect(x: region.minX / 4, y: region.minY / 4, width: region.width / 4, height: region.height / 4)
        // Exact card bounds in preview pixels (top-left origin).
        let radians = abs(degrees) * .pi / 180
        let extent = CGSize(
            width: card.width * cos(radians) + card.height * sin(radians),
            height: card.width * sin(radians) + card.height * cos(radians)
        )
        let truth = CGRect(x: 300 - extent.width / 2, y: Double(height) - 500 - extent.height / 2,
                           width: extent.width, height: extent.height)
        #expect(scanned.insetBy(dx: -0.5, dy: -0.5).contains(truth), "region \(scanned) must hold card \(truth)")
    }

    @Test func densestRunSkipsIsolatedSpikes() {
        let counts = [0, 9, 0, 0, 0, 0, 5, 6, 7, 0, 6, 0, 0, 0, 0, 0]
        #expect(AutoCrop.densestRun(counts, minimum: 1, maxGap: 1) == 6...10)
    }

    @Test func jpegRoundTripKeepsDPI() throws {
        let image = syntheticScan(dpi: 150)
        let loaded = try ImageLoader.load(try #require(image.jpegData()))
        #expect(loaded.dpi == 150)
        #expect(loaded.pixelSize == image.pixelSize)
    }
}

/// Per-pixel random colour noise: compresses badly, so it exercises the size budget.
private func noiseImage(width: Int, height: Int, dpi: Double) -> ScanImage {
    var generator = SystemRandomNumberGenerator()
    let bytes = (0..<(width * height * 4)).map { _ in UInt8.random(in: 0...255, using: &generator) }
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
    )!
    return ScanImage(cgImage: image, dpi: dpi)
}

@Suite("PDF")
struct PDFTests {
    @Test func pdfStaysWithinSizeLimitAndKeepsPhysicalSize() throws {
        let side = noiseImage(width: 2000, height: 1260, dpi: 600)
        let layout = PageLayout(sizes: [side.sizeInMillimeters, side.sizeInMillimeters], arrangement: .automatic)
        let url = FileManager.default.temporaryDirectory.appending(path: "idscan-size-\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write([side, side], layout: layout, to: url, limit: .oneMB)
        let bytes = try #require(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        #expect(bytes <= 1_000_000)
        #expect(bytes > 0)
    }

    @Test func qualitySearchFillsBudget() throws {
        let image = noiseImage(width: 400, height: 300, dpi: 300)
        let high = try #require(image.jpegData(quality: 0.95)).count
        let low = try #require(image.jpegData(quality: 0.6)).count
        let budget = (high + low) / 2
        let data = try #require(PDFComposer.encode(image, budget: budget))
        #expect(data.count <= budget)
        #expect(Double(data.count) > Double(budget) * 0.8)
    }

    @Test func smallImagesAreNotDegraded() throws {
        let card = syntheticScan(dpi: 300)
        let unlimited = try #require(PDFComposer.encode(card, budget: nil))
        let limited = try #require(PDFComposer.encode(card, budget: 2_000_000))
        #expect(unlimited == limited)
    }

    @Test func scalingKeepsPhysicalSize() throws {
        let image = syntheticScan(dpi: 600)
        let half = try #require(image.scaled(by: 0.5))
        #expect(abs(half.sizeInMillimeters.width - image.sizeInMillimeters.width) < 0.5)
    }

    @Test func writesSingleA4Page() throws {
        let card = try #require(syntheticScan().cropped(to: CGRect(x: 0, y: 0, width: 337, height: 213)))
        let layout = PageLayout(sizes: [card.sizeInMillimeters, card.sizeInMillimeters], arrangement: .automatic)
        let url = FileManager.default.temporaryDirectory.appending(path: "idscan-test-\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write([card, card], layout: layout, to: url)
        let document = try #require(CGPDFDocument(url as CFURL))
        #expect(document.numberOfPages == 1)
        let box = try #require(document.page(at: 1)).getBoxRect(.mediaBox)
        #expect(abs(box.width - 595.28) < 0.5 && abs(box.height - 841.89) < 0.5)
    }

    @Test func blackAndWhiteIsSingleChannelAndFitsBudget() throws {
        let side = noiseImage(width: 2000, height: 1260, dpi: 600)
        let jpeg = try #require(PDFComposer.encode(side, budget: 200_000, grayscale: true))
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.colorSpace?.numberOfComponents == 1)
        #expect(jpeg.count <= 200_000)
        let layout = PageLayout(sizes: [side.sizeInMillimeters, side.sizeInMillimeters], arrangement: .automatic)
        let url = FileManager.default.temporaryDirectory.appending(path: "idscan-gray-\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write([side, side], layout: layout, to: url, limit: .oneMB, grayscale: true)
        let bytes = try #require(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        #expect(bytes > 0 && bytes <= 1_000_000)
    }

    @Test func passwordEncryptsThePDF() throws {
        let card = syntheticScan()
        let layout = PageLayout(sizes: [card.sizeInMillimeters], arrangement: .stacked)
        let url = FileManager.default.temporaryDirectory.appending(path: "idscan-lock-\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write([card], layout: layout, to: url, password: "s3cret")
        let document = try #require(PDFDocument(url: url))
        #expect(document.isEncrypted && document.isLocked)
        #expect(!document.unlock(withPassword: "wrong"))
        #expect(document.unlock(withPassword: "s3cret"))
        try PDFComposer.write([card], layout: layout, to: url)
        #expect(PDFDocument(url: url)?.isEncrypted == false)
    }

    @Test func rasterizedPDFKeepsPhysicalSize() throws {
        let card = syntheticScan()
        let layout = PageLayout(sizes: [card.sizeInMillimeters], arrangement: .stacked)
        let url = FileManager.default.temporaryDirectory.appending(path: "idscan-test-\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write([card], layout: layout, to: url)
        let loaded = try ImageLoader.load(Data(contentsOf: url), dpi: 100)
        #expect(abs(loaded.sizeInMillimeters.width - 210) < 1)
    }
}

@Suite("eSCL")
struct ESCLTests {
    private let capabilitiesXML = """
    <scan:ScannerCapabilities><pwg:Version>2.63</pwg:Version>
    <scan:Platen><scan:PlatenInputCaps><scan:MaxWidth>2550</scan:MaxWidth><scan:MaxHeight>3508</scan:MaxHeight>
    <scan:XResolution>300</scan:XResolution><scan:XResolution>75</scan:XResolution><scan:XResolution>600</scan:XResolution>
    </scan:PlatenInputCaps></scan:Platen>
    <scan:Adf><scan:XResolution>1200</scan:XResolution><scan:MaxHeight>4200</scan:MaxHeight></scan:Adf>
    </scan:ScannerCapabilities>
    """

    @Test func parsesPlatenCapabilitiesOnly() {
        let caps = ScannerCapabilities(xml: capabilitiesXML)
        #expect(caps.version == "2.63")
        #expect(caps.platenResolutions == [75, 300, 600])
        #expect(caps.maxWidth == 2550 && caps.maxHeight == 3508)
    }

    @Test func jobRequestsPlatenA4AtChosenResolution() {
        let caps = ScannerCapabilities(xml: capabilitiesXML)
        let xml = ESCLClient.jobXML(dpi: 600, color: .gray, capabilities: caps)
        #expect(xml.contains("<pwg:InputSource>Platen</pwg:InputSource>"))
        #expect(xml.contains("<scan:XResolution>600</scan:XResolution>"))
        #expect(xml.contains("<pwg:Width>2480</pwg:Width>"))
        #expect(xml.contains("<scan:ColorMode>Grayscale8</scan:ColorMode>"))
    }

    @Test func parsesScannerState() {
        #expect(ScannerState(statusXML: "<scan:ScannerStatus><pwg:State>Idle</pwg:State></scan:ScannerStatus>") == .idle)
        #expect(ScannerState(statusXML: "<pwg:State> Processing </pwg:State>") == .processing)
        #expect(ScannerState(statusXML: "garbage") == .stopped)
    }

    @Test func webPageUsesPrinterHostWithoutScanPort() {
        let client = ESCLClient(baseURL: URL(string: "http://192.168.1.20:8080/eSCL")!)
        #expect(client.webPageURL?.absoluteString == "http://192.168.1.20/")
    }

    @Test func previewRectBecomesPaddedRegionClippedToGlass() {
        // Card found at 75 dpi in the glass corner: 0,0 252×159 px ≈ 85×54 mm.
        let region = ESCLClient.region(forPixelRect: CGRect(x: 0, y: 0, width: 252, height: 159), dpi: 75)
        #expect(abs(region.width - (1008 + 2 * 3 / 25.4 * 300)) < 0.5)
        let xml = ESCLClient.jobXML(dpi: 600, color: .color, capabilities: .fallback, region: region)
        #expect(xml.contains("<pwg:XOffset>0</pwg:XOffset>"))
        #expect(xml.contains("<pwg:Width>1044</pwg:Width>"))
    }
}

@Suite("App identity")
struct AppIdentityTests {
    @Test func prefixDropsLastPart() {
        #expect(AppIdentity.prefix(of: "local.kimliktarayici.app") == "local.kimliktarayici")
        #expect(AppIdentity.prefix(of: "local.kimliktarayici.ios") == "local.kimliktarayici")
        #expect(AppIdentity.prefix(of: nil) == "local.kimliktarayici")
        #expect(AppIdentity.prefix(of: "nodots") == "local.kimliktarayici")
        #expect(AppIdentity.prefix(of: ".app") == "local.kimliktarayici")
    }
}
