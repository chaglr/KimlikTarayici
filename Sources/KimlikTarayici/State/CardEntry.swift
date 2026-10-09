import CoreGraphics
import Foundation
import KimlikCore

enum CardSide: Int, CaseIterable, Identifiable, Sendable {
    case front, back

    var id: Self { self }
    var title: String { self == .front ? loc("Ön yüz") : loc("Arka yüz") }
    /// The side inside a sentence or after a dash ("Personalausweis – ön yüz").
    var inlineTitle: String { self == .front ? loc("ön yüz") : loc("arka yüz") }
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
}

/// One document on the page with its front and optional back.
struct CardEntry: Identifiable, Sendable {
    let id = UUID()
    /// nil until the user says what was scanned.
    var template: DocumentTemplate?
    var images: [CardSide: SideImage] = [:]
    /// Generic name ("Kart 2") for a batch card saved without a template.
    var label: String?
    /// A batch card whose backs were skipped ("Arka yüz yok").
    var backless = false

    init(template: DocumentTemplate? = nil) {
        self.template = template
    }

    var name: String { template?.name ?? label ?? Self.defaultName }
    /// Name of a card whose type has not been chosen yet; it also ends up in the PDF file name.
    static var defaultName: String { loc("Belge") }
    var hasBack: Bool { !backless && (template?.hasBack ?? true) }
    var sides: [CardSide] { hasBack ? CardSide.allCases : [.front] }
    var pageSides: [SideImage] { sides.compactMap { images[$0] } }
    var pageImages: [ScanImage] { pageSides.map(\.current) }
    var isComplete: Bool { sides.allSatisfy { images[$0] != nil } }
}
