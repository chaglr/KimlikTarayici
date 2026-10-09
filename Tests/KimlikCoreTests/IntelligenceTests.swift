import Foundation
import Synchronization
import Testing
@testable import KimlikCore

struct IntelligenceTests {
    @Test func policyCombinations() {
        for bits in 0..<32 {
            let enabled = bits & 1 != 0
            let policy = RecognitionPolicy(
                recognizeDocuments: enabled, useAppleIntelligence: bits & 2 != 0,
                suggestFileNames: bits & 4 != 0, autoSelectTemplate: bits & 8 != 0, warnExpired: bits & 16 != 0
            )
            #expect(policy.recognizeDocuments == enabled)
            #expect(policy.useAppleIntelligence == (enabled && bits & 2 != 0))
            #expect(policy.suggestFileNames == (enabled && bits & 4 != 0))
            #expect(policy.autoSelectTemplate == (enabled && bits & 8 != 0))
            #expect(policy.warnExpired == (enabled && bits & 16 != 0))
        }
    }

    @Test func promptFilteringAndLimit() {
        #expect(DocumentRecognition.prompt(["12345", "TITLE", "P<UTO<<<<<<NAME", "Second line", "", "42"]) == "TITLE\nSecond line")
        let long = String(repeating: "a", count: 700)
        #expect(DocumentRecognition.prompt([long, "later"]) == String(long.prefix(600)))
        #expect(DocumentRecognition.prompt(["123", "<<<"]).isEmpty)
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

    @Test func templates() {
        #expect(RecognitionPolicy.template(for: .idCard) == DocumentTemplate.builtIn[0])
        #expect(RecognitionPolicy.template(for: .passport) == DocumentTemplate.builtIn[1])
        #expect(RecognitionPolicy.template(for: .passport)?.hasBack == false)
        #expect(RecognitionPolicy.template(for: .drivingLicence) == DocumentTemplate.builtIn[2])
        #expect(RecognitionPolicy.template(for: .residencePermit) == DocumentTemplate.builtIn[3])
        #expect(RecognitionPolicy.template(for: .other) == nil)
    }

    @Test func fastPathsSkipModel() async {
        let called = Mutex(false)
        let classifier: @Sendable (String) async -> CardInfo? = { _ in
            called.withLock { $0 = true }
            return CardInfo(docType: .other)
        }
        let printed = await DocumentRecognition.recognize(["Passport"], classifier: classifier)
        #expect(printed?.docType == .passport)
        let mrz = await DocumentRecognition.recognize([
            "P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<",
            "L898902C36UTO7408122F1204159ZE184226B<<<<<10"
        ], classifier: classifier)
        #expect(mrz?.docType == .passport)
        #expect(mrz?.expiry == DocumentExpiry.parse("120415"))
        let disabled = await DocumentRecognition.recognize(["Unknown title"], useModel: false, classifier: classifier)
        #expect(disabled == nil)
        #expect(!called.withLock { $0 })
    }
}
