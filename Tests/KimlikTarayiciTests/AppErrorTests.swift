import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

// The alert's title is the reason's first sentence and its message the rest, so the title says what went wrong.

@Test func appErrorSplitsTheFirstSentenceIntoTheTitle() {
    let error = AppError(DocumentsError.noFeeder)
    let text = DocumentsError.noFeeder.localizedDescription
    #expect(!error.title.isEmpty && !error.message.isEmpty)
    #expect(error.title + " " + error.message == text)
}

@Test func appErrorWithOneSentenceHasNoMessage() {
    struct Failure: LocalizedError { var errorDescription: String? { "The scanner is busy." } }
    let error = AppError(Failure())
    #expect(error.title == "The scanner is busy.")
    #expect(error.message.isEmpty)
}
