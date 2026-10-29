import Foundation
import KimlikCore

/// Rotating and removing one batch card from the card focus. Once the batch is saved, its cards also live in the
/// deck (`committedCardIDs`, in the same order as `session.items`), and both are kept in step.
extension BatchController {
    /// Removing a card while the backs are still to come would pair the backs with the wrong fronts.
    var canRemoveItems: Bool { !scanner.isScanning && (session.phase == .choosing || session.phase == .done) }

    /// Turns `sides` of the card a quarter turn clockwise.
    /// Undo turns it back.
    func rotate(_ itemID: BatchItem.ID, sides: [CardSide], undoManager: UndoManager?) async {
        guard !scanner.isScanning else { return }
        let before = snapshot
        let unturned = undoState
        for side in sides { await rotate(itemID, side) }
        guard undoState != unturned else { return }
        registerUndo(to: before, named: loc("Rotate 90°"), undoManager: undoManager)
    }

    /// Removes the card from the batch and, once saved, from the page; Undo brings it back.
    func remove(_ itemID: BatchItem.ID, undoManager: UndoManager?) {
        guard canRemoveItems, let index = session.items.firstIndex(where: { $0.id == itemID }) else { return }
        let before = snapshot
        recognition.cancel(itemID)
        session.items.remove(at: index)
        if session.committedCardIDs.indices.contains(index) {
            deck.remove([session.committedCardIDs.remove(at: index)])
            // The saved cards are called by their place in the batch, which just changed.
            for (number, cardID) in session.committedCardIDs.enumerated() {
                if let card = deck.cards.firstIndex(where: { $0.id == cardID }) {
                    deck.cards[card].label = loc("Card \(number + 1)")
                }
            }
        }
        if session.items.isEmpty { restart() }
        registerUndo(to: before, named: loc("Delete"), undoManager: undoManager)
    }

    private func rotate(_ itemID: BatchItem.ID, _ side: CardSide) async {
        guard let index = session.items.firstIndex(where: { $0.id == itemID }) else { return }
        if session.committedCardIDs.indices.contains(index) {
            // A saved card is edited in the deck, which the PDF is made from; the batch shows its result.
            let cardID = session.committedCardIDs[index]
            deck.selectedCardID = cardID
            await deck.rotate(side)
            guard let card = deck.cards.first(where: { $0.id == cardID }),
                  let index = session.items.firstIndex(where: { $0.id == itemID }) else { return }
            if let front = card.images[.front] { session.items[index].front = front }
            session.items[index].back = card.images[.back]
            return
        }
        guard let start = image(side, of: session.items[index]),
              let turned = await scanner.processor.rotated(start),
              let index = session.items.firstIndex(where: { $0.id == itemID }),
              // A rescan may have replaced the side meanwhile.
              image(side, of: session.items[index])?.current.cgImage === start.current.cgImage
        else { return }
        // Saved meanwhile: the deck now holds the unturned copy the PDF is made from, so turn it there.
        if session.committedCardIDs.indices.contains(index) { return await rotate(itemID, side) }
        if side == .front { session.items[index].front = turned } else { session.items[index].back = turned }
        recognize(side, at: index)
    }

    private func image(_ side: CardSide, of item: BatchItem) -> SideImage? {
        side == .front ? item.front : item.back
    }
}
