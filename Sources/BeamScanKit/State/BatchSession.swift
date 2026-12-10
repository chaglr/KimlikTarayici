import Foundation
import BeamScanCore

enum ScanMode: String, CaseIterable, Identifiable, Sendable {
    case single, multi, photos, documents

    var id: Self { self }
    /// Single and Batch work on ID cards (card rail, A4 page preview); Photos and Documents have their own output.
    var usesCards: Bool { self == .single || self == .multi }
    /// The modes shown in the switch. Batch is part of ID Cards: several cards on the glass switch to it.
    static let pickerModes: [ScanMode] = [.single, .photos, .documents]
    /// Where the mode sits in the switch; Batch shares the ID Cards segment.
    var pickerPosition: Int {
        let mode: ScanMode = self == .multi ? .single : self
        return Self.pickerModes.firstIndex(of: mode) ?? 0
    }
    /// SF Symbol for the compact mode switch.
    var symbol: String {
        switch self {
        case .single: "person.text.rectangle"
        case .multi: "rectangle.stack"
        case .photos: "photo.on.rectangle.angled"
        case .documents: "doc.on.doc"
        }
    }
    var title: String {
        switch self {
        case .single: loc("ID Cards")
        case .multi: loc("Batch")
        case .photos: loc("Photos")
        case .documents: loc("Documents")
        }
    }

    /// The name under the symbol in the type switch: short enough for its slot in every language ("Documentos de
    /// identidad" did not fit), the full `title` in its tooltip and for VoiceOver.
    var shortTitle: String { usesCards ? loc("ID") : title }
}

/// One card of a batch: its front and, after the backs pass, its back (paired by position on the glass).
struct BatchItem: Identifiable {
    let id = UUID()
    var front: SideImage
    var back: SideImage?
    /// Chosen one by one in the "Separate pages" flow.
    var template: DocumentTemplate?
    var scanDate = Date.now
    var recognition: [CardSide: CardInfo] = [:]
    var cardInfo: CardInfo? { recognition[.front] ?? recognition[.back] }

    /// The card as it goes into the card list; without a template it is called "Card <number>".
    func cardEntry(number: Int) -> CardEntry {
        var entry = CardEntry(template: template)
        entry.isBatchCard = true
        entry.recognition = recognition
        entry.scanDate = scanDate
        entry.label = loc("Card \(number)")
        entry.backless = back == nil
        entry.images[.front] = front
        entry.images[.back] = back
        return entry
    }
}

enum BatchPhase {
    case fronts, backs, choosing, naming, done

    var number: Int {
        switch self {
        case .fronts: 1
        case .backs: 2
        case .choosing, .naming, .done: 3
        }
    }

    var title: String {
        switch self {
        case .fronts: loc("Fronts")
        case .backs: loc("Backs")
        case .choosing, .naming: loc("Save")
        case .done: loc("Ready")
        }
    }

    var instruction: String {
        switch self {
        case .fronts:
            loc("""
                Place the cards face down on the glass, one below the other (or two side by side), at least 1 cm apart \
                and 3–5 mm in from the edges.
                """)
        case .backs: loc("Turn the cards over in the same place and order.")
        case .choosing: loc("Save the cards on one page or on separate pages?")
        case .naming: loc("Choose each card's type; the file names are made from these types.")
        case .done: loc("The cards are in the list on the left: switch to Single to check, crop or print them one by one.")
        }
    }
}

enum BatchLayout {
    case onePage, separatePages
}

/// Several cards scanned in two passes (all fronts, then all backs in the same order), then saved on one
/// A4 page or as one PDF per card.
struct BatchSession {
    var phase = BatchPhase.fronts
    var items: [BatchItem] = []
    /// Cards found by the last backs pass when that differs from the number of fronts.
    var backCountMismatch: Int?
    /// The "How should they be saved?" sheet (layout choice, then naming).
    var showsChoice = false
    var namingIndex = 0
    var layout: BatchLayout?
    /// The deck entries this batch added once it was saved (so the choice can be changed afterwards).
    var committedCardIDs: [CardEntry.ID] = []
    /// Where the separate PDFs were written; nil until saved.
    var savedFolder: URL?
    /// What to do once the batch sheet has closed.
    var afterSheet: AfterSheet?
    /// The edges each card touched when the last pass stopped after its preview (see `BatchController.stopsAtEdges`).
    var edgeStop: [[AutoCrop.Edge]]?

    enum AfterSheet {
        case savePDF, chooseFolder
    }
}
