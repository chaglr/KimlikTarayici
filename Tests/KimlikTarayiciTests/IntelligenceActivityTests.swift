import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func finishMarksUnfinishedStepsFailed() {
    let activity = IntelligenceActivity()
    let token = UUID()
    let cardID = UUID()
    var trace = RecognitionTrace()
    trace.record(.visionOCR, state: .done)
    trace.record(.mrzParse, state: .running)

    activity.begin(token, cardID: cardID)
    activity.update(token, trace: trace)
    #expect(activity.isRecognizing(cardID))

    activity.finish(token)
    #expect(!activity.isWorking)
    #expect(!activity.isRecognizing(cardID))
    #expect(activity.lastTrace[.visionOCR].state == .done)
    #expect(activity.lastTrace[.mrzParse].state == .failed)
}

@MainActor
@Test func forgetClearsOnlyTheRemovedCardsTrace() {
    let activity = IntelligenceActivity()
    let token = UUID()
    let cardID = UUID()
    var trace = RecognitionTrace()
    trace.record(.visionOCR, state: .done)

    activity.begin(token, cardID: cardID)
    activity.update(token, trace: trace)
    activity.finish(token)

    activity.forget(UUID())
    #expect(activity.lastTrace[.visionOCR].state == .done)

    activity.forget(cardID)
    #expect(activity.lastTrace[.visionOCR].state == .skipped)
}

@MainActor
@Test func updateIgnoresUnknownToken() {
    let activity = IntelligenceActivity()
    var trace = RecognitionTrace()
    trace.record(.modelClassify, state: .running)
    activity.update(UUID(), trace: trace)
    #expect(!activity.isWorking)
}
