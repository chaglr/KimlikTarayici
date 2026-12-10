import CoreGraphics
import Foundation
import BeamScanCore

enum CardSide: Int, CaseIterable, Identifiable, Sendable {
    case front, back

    var id: Self { self }
    var title: String { self == .front ? loc("Front") : loc("Back") }
    /// The side inside a sentence or after a dash ("Personalausweis – front").
    var inlineTitle: String { self == .front ? loc("front") : loc("back") }
}

/// One scanned side: the scan as it came in, the (cropped, rotated) image used for the page, and a small
/// thumbnail of `current` made at scan time. Built by `ImageProcessor`, which keeps the thumbnail in sync.
struct SideImage: Sendable {
    let original: ScanImage
    let current: ScanImage
    /// Measured card size (mm, long side first), used to check the other side of the same card.
    let cardSize: CGSize?
    /// Downsampled `current` for the rail, the batch list and the page preview.
    let thumbnail: CGImage
    /// Advisory: `current` may be blurred or show glare, so a rescan may read better. Never blocks saving.
    var readability: Set<ReadabilityIssue> = []
    /// Where the card lies in `original` (pixels, top-left origin: top-left, top-right, bottom-right, bottom-left), where
    /// a crop by hand starts; nil when no outline was found.
    var corners: [CGPoint]?
}

/// One document on the page with its front and optional back.
struct CardEntry: Identifiable, Sendable {
    let id = UUID()
    /// nil until the user says what was scanned.
    var template: DocumentTemplate?
    var images: [CardSide: SideImage] = [:]
    /// Generic name ("Card 2") for a batch card saved without a template.
    var label: String?
    /// A batch card whose backs were skipped ("No back").
    var backless = false
    var isBatchCard = false
    var scanDate = Date.now
    var recognition: [CardSide: CardInfo] = [:]

    var cardInfo: CardInfo? { recognition[.front] ?? recognition[.back] }
    var suggestedFileName: String? { cardInfo?.fileName(scanDate: scanDate) }
    /// No type was chosen and recognition gave none, so the user has to name the card.
    var needsName: Bool { template == nil && cardInfo?.documentType == nil }

    init(template: DocumentTemplate? = nil) {
        self.template = template
    }

    var name: String { template?.name ?? label ?? Self.defaultName }
    /// Name of a card whose type has not been chosen yet; it also ends up in the PDF file name.
    static var defaultName: String { loc("ID Card") }
    var hasBack: Bool {
        guard !backless else { return false }
        if let template { return template.hasBack }
        // A recognised passport data page has no back; one scanned anyway stays on the page.
        return cardInfo?.hasBack != false || images[.back] != nil
    }
    var sides: [CardSide] { hasBack ? CardSide.allCases : [.front] }
    var pageSides: [SideImage] { sides.compactMap { images[$0] } }
    var pageImages: [ScanImage] { pageSides.map(\.current) }
    var isComplete: Bool { sides.allSatisfy { images[$0] != nil } }
}
