import CoreGraphics
import CoreText
import Foundation
import PDFKit
import Testing
@testable import BeamScanCore

@Suite(.serialized)
struct SearchablePDFTests {
    /// Vision must run on a dispatch queue, not the cooperative executor.
    @Test func searchableDocumentsAndCards() async throws {
        let files = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[Data], any Error>) in
            DispatchQueue(label: "searchable-pdf-test").async {
                do { continuation.resume(returning: try Self.composePDFs()) } catch { continuation.resume(throwing: error) }
            }
        }
        let pdf = try #require(PDFDocument(data: files[0]))
        #expect(pdf.pageCount == 2)
        for index in 0..<pdf.pageCount {
            let page = try #require(pdf.page(at: index))
            #expect(page.string?.contains(Self.text) == true, "Extracted: \(page.string ?? "<nil>")")
            let selection = try #require(page.selection(for: page.bounds(for: .mediaBox)))
            #expect(selection.string?.contains(Self.text) == true)
        }
        #expect(PDFDocument(data: files[1])?.string?.contains(Self.text) != true)
    }

    @Test func blankImageStillSavesWithOCR() async throws {
        let data = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
            DispatchQueue(label: "searchable-pdf-fallback-test").async {
                do {
                    let context = try #require(ScanImage.makeContext(width: 400, height: 400))
                    context.setFillColor(CGColor(gray: 1, alpha: 1))
                    context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
                    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
                    let url = FileManager.default.temporaryDirectory.appending(path: "blank-\(UUID().uuidString).pdf")
                    defer { try? FileManager.default.removeItem(at: url) }
                    try PDFComposer.write([image], layout: Documents.layout(for: image), to: url, searchable: true)
                    continuation.resume(returning: try Data(contentsOf: url))
                } catch { continuation.resume(throwing: error) }
            }
        }
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount == 1)
        #expect(pdf.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false)
    }

    /// The watermark is burned into the pixels, but the OCR layer is read from the clean image.
    @Test func watermarkStaysOutOfTextLayer() async throws {
        let watermark = "Copy only for the bank"
        let data = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
            DispatchQueue(label: "searchable-pdf-watermark-test").async {
                do {
                    let image = try Self.textImage()
                    let url = FileManager.default.temporaryDirectory.appending(path: "watermark-\(UUID().uuidString).pdf")
                    defer { try? FileManager.default.removeItem(at: url) }
                    try PDFComposer.write([image], layout: Documents.layout(for: image), to: url, searchable: true, watermark: watermark)
                    continuation.resume(returning: try Data(contentsOf: url))
                } catch { continuation.resume(throwing: error) }
            }
        }
        let text = try #require(PDFDocument(data: data)?.string)
        #expect(text.contains(Self.text), "Extracted: \(text)")
        #expect(!text.localizedCaseInsensitiveContains("bank"))
    }

    /// A redacted line is gone from the pixels, so the text layer, read from the same image, cannot hold it.
    @Test func redactedTextStaysOutOfTextLayer() async throws {
        let data = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
            DispatchQueue(label: "searchable-pdf-redact-test").async {
                do {
                    let image = try Self.textImage(lines: ["Alpha visible line", "Bravo secret 4711"])
                    // The second line sits in the lower half (top-left origin).
                    let redacted = try #require(image.redacted([CGRect(x: 0, y: 200, width: 1200, height: 200)]))
                    let url = FileManager.default.temporaryDirectory.appending(path: "redact-\(UUID().uuidString).pdf")
                    defer { try? FileManager.default.removeItem(at: url) }
                    try PDFComposer.write([redacted], layout: Documents.layout(for: redacted), to: url, searchable: true)
                    continuation.resume(returning: try Data(contentsOf: url))
                } catch { continuation.resume(throwing: error) }
            }
        }
        let text = try #require(PDFDocument(data: data)?.string)
        #expect(text.contains("Alpha"), "Extracted: \(text)")
        #expect(!text.contains("Bravo") && !text.contains("4711"), "Extracted: \(text)")
    }

    private static let text = "Searchable document example"

    private static func composePDFs() throws -> [Data] {
        let image = try textImage()
        let url = FileManager.default.temporaryDirectory.appending(path: "searchable-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        _ = try DocumentRecognition.recognizedLines(image)
        let layouts = [
            Documents.layout(for: image),
            PageLayout(cards: [[image.sizeInMillimeters]], arrangement: .automatic)
        ]
        try PDFComposer.write(pages: layouts.map { ([image], $0) }, to: url, searchable: true)
        let searchable = try Data(contentsOf: url)
        try PDFComposer.write([image], layout: layouts[0], to: url, searchable: false)
        return [searchable, try Data(contentsOf: url)]
    }

    private static func textImage(lines: [String] = [text]) throws -> ScanImage {
        let context = try #require(CGContext(
            data: nil, width: 1200, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 400))
        let font = CTFontCreateWithName("Helvetica" as CFString, 56, nil)
        for (index, string) in lines.enumerated() {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
            ]))
            // One line sits in the middle; two take the upper and the lower half.
            context.textPosition = CGPoint(x: 60, y: lines.count == 1 ? 180 : 280 - 200 * index)
            CTLineDraw(line, context)
        }
        return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    }
}
