import Foundation
import KimlikCore

/// Rotating, cropping and removing one batch card from the card focus. Once the batch is saved, its cards also live in the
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
        for side in sides {
            await edit(itemID, side, inDeck: { await $0.rotate(side) }, image: { await $0.rotated($1) })
        }
        // Clear All meanwhile empties the session; its undo would bring the cleared cards back.
        guard undoState != unturned, session.items.contains(where: { $0.id == itemID }) else { return }
        registerUndo(to: before, named: loc("Rotate 90°"), undoManager: undoManager)
    }

    /// Crops `side` of the card to `pixelRect`, drawn on the image shown now; its size becomes the measured card size.
    /// Undo brings the uncropped side back.
    func crop(_ itemID: BatchItem.ID, side: CardSide, to pixelRect: CGRect, undoManager: UndoManager?) async {
        guard !scanner.isScanning else { return }
        let before = snapshot
        let uncropped = undoState
        await edit(itemID, side, inDeck: { await $0.crop(side, to: pixelRect) }, image: { await $0.cropped($1, to: pixelRect) })
        guard undoState != uncropped, session.items.contains(where: { $0.id == itemID }) else { return }
        board.status = loc("Cropped by hand. Check both sides before saving the PDF.")
        registerUndo(to: before, named: loc("Crop"), undoManager: undoManager)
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

    /// Edits one side: a saved card in the deck (`inDeck`, on its selected card), otherwise the batch item (`image`).
    private func edit(
        _ itemID: BatchItem.ID, _ side: CardSide, inDeck: (CardDeck) async -> Void,
        image change: (ImageProcessor, SideImage) async -> SideImage?
    ) async {
        guard let index = session.items.firstIndex(where: { $0.id == itemID }) else { return }
        if session.committedCardIDs.indices.contains(index) {
            // A saved card is edited in the deck, which the PDF is made from; the batch shows its result.
            let cardID = session.committedCardIDs[index]
            deck.selectedCardID = cardID
            await inDeck(deck)
            guard let card = deck.cards.first(where: { $0.id == cardID }),
                  let index = session.items.firstIndex(where: { $0.id == itemID }) else { return }
            if let front = card.images[.front] { session.items[index].front = front }
            session.items[index].back = card.images[.back]
            return
        }
        guard let start = image(side, of: session.items[index]),
              let edited = await change(scanner.processor, start),
              let index = session.items.firstIndex(where: { $0.id == itemID }),
              // A rescan may have replaced the side meanwhile.
              image(side, of: session.items[index])?.current.cgImage === start.current.cgImage
        else { return }
        // Saved meanwhile: the deck now holds the unedited copy the PDF is made from, so edit it there.
        if session.committedCardIDs.indices.contains(index) {
            return await edit(itemID, side, inDeck: inDeck, image: change)
        }
        if side == .front { session.items[index].front = edited } else { session.items[index].back = edited }
        recognize(side, at: index)
    }

    private func image(_ side: CardSide, of item: BatchItem) -> SideImage? {
        side == .front ? item.front : item.back
    }
}
