import Foundation
import BeamScanCore

/// What Documents and Photos are saved as: PDF pages, or one image file per page or photo.
enum SaveFormat: String, CaseIterable, Identifiable, Sendable {
    case pdf, jpeg, tiff

    var id: Self { self }
    /// Format name as shown in the picker; the same in every language.
    var title: String {
        switch self {
        case .pdf: "PDF"
        case .jpeg: "JPEG"
        case .tiff: "TIFF"
        }
    }
    /// The image format, nil for PDF.
    var imageFormat: PhotoFormat? {
        switch self {
        case .pdf: nil
        case .jpeg: .jpeg
        case .tiff: .tiff
        }
    }
    var fileExtension: String { imageFormat?.fileExtension ?? "pdf" }
}

extension OutputSettings {
    /// One page per image on the chosen paper, at real size or filling it: Documents and Photos as PDF.
    func pages(for images: [ScanImage]) -> [OutputPage] {
        let (paper, fills) = (paper.size, fillsPage)
        return images.map { OutputPage(layout: Documents.layout(for: $0, page: paper, fillsPage: fills), images: [$0]) }
    }
}

/// Writes files into a folder the user chose, for Documents and Photos.
@MainActor
enum FolderWriter {
    /// Writes `count` files into `folder`, named by `name(number)` from 1 on and skipping every name already there, so
    /// nothing is overwritten. Each file is written under a hidden name and then moved into place, so no half-written
    /// file is left. Says on `board` what was saved and what was not; returns the files written.
    static func write(
        count: Int, in folder: URL, board: StatusBoard, name: (Int) -> String, write: (Int, URL) async throws -> Void
    ) async -> [URL] {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        var names: [String] = []
        var number = 1
        while names.count < count {
            let candidate = name(number)
            if !FileManager.default.fileExists(atPath: folder.appending(path: candidate).path) { names.append(candidate) }
            number += 1
        }
        var written: [URL] = []
        var failures: [String] = []
        for (index, name) in names.enumerated() {
            let target = folder.appending(path: name)
            let partial = folder.appending(path: ".\(UUID().uuidString).part")
            do {
                try await write(index, partial)
                try FileManager.default.moveItem(at: partial, to: target)
                written.append(target)
            } catch {
                try? FileManager.default.removeItem(at: partial)
                failures.append(name)
                if error is CancellationError { break }
            }
        }
        if !written.isEmpty { board.report(loc("Saved: \(written.map(\.lastPathComponent).formatted(.list(type: .and)))")) }
        if !failures.isEmpty {
            board.warning = loc("Not saved: \(failures.formatted(.list(type: .and)))")
            if written.isEmpty { board.report(loc("Saving failed.")) }
        }
        return written
    }
}
