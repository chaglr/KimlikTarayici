import CoreGraphics
import Foundation
import Testing
@testable import BeamScanCore

struct ScanOrderTests {
    @Test func frontComesBeforeBackThenNextCard() throws {
        let first = try #require(ScanOrder.nextMissing([[false, false], [false, false]]))
        #expect(first.card == 0 && first.side == 0)
        let back = try #require(ScanOrder.nextMissing([[true, false], [false, false]]))
        #expect(back.card == 0 && back.side == 1)
        let next = try #require(ScanOrder.nextMissing([[true], [false, false]]))
        #expect(next.card == 1 && next.side == 0)
    }

    @Test func completePageHasNoNextStep() {
        #expect(ScanOrder.nextMissing([[true, true], [true]]) == nil)
        #expect(ScanOrder.nextMissing([]) == nil)
    }
}

struct BatchPairingTests {
    @Test func equalCountsPairInOrder() {
        let result = BatchPairing.pair(fronts: 3, backs: ["a", "b", "c"])
        #expect(result.backs == ["a", "b", "c"])
        #expect(result.mismatch == nil)
        #expect(result.pairedCount == 3)
    }

    @Test func fewerBacksLeaveTheRestEmpty() throws {
        let result = BatchPairing.pair(fronts: 3, backs: ["a"])
        #expect(result.backs == ["a", nil, nil])
        #expect(try #require(result.mismatch) == 1)
        #expect(result.pairedCount == 1)
    }

    @Test func extraBacksAreDropped() throws {
        let result = BatchPairing.pair(fronts: 2, backs: ["a", "b", "c"])
        #expect(result.backs == ["a", "b"])
        #expect(try #require(result.mismatch) == 3)
    }
}

struct FileNamingTests {
    @Test func personalNameIsSurnameNameDateType() {
        let date = Date(timeIntervalSince1970: 1791547200)
        #expect(FileNaming.personal(surname: " Y\u{131}lmaz ", givenName: "Ay\u{15F}e", date: date,
                                    documentType: "S\u{FC}r\u{FC}c\u{FC} Belgesi") == "Yilmaz_Ayse_2026-10-09_Surucu-Belgesi")
        #expect(FileNaming.personal(surname: "", givenName: "", date: date, documentType: "") == "2026-10-09")
        #expect(FileNaming.personal(surname: "M\u{FC}ller", givenName: "", date: date, documentType: "")
            == "Muller_2026-10-09")
    }

    @Test func duplicatesGetNumberSuffixesIgnoringCase() {
        let names = FileNaming.uniqueNames(for: ["Personalausweis", "personalausweis", "Reisepass", "Personalausweis"])
        #expect(names == ["Personalausweis", "personalausweis_2", "Reisepass", "Personalausweis_3"])
    }

    @Test func existingFilesAreNeverReused() throws {
        let existing: Set = ["Reisepass", "Reisepass_2"]
        let names = FileNaming.uniqueNames(for: ["Reisepass"]) { existing.contains($0) }
        #expect(try #require(names.first) == "Reisepass_3")
    }

    @Test func savingAgainKeepsAFreeName() {
        #expect(FileNaming.nameForSavingAgain("Yilmaz_2026-11-04") { _ in false } == "Yilmaz_2026-11-04")
    }

    @Test func savingAgainNeverOverwritesAndCountsOn() {
        let existing: Set = ["Scan", "Scan_2"]
        #expect(FileNaming.nameForSavingAgain("Scan") { existing.contains($0) } == "Scan_3")
        // The last save was already numbered: the next number, not Scan_2_2.
        #expect(FileNaming.nameForSavingAgain("Scan_2") { existing.contains($0) } == "Scan_3")
    }

    @Test func savingAgainLeavesNumbersThatAreNotACount() {
        // A date, a zero-padded number and a 1 are part of the name.
        #expect(FileNaming.nameForSavingAgain("Doe_2026-11-04") { $0 == "Doe_2026-11-04" } == "Doe_2026-11-04_2")
        #expect(FileNaming.nameForSavingAgain("Scan_007") { $0 == "Scan_007" } == "Scan_007_2")
        #expect(FileNaming.nameForSavingAgain("Scan_1") { $0 == "Scan_1" } == "Scan_1_2")
    }

    @Test func savingAgainAfterAHugeNumberDoesNotOverflow() {
        let name = "Scan_9223372036854775807"
        #expect(FileNaming.nameForSavingAgain(name) { $0 == name } == name + "_2")
    }
}

struct PagePlanUsageTests {
    private let card = [CardGeometry.id1, CardGeometry.id1]

    @Test func extraCardsMoveToANewPageAndSidesFollowTheirCard() throws {
        // Five two-sided cards and one backless card at real size.
        let cards = Array(repeating: card, count: 5) + [[CardGeometry.id1]]
        let plan = PagePlan(cards: cards, arrangement: .automatic)
        #expect(plan.pages.count > 1)
        #expect(plan.cardCounts.reduce(0, +) == cards.count)
        #expect(plan.pages.allSatisfy { $0.scale >= 1 })
        let labels = cards.indices.map { index in cards[index].indices.map { "\(index)-\($0)" } }
        let pages = plan.split(labels)
        #expect(pages.flatMap(\.self) == labels.flatMap(\.self))
        for (page, layout) in zip(pages, plan.pages) { #expect(page.count == layout.frames.count) }
        let last = try #require(pages.last)
        #expect(last.last == "5-0")
    }
}
