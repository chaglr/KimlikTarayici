import Foundation

/// The card the ID pane shows on its own, large: both sides, or only `side`.
struct CardFocus: Equatable, Sendable {
    var itemID: UUID
    var side: CardSide?

    /// The card `offset` places away in `ids`, with both sides showing; at either end it stays where it is.
    func moved(by offset: Int, in ids: [UUID]) -> CardFocus {
        guard let index = ids.firstIndex(of: itemID) else { return self }
        let next = min(max(index + offset, 0), ids.count - 1)
        return next == index ? self : CardFocus(itemID: ids[next])
    }

    /// One level back: a single side goes back to both sides, both sides back to the grid (nil).
    var back: CardFocus? { side == nil ? nil : CardFocus(itemID: itemID) }

    /// Where the focus goes once its card leaves `ids`: the next card, else the one before, else closed (nil).
    func afterRemoval(from ids: [UUID]) -> CardFocus? {
        guard let index = ids.firstIndex(of: itemID) else { return nil }
        let rest = ids.filter { $0 != itemID }
        return rest.isEmpty ? nil : CardFocus(itemID: rest[min(index, rest.count - 1)])
    }
}
