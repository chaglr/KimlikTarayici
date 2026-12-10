import CoreGraphics
import Foundation

public enum Arrangement: String, CaseIterable, Identifiable, Sendable {
    case automatic, stacked, sideBySide

    public var id: Self { self }

    public var title: String {
        switch self {
        case .automatic: loc("Automatic (by size)")
        case .stacked: loc("Stacked (two columns)")
        case .sideBySide: loc("Side by side (back on the right)")
        }
    }
}

/// Paper the card pages are laid out on.
public enum Paper: String, CaseIterable, Identifiable, Sendable {
    /// A5 holds one ID card with its back at real size; more cards go on further pages.
    case a4, a5, letter

    public var id: Self { self }

    /// Size in millimetres, portrait.
    public var size: CGSize {
        switch self {
        case .a4: PageLayout.a4
        case .a5: PageLayout.a5
        case .letter: PageLayout.letter
        }
    }

    public var title: String {
        switch self {
        case .a4: "A4"
        case .a5: "A5"
        case .letter: loc("US Letter")
        }
    }

    /// Letter where the region measures in US units, A4 everywhere else.
    public static func `default`(for locale: Locale) -> Paper {
        locale.measurementSystem == .us ? .letter : .a4
    }
}

/// The cards spread over as many pages as needed. A page takes as many cards as fit at real size, and the rest
/// continue on the next page; `fillsPage` then enlarges each page's cards to fill it.
public struct PagePlan: Sendable, Equatable {
    public let pages: [PageLayout]
    /// How many cards each page holds, in order.
    public let cardCounts: [Int]

    public init(cards: [[CGSize]], arrangement: Arrangement, page: CGSize = PageLayout.a4, fillsPage: Bool = false) {
        func layout(_ group: Range<Int>, fillsPage: Bool = false) -> PageLayout {
            PageLayout(cards: Array(cards[group]), arrangement: arrangement, page: page, fillsPage: fillsPage)
        }
        var pages: [PageLayout] = [], counts: [Int] = []
        var start = 0
        while start < cards.count {
            // Take cards while they still fit at real size; a card too big on its own gets a page anyway.
            var end = start + 1
            while end < cards.count, layout(start..<(end + 1)).scale >= 1 { end += 1 }
            pages.append(layout(start..<end, fillsPage: fillsPage))
            counts.append(end - start)
            start = end
        }
        self.pages = pages
        cardCounts = counts
    }

    /// Splits per-card items (e.g. each card's images, front then back) into flattened per-page lists.
    public func split<Item>(_ cards: [[Item]]) -> [[Item]] {
        var start = 0
        return cardCounts.map { count in
            defer { start += count }
            // Fewer items than planned: the pages past the end get nothing, instead of an invalid range.
            let upper = min(start + count, cards.count)
            return start <= upper ? cards[start..<upper].flatMap { $0 } : []
        }
    }
}

public struct PageLayout: Sendable, Equatable {
    public static let a4 = CGSize(width: 210, height: 297)
    public static let a5 = CGSize(width: 148, height: 210)
    /// US Letter, 8.5 × 11 in.
    public static let letter = CGSize(width: 215.9, height: 279.4)
    /// Default page margin in millimetres.
    public static let defaultMargin = 10.0
    /// Default gap in millimetres between documents.
    public static let defaultGap = 12.0
    /// Default gap in millimetres between the sides of one document.
    public static let defaultSideGap = 3.0

    /// The arrangement actually used; never `.automatic`.
    public let arrangement: Arrangement
    /// Item frames in millimetres with a top-left page origin.
    public let frames: [CGRect]
    public let page: CGSize
    /// Uniform scale applied to fit the page; 1 means real size, above 1 only when filling the page.
    public let scale: Double

    /// One full document centred on `paper`, turned to landscape for a landscape document. It keeps its real size
    /// unless that does not fit (an A4 scan on Letter or A5), when it is scaled down; `fillsPage` scales it to fill.
    public init(documentSize: CGSize, page paper: CGSize = PageLayout.a4, fillsPage: Bool = false) {
        let long = max(paper.width, paper.height), short = min(paper.width, paper.height)
        page = documentSize.width > documentSize.height ? CGSize(width: long, height: short) : CGSize(width: short, height: long)
        arrangement = .stacked
        let fit = min(page.width / max(documentSize.width, 1), page.height / max(documentSize.height, 1))
        scale = fillsPage ? fit : min(1, fit)
        let size = CGSize(width: documentSize.width * scale, height: documentSize.height * scale)
        frames = [CGRect(x: (page.width - size.width) / 2, y: (page.height - size.height) / 2, width: size.width, height: size.height)]
    }

    /// Single document convenience: its sides on one page.
    public init(
        sizes: [CGSize], arrangement: Arrangement,
        page: CGSize = PageLayout.a4, margin: Double = defaultMargin, gap: Double = defaultGap,
        sideGap: Double = defaultSideGap, fillsPage: Bool = false
    ) {
        self.init(
            cards: [sizes], arrangement: arrangement, page: page, margin: margin, gap: gap, sideGap: sideGap, fillsPage: fillsPage
        )
    }

    /// Places several documents on a portrait page, each at the size it was scanned at.
    /// `cards` holds each document's sides (front, back).
    /// The sides of one document sit `sideGap` apart and documents sit `gap` apart, so the wider gap shows
    /// which back belongs to which front.
    /// Side by side puts one document per row with its back on the right. Stacked puts the back under the
    /// front and fills two columns of documents. Frames come back flattened in the same order.
    /// Oversized content is scaled down uniformly; `fillsPage` also scales small content up to the margins.
    public init(
        cards: [[CGSize]], arrangement requested: Arrangement,
        page: CGSize = PageLayout.a4, margin: Double = defaultMargin, gap: Double = defaultGap,
        sideGap: Double = defaultSideGap, fillsPage: Bool = false
    ) {
        self.page = page
        let normalised = cards
        let available = CGSize(width: page.width - 2 * margin, height: page.height - 2 * margin)
        // Two columns of margined ID cards are a little wider than A4 with the full gap between them: narrow
        // only that gap (never below `sideGap`) so they keep their real size. Rows keep `gap`, which shows
        // which back belongs to which front.
        let tightWidth = Self.columns(normalised, gap: gap, columnGap: 0, sideGap: sideGap).size.width
        let columnGap = min(gap, max(sideGap, available.width - tightWidth))

        func place(_ arrangement: Arrangement, scale: Double) -> (size: CGSize, frames: [CGRect]) {
            let scaled = normalised.map { $0.map { CGSize(width: $0.width * scale, height: $0.height * scale) } }
            return arrangement == .sideBySide
                ? Self.rows(scaled, gap: gap * scale, sideGap: sideGap * scale)
                : Self.columns(scaled, gap: gap * scale, columnGap: columnGap * scale, sideGap: sideGap * scale)
        }
        func shrink(_ arrangement: Arrangement) -> Double {
            let natural = place(arrangement, scale: 1).size
            let fit = min(available.width / max(natural.width, 1), available.height / max(natural.height, 1))
            return fillsPage ? fit : min(1, fit)
        }

        let resolved: Arrangement
        switch requested {
        case .automatic:
            // Back beside the front when it fits the width, unless back-under-front keeps the cards larger.
            let fitsInRows = fillsPage || normalised.allSatisfy { Self.rowWidth($0, gap: sideGap) <= available.width }
            resolved = fitsInRows && shrink(.sideBySide) >= shrink(.stacked) ? .sideBySide : .stacked
        default:
            resolved = requested
        }
        arrangement = resolved
        scale = shrink(resolved)
        let fitted = place(resolved, scale: scale)
        let origin = CGPoint(x: (page.width - fitted.size.width) / 2, y: (page.height - fitted.size.height) / 2)
        frames = fitted.frames.map { $0.offsetBy(dx: origin.x, dy: origin.y) }
    }

    /// One document per row, back to the right of its front. Fronts share a right edge and backs a left
    /// edge so every pair meets at the same line; a lone side is centred. Origin at the grid's top-left.
    private static func rows(_ cards: [[CGSize]], gap: Double, sideGap: Double) -> (size: CGSize, frames: [CGRect]) {
        let columns = columnWidths(cards)
        let pairedWidth = columns.reduce(0, +) + sideGap * Double(max(columns.count - 1, 0))
        let width = max(pairedWidth, cards.filter { $0.count == 1 }.map { $0[0].width }.max() ?? 0)
        var frames: [CGRect] = []
        var y = 0.0
        for row in cards {
            var x = row.count == 1 ? (width - row[0].width) / 2 : (width - pairedWidth) / 2
            for (column, item) in row.enumerated() {
                let cell = row.count == 1 ? item.width : columns[column]
                let inset = row.count == 1 || column == row.count - 1 ? 0 : column == 0 ? cell - item.width : (cell - item.width) / 2
                frames.append(CGRect(x: x + inset, y: y, width: item.width, height: item.height))
                x += cell + sideGap
            }
            y += (row.map(\.height).max() ?? 0) + gap
        }
        return (CGSize(width: width, height: max(0, y - gap)), frames)
    }

    /// Each document as a column block, back under its front; blocks fill two columns left to right,
    /// then downwards (one centred column for a single document). `gap` separates rows, `columnGap` columns.
    private static func columns(
        _ cards: [[CGSize]], gap: Double, columnGap: Double, sideGap: Double
    ) -> (size: CGSize, frames: [CGRect]) {
        let count = cards.count > 1 ? 2 : 1
        let blocks = cards.map { sides in
            CGSize(
                width: sides.map(\.width).max() ?? 0,
                height: sides.map(\.height).reduce(0, +) + sideGap * Double(max(sides.count - 1, 0))
            )
        }
        let widths = (0..<count).map { column in
            stride(from: column, to: blocks.count, by: count).map { blocks[$0].width }.max() ?? 0
        }
        let width = widths.reduce(0, +) + columnGap * Double(count - 1)
        var frames: [CGRect] = []
        var y = 0.0
        for rowStart in stride(from: 0, to: cards.count, by: count) {
            var x = 0.0
            let row = rowStart..<min(rowStart + count, cards.count)
            for (column, index) in row.enumerated() {
                var top = y
                for side in cards[index] {
                    frames.append(CGRect(x: x + (widths[column] - side.width) / 2, y: top, width: side.width, height: side.height))
                    top += side.height + sideGap
                }
                x += widths[column] + columnGap
            }
            y += (row.map { blocks[$0].height }.max() ?? 0) + gap
        }
        return (CGSize(width: width, height: max(0, y - gap)), frames)
    }

    private static func rowWidth(_ row: [CGSize], gap: Double) -> Double {
        row.map(\.width).reduce(0, +) + gap * Double(max(row.count - 1, 0))
    }

    private static func columnWidths(_ rows: [[CGSize]]) -> [CGFloat] {
        let count = rows.map(\.count).max() ?? 0
        return (0..<count).map { column in rows.compactMap { column < $0.count ? $0[column].width : nil }.max() ?? 0 }
    }
}
