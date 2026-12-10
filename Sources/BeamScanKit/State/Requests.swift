import Foundation
import BeamScanCore

/// An error shown to the user in an alert: the reason's first sentence is the title, so it says what happened, and the
/// rest (often what to do) is the message.
struct AppError: LocalizedError, Identifiable {
    let id = UUID()
    let title: String
    let message: String

    init(_ error: any Error) {
        let text = error.localizedDescription
        var first: Range<String.Index>?
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .substringNotRequired]) { _, range, _, stop in
            first = range
            stop = true
        }
        let end = first?.upperBound ?? text.endIndex
        title = String(text[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        message = String(text[end...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var errorDescription: String? { title }
    var failureReason: String? { message }
}

/// A finished PDF waiting for the user to pick where it goes (the view shows the save panel).
struct PDFExport: Identifiable {
    let id = UUID()
    let data: Data
    /// Suggested file name without extension.
    let fileName: String
    /// Shown in the status line once saved, e.g. "A4 · 2 pages".
    let summary: String
}

/// A finished PDF waiting to be printed at 100 % (the view runs the print panel).
struct PrintJob: Identifiable {
    let id = UUID()
    let data: Data
    let title: String
}

/// What the open panel is for: one or more images or PDFs (cards, photos or documents, by the current mode),
/// the folder for one PDF per card, or the folder for the scanned photos.
enum ImportRequest: Equatable {
    case files
    case folder
    case photosFolder
    /// The folder for the documents' pages as images, or as one PDF each.
    case documentsFolder
    /// The folder Save PDF saves into from now on, asked once when the sandbox granted only the last file.
    case saveAgainFolder
    /// A PDF that the documents' pages are added to, in a new file.
    case existingPDF
}
