import Foundation
import KimlikCore

enum ScanMode: String, CaseIterable, Identifiable {
    case single, multi

    var id: Self { self }
    var title: String { self == .single ? loc("Tekli") : loc("Çoklu") }
}

/// One card of a batch: its front and, after the backs pass, its back (paired by position on the glass).
struct BatchItem: Identifiable {
    let id = UUID()
    var front: SideImage
    var back: SideImage?
    /// Chosen one by one in the "Ayrı sayfalar" flow.
    var template: DocumentTemplate?

    /// The card as it goes into the card list; without a template it is called "Kart <number>".
    func cardEntry(number: Int) -> CardEntry {
        var entry = CardEntry(template: template)
        entry.label = loc("Kart \(number)")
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
        case .fronts: loc("Ön yüzler")
        case .backs: loc("Arka yüzler")
        case .choosing, .naming: loc("Kaydet")
        case .done: loc("Hazır")
        }
    }

    var instruction: String {
        switch self {
        case .fronts:
            loc("""
                Kartları alt alta (ya da ikişer yan yana), aralarında en az 1 cm boşlukla, ön yüzleri cama dönük \
                yerleştirin. Kenarlardan 3–5 mm içeride olsun.
                """)
        case .backs: loc("Kartları aynı yerde, aynı sırayla çevirin.")
        case .choosing: loc("Kartlar tek sayfada mı, ayrı sayfalarda mı kaydedilsin?")
        case .naming: loc("Her kartın türünü seçin; dosya adları bu türlerden oluşur.")
        case .done: loc("Kartlar soldaki listede: Tekli moda geçip tek tek kontrol edebilir, kırpabilir, yazdırabilirsiniz.")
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
    /// The "Nasıl kaydedilsin?" sheet (layout choice, then naming).
    var showsChoice = false
    var namingIndex = 0
    var layout: BatchLayout?
    /// Where the separate PDFs were written; nil until saved.
    var savedFolder: URL?
    /// What to do once the batch sheet has closed.
    var afterSheet: AfterSheet?

    enum AfterSheet {
        case savePDF, chooseFolder
    }
}
