import Foundation
import Testing
@testable import KimlikTarayici

struct RawScanLogTests {
    @Test func scanFilesGetTheExtensionOfTheirFormat() {
        #expect(RawScanLog.fileExtension(of: Data([0xFF, 0xD8, 0xFF])) == "jpg")
        #expect(RawScanLog.fileExtension(of: Data("%PDF-1.7".utf8)) == "pdf")
        #expect(RawScanLog.fileExtension(of: Data([0x89, 0x50, 0x4E, 0x47, 0x0D])) == "png")
        #expect(RawScanLog.fileExtension(of: Data([1, 2])) == "bin")
    }
}
