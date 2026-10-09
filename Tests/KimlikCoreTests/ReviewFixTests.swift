import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import KimlikCore

@Suite("ReviewFixes")
struct ReviewFixTests {
    private func make(
        _ host: String, handler: @escaping @Sendable (URLRequest) -> StubProtocol.Reply
    ) -> ESCLClient {
        StubProtocol.install(host: host, handler: handler)
        return ESCLClient(
            baseURL: URL(string: "http://\(host):8080/eSCL")!, requestTimeout: 5, session: StubProtocol.session(),
            sleep: SleepLog().sleeper
        )
    }

    // MARK: Capabilities parsing

    @Test func documentFormatsFromBothElementsAreUsed() {
        let xml = """
        <scan:ScannerCapabilities xmlns:pwg="p" xmlns:scan="s"><scan:Platen><scan:PlatenInputCaps>
        <pwg:DocumentFormat>application/pdf</pwg:DocumentFormat>
        <scan:DocumentFormatExt>image/jpeg</scan:DocumentFormatExt>
        </scan:PlatenInputCaps></scan:Platen></scan:ScannerCapabilities>
        """
        #expect(ScannerCapabilities(xml: xml).documentFormats == ["application/pdf", "image/jpeg"])
    }

    @Test func absurdResolutionsAreIgnoredOrClamped() {
        let huge = """
        <scan:ScannerCapabilities xmlns:scan="s"><scan:Platen><scan:PlatenInputCaps>
        <scan:XResolution>9223372036854775807</scan:XResolution>
        <scan:XResolution>300</scan:XResolution>
        <scan:XResolution>10</scan:XResolution>
        <scan:ResolutionRange><scan:Min>1</scan:Min><scan:Max>9223372036854775807</scan:Max></scan:ResolutionRange>
        <scan:MaxWidth>9223372036854775807</scan:MaxWidth>
        </scan:PlatenInputCaps></scan:Platen></scan:ScannerCapabilities>
        """
        let caps = ScannerCapabilities(xml: huge)
        #expect(caps.platenResolutions.allSatisfy { ScannerCapabilities.plausibleResolutions.contains($0) })
        #expect(caps.platenResolutions.contains(300))
        #expect(caps.maxWidth == ScannerCapabilities.fallback.maxWidth)
        let onlyBogus = ScannerCapabilities(xml: "<Platen><XResolution>9223372036854775807</XResolution></Platen>")
        #expect(onlyBogus.platenResolutions == ScannerCapabilities.fallback.platenResolutions)
        #expect(ScannerCapabilities.fallback.clampedDPI(.min) == 150)
    }

    @Test func hugeNumbersNeverTrapConversions() {
        #expect(Int(saturating: .infinity) == .max)
        #expect(Int(saturating: -.infinity) == .min)
        #expect(Int(saturating: .nan) == 0)
        #expect(Int(saturating: 1e300) == .max)
        #expect(Int(saturating: 12.7) == 12)
        let context = ScanImage.makeContext(width: 8, height: 8)
        let image = context?.makeImage().map { ScanImage(cgImage: $0, dpi: .infinity) }
        #expect(image?.dpi == 72)
        let huge = ScanImage(cgImage: context!.makeImage()!, dpi: 1e300)
        #expect(MultiCard.detectCards(in: huge).isEmpty)
    }

    // MARK: Response limits

    @Test func oversizedXMLBodyIsRejected() async {
        let body = Data(repeating: 0x20, count: ESCLClient.maxXMLBytes + 10)
        let client = make("bigxml.test") { _ in .http(200, [:], body) }
        await #expect(throws: ESCLError.self) { _ = try await client.capabilities() }
    }

    @Test func declaredOversizedContentLengthIsRejectedEarly() async {
        let client = make("biglen.test") { _ in
            .http(200, ["Content-Length": String(ESCLClient.maxXMLBytes + 1)], Data("<x/>".utf8))
        }
        await #expect(throws: ESCLError.self) { _ = try await client.status() }
    }

    @Test func normalSizedBodyStillWorks() async throws {
        let client = make("okxml.test") { _ in .http(200, [:], Data("<pwg:State>Processing</pwg:State>".utf8)) }
        #expect(try await client.status() == .processing)
    }

    // MARK: POST retry

    private static let idleStatus = Data("<pwg:State>Idle</pwg:State>".utf8)

    @Test func lostPostIsRetriedWhenScannerIsIdleWithNoJobs() async throws {
        let jpeg = try Fixture.jpeg()
        let posts = Script([.fail(.networkConnectionLost), .http(201, ["Location": "/eSCL/ScanJobs/1"], Data())])
        let client = make("retryidle.test") { request in
            if request.httpMethod == "POST" { return posts.next() }
            if request.url?.path.hasSuffix("ScannerStatus") == true { return .http(200, [:], Self.idleStatus) }
            return .http(200, ["Content-Type": "image/jpeg"], jpeg)
        }
        _ = try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback)
        #expect(StubProtocol.requests(host: "retryidle.test").filter { $0.httpMethod == "POST" }.count == 2)
    }

    @Test func lostPostIsNotRetriedWhenStatusListsAJob() async {
        let status = Data("""
        <scan:ScannerStatus xmlns:pwg="p" xmlns:scan="s"><pwg:State>Processing</pwg:State>
        <scan:Jobs><scan:JobInfo><pwg:JobUri>/eSCL/ScanJobs/5</pwg:JobUri></scan:JobInfo></scan:Jobs></scan:ScannerStatus>
        """.utf8)
        let client = make("retrybusy.test") { request in
            request.httpMethod == "POST" ? .fail(.networkConnectionLost) : .http(200, [:], status)
        }
        await #expect(throws: ESCLError.self) { _ = try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        #expect(StubProtocol.requests(host: "retrybusy.test").filter { $0.httpMethod == "POST" }.count == 1)
    }

    @Test func idleStatusWithJobUriCountsAsNotProvablyIdle() async {
        let status = Data("""
        <scan:ScannerStatus xmlns:pwg="p" xmlns:scan="s"><pwg:State>Idle</pwg:State>
        <scan:Jobs><scan:JobInfo><pwg:JobUri>/eSCL/ScanJobs/2</pwg:JobUri></scan:JobInfo></scan:Jobs></scan:ScannerStatus>
        """.utf8)
        let client = make("retryjob.test") { request in
            request.httpMethod == "POST" ? .fail(.networkConnectionLost) : .http(200, [:], status)
        }
        await #expect(throws: ESCLError.self) { _ = try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        #expect(StubProtocol.requests(host: "retryjob.test").filter { $0.httpMethod == "POST" }.count == 1)
    }

    @Test func previewIntentIsSentOnlyWhenOffered() throws {
        let url = try #require(
            Bundle.module.url(forResource: "ScannerCapabilities", withExtension: "xml", subdirectory: "Fixtures/HP")
        )
        let caps = ScannerCapabilities(xml: try String(contentsOf: url, encoding: .utf8))
        #expect(caps.intents.contains("Preview"))
        #expect(caps.uuid != nil && caps.platenResolutions.contains(1200))
        let preview = ESCLClient.jobXML(dpi: 75, color: .color, capabilities: caps, isPreview: true)
        #expect(preview.contains("<scan:Intent>Preview</scan:Intent>"))
        #expect(!ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps).contains("Intent"))
        #expect(ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps, intent: .photo).contains("<scan:Intent>Photo</scan:Intent>"))
        #expect(!ESCLClient.jobXML(dpi: 300, color: .color, capabilities: .fallback, intent: .photo).contains("Intent"))
        #expect(!ESCLClient.jobXML(dpi: 75, color: .color, capabilities: .fallback, isPreview: true).contains("Intent"))
    }

    /// Real HP status: an idle scanner still lists its finished jobs, which must not block the retry.
    @Test func finishedJobsDoNotCountAsActive() {
        let xml = """
        <scan:ScannerStatus xmlns:pwg="p" xmlns:scan="s"><pwg:State>Idle</pwg:State><scan:Jobs>
        <scan:JobInfo><pwg:JobUri>/eSCL/ScanJobs/a</pwg:JobUri><pwg:JobState>Completed</pwg:JobState></scan:JobInfo>
        <scan:JobInfo><pwg:JobUri>/eSCL/ScanJobs/b</pwg:JobUri><pwg:JobState>Canceled</pwg:JobState></scan:JobInfo>
        <scan:JobInfo><pwg:JobUri>/eSCL/ScanJobs/c</pwg:JobUri><pwg:JobState>Processing</pwg:JobState></scan:JobInfo>
        </scan:Jobs></scan:ScannerStatus>
        """
        #expect(ScannerStatus(xml: xml).jobURIs == ["/eSCL/ScanJobs/c"])
    }

    @Test func lostPostRetriesAreBoundedEvenWhenScannerStaysIdle() async {
        let client = make("retryloop.test") { request in
            request.httpMethod == "POST" ? .fail(.networkConnectionLost) : .http(200, [:], Self.idleStatus)
        }
        await #expect(throws: ESCLError.self) { _ = try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        let posts = StubProtocol.requests(host: "retryloop.test").filter { $0.httpMethod == "POST" }.count
        #expect(posts == 1 + ESCLClient.lostPostRetries)
    }

    // MARK: ID-card size mode

    @Test func idCardModeScalesTheCardNotItsMargin() throws {
        let margin = 2 * ScanTuning.cardMarginMillimetres
        let image = CGSize(width: CardGeometry.id1LongSide + margin, height: CardGeometry.id1ShortSide + margin)
        let measured = CGSize(width: CardGeometry.id1LongSide, height: CardGeometry.id1ShortSide)
        let explicit = PageLayout(
            cards: [[image]], arrangement: .sideBySide, sizeMode: .idCard, cardSizes: [[measured]]
        )
        let inferred = PageLayout(cards: [[image]], arrangement: .sideBySide, sizeMode: .idCard)
        for layout in [explicit, inferred] {
            let frame = try #require(layout.frames.first)
            // The image keeps its real size, so the card inside it prints at exactly 85.6 mm.
            #expect(abs(frame.width - image.width) < 0.01)
        }
    }

    @Test func idCardModeMeasuredSizeWinsAndOtherImagesAreUnchanged() throws {
        // A tilted card with a retry margin: only the measured size tells the card from the glass around it.
        let image = CGSize(width: 95, height: 62)
        let layout = PageLayout(
            cards: [[image]], arrangement: .sideBySide, sizeMode: .idCard, cardSizes: [[CGSize(width: 85.6, height: 54)]]
        )
        #expect(abs(try #require(layout.frames.first).width - 95) < 0.01)
        // Without a measurement or the margin signature the whole image is the document (previous behaviour).
        let plain = PageLayout(cards: [[CGSize(width: 100, height: 70)]], arrangement: .sideBySide, sizeMode: .idCard)
        #expect(abs(try #require(plain.frames.first).width - CardGeometry.id1LongSide) < 0.01)
    }

    @Test func pagePlanForwardsCardSizesPerPage() throws {
        let image = CGSize(width: 89.6, height: 58)
        let cards = Array(repeating: [image, image], count: 5)
        let measured = Array(repeating: [CGSize?](repeating: CGSize(width: 85.6, height: 54), count: 2), count: 5)
        let plan = PagePlan(cards: cards, arrangement: .automatic, sizeMode: .idCard, overflow: .newPage, cardSizes: measured)
        #expect(plan.pages.count >= 2)
        #expect(plan.cardCounts.reduce(0, +) == 5)
    }

    // MARK: EXIF orientation

    private struct Pixel {
        var red: UInt8, green: UInt8, blue: UInt8
    }

    /// Upright target pixel colours are a function of the display coordinate, so any wrong transform shows.
    private static func color(_ column: Int, _ row: Int) -> Pixel {
        Pixel(red: UInt8(30 + column * 40), green: UInt8(30 + row * 40), blue: 200)
    }

    private static func pixels(of image: CGImage) -> [[Pixel]] {
        let width = image.width, height = image.height
        var raw = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &raw, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<height).map { row in
            (0..<width).map { column in
                let base = (row * width + column) * 4
                return Pixel(red: raw[base], green: raw[base + 1], blue: raw[base + 2])
            }
        }
    }

    @Test(arguments: 1...8)
    func allEXIFOrientationsComeOutUpright(orientation: Int) throws {
        let upright = (width: 4, height: 2)
        // Where stored pixel (x, y) of a W x H image lands in the upright image (EXIF spec table).
        let (storedW, storedH) = orientation >= 5 ? (upright.height, upright.width) : upright
        func display(_ x: Int, _ y: Int) -> (Int, Int) {
            switch orientation {
            case 2: (storedW - 1 - x, y)
            case 3: (storedW - 1 - x, storedH - 1 - y)
            case 4: (x, storedH - 1 - y)
            case 5: (y, x)
            case 6: (storedH - 1 - y, x)
            case 7: (storedH - 1 - y, storedW - 1 - x)
            case 8: (y, storedW - 1 - x)
            default: (x, y)
            }
        }
        var raw = [UInt8](repeating: 255, count: storedW * storedH * 4)
        for y in 0..<storedH {
            for x in 0..<storedW {
                let (shownX, shownY) = display(x, y)
                let pixel = Self.color(shownX, shownY)
                let base = (y * storedW + x) * 4
                raw[base] = pixel.red
                raw[base + 1] = pixel.green
                raw[base + 2] = pixel.blue
            }
        }
        let stored = try #require(raw.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: storedW, height: storedH, bitsPerComponent: 8, bytesPerRow: storedW * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.makeImage()
        })
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.tiff" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, stored, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        let loaded = try ImageLoader.load(data as Data)
        #expect(loaded.cgImage.width == upright.width && loaded.cgImage.height == upright.height)
        let result = Self.pixels(of: loaded.cgImage)
        for y in 0..<upright.height {
            for x in 0..<upright.width {
                let expected = Self.color(x, y), got = result[y][x]
                let close = abs(Int(got.red) - Int(expected.red)) <= 2 && abs(Int(got.green) - Int(expected.green)) <= 2
                #expect(close, "orientation \(orientation) at \(x),\(y)")
            }
        }
    }
}
