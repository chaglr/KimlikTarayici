import Foundation
import PDFKit

public enum PDFMergeError: LocalizedError, Equatable {
    case locked, unreadable

    public var errorDescription: String? {
        switch self {
        case .locked: loc("This PDF is password-protected. Remove the password in another app, then try again.")
        case .unreadable: loc("The PDF could not be read.")
        }
    }
}

/// Joins two PDFs into a new one; the inputs are only read.
public enum PDFMerge {
    /// The pages of `existing`, then the pages of `appended`. A non-empty `password` encrypts the result.
    public static func combined(_ existing: Data, then appended: Data, password: String = "") throws -> Data {
        guard let base = PDFDocument(data: existing), let extra = PDFDocument(data: appended) else {
            throw PDFMergeError.unreadable
        }
        guard !base.isLocked, !extra.isLocked else { throw PDFMergeError.locked }
        for index in 0..<extra.pageCount {
            guard let page = extra.page(at: index)?.copy() as? PDFPage else { throw PDFMergeError.unreadable }
            base.insert(page, at: base.pageCount)
        }
        let options: [PDFDocumentWriteOption: Any] = password.isEmpty ? [:] : [
            .userPasswordOption: password, .ownerPasswordOption: password
        ]
        guard let data = base.dataRepresentation(options: options) else { throw PDFMergeError.unreadable }
        return data
    }
}
