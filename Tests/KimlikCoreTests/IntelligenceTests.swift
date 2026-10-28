import Foundation
import Synchronization
import Testing
@testable import KimlikCore

struct IntelligenceTests {
    @Test func policyCombinations() {
        for bits in 0..<16 {
            let enabled = bits & 1 != 0
            let policy = RecognitionPolicy(
                recognizeDocuments: enabled, useAppleIntelligence: bits & 2 != 0,
                suggestFileNames: bits & 4 != 0, warnExpired: bits & 8 != 0
            )
            #expect(policy.recognizeDocuments == enabled)
            #expect(policy.useAppleIntelligence == (enabled && bits & 2 != 0))
            #expect(policy.suggestFileNames == (enabled && bits & 4 != 0))
            #expect(policy.warnExpired == (enabled && bits & 8 != 0))
        }
    }

    @Test func promptFilteringAndLimit() {
        #expect(DocumentRecognition.prompt(["12345", "TITLE", "P<UTO<<<<<<NAME", "Second line", "", "42"]) == "TITLE\nSecond line")
        let long = String(repeating: "a", count: 700)
        #expect(DocumentRecognition.prompt([long, "later"]) == String(long.prefix(600)))
        #expect(DocumentRecognition.prompt(["123", "<<<"]).isEmpty)
        // The MRZ's second line carries numbers and only a few fillers; it must not reach the model either.
        #expect(DocumentRecognition.prompt(["L898902C36UTO7408122F1204159ZE184226B<<<<<10", "Title"]) == "Title")
    }

    @Test func expiryDates() throws {
        let expiry = try #require(DocumentExpiry.parse("260109"))
        #expect(DocumentExpiry.calendar.component(.year, from: expiry) == 2026)
        #expect(DocumentExpiry.parse("240229") != nil)
        for invalid in ["230229", "261301", "260431", "260100", "2601", "AA0101", "<<<<<<"] {
            #expect(DocumentExpiry.parse(invalid) == nil)
        }
        #expect(!DocumentExpiry.isExpired(expiry, today: expiry.addingTimeInterval(3600)))
        #expect(DocumentExpiry.isExpired(expiry, today: expiry.addingTimeInterval(86400)))
        #expect(!DocumentExpiry.isExpired(nil, today: expiry))
        #expect(!DocumentExpiry.isExpired(expiry, today: expiry.addingTimeInterval(-86400)))
    }

    @Test func modelTypeJoinsTheMRZFacts() async {
        let passport = ["Reisepass", "P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<",
                        "L898902C36UTO7408122F1204159ZE184226B<<<<<10"]
        let named = await DocumentRecognition.recognize(passport, classifier: { _ in CardInfo(documentType: "Reisepass") })
        #expect(named?.documentType == "Reisepass")
        #expect(named?.hasBack == false)
        #expect(named?.expiry == DocumentExpiry.parse("120415"))
        // Without an answer from the model the MRZ still names the card and keeps its facts.
        let unnamed = await DocumentRecognition.recognize(passport, classifier: { _ in nil })
        #expect(unnamed?.documentType != nil)
        #expect(unnamed?.hasBack == false)
    }

    @Test func cardsAskTheModelOneAtATime() async {
        let load = Mutex((now: 0, most: 0))
        let classifier: @Sendable (String) async -> CardInfo? = { _ in
            load.withLock { $0.now += 1; $0.most = max($0.most, $0.now) }
            try? await Task.sleep(for: .milliseconds(50))
            load.withLock { $0.now -= 1 }
            return CardInfo(documentType: "Card")
        }
        let types = await withTaskGroup(of: String?.self) { group in
            for _ in 0..<4 {
                group.addTask { await DocumentRecognition.recognize(["Card"], classifier: classifier)?.documentType }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(types == Array(repeating: "Card", count: 4))
        #expect(load.withLock { $0.most } == 1)
    }

    @Test func modelReadsTheCorrectedTitleLines() async {
        let seen = Mutex("")
        _ = await DocumentRecognition.recognize(["FUHDERSCHEIN"], titleLines: ["F\u{DC}HRERSCHEIN"], classifier: { prompt in
            seen.withLock { $0 = prompt }
            return nil
        })
        #expect(seen.withLock { $0 } == "F\u{DC}HRERSCHEIN")
    }

    @Test func anyCardGetsTheModelsType() async {
        let info = await DocumentRecognition.recognize(["Mitgliedskarte", "Sportverein"], classifier: { _ in
            CardInfo(documentType: "Mitgliedskarte")
        })
        #expect(info?.documentType == "Mitgliedskarte")
        #expect(info?.hasBack == nil)
        let called = Mutex(false)
        let disabled = await DocumentRecognition.recognize(["Unknown title"], useModel: false, classifier: { _ in
            called.withLock { $0 = true }
            return nil
        })
        #expect(disabled == nil)
        #expect(!called.withLock { $0 })
    }
}
