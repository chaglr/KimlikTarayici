import Foundation
import Testing
@testable import BeamScanCore

// Behaviour: a drop or open keeps only regular files of an accepted type, each within the size limit, up to a count.
// Module: BeamScanCore, InputFileTypes.admitted. Existing tests: InputFileTests.swift (page limit of PDFs).
// Instruction: "devam et".

@Test func admissionSkipsFoldersLargeFilesAndExtraFiles() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "admit-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let small = folder.appending(path: "small.png"), large = folder.appending(path: "large.png")
    let third = folder.appending(path: "third.png"), inner = folder.appending(path: "inside.png")
    try Data(repeating: 1, count: 5).write(to: small)
    try Data(repeating: 1, count: 50).write(to: large)
    try Data(repeating: 1, count: 5).write(to: third)
    try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)

    #expect(InputFileTypes.admitted([inner, large, small, third], maxCount: 1, maxFileBytes: 10) == [small])
    #expect(InputFileTypes.admitted([inner, large, small, third], maxCount: 2, maxFileBytes: 10) == [small, third])
}
