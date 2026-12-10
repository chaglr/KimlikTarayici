import Foundation
import BeamScanCore

/// Rotating, cropping, redacting, re-pairing and removing one batch card from the card focus. Once the batch is saved,
/// its cards also live in the deck (`committedCardIDs`, in the same order as `session.items`), and both are kept in step.
extension BatchController {
    /// Removing a card while the backs are still to come would pair the backs with the wrong fronts.
    var canRemoveItems: Bool { !scanner.isScanning && (session.phase == .choosing || session.phase == .done) }

    /// Undo puts `before` back, but only while nothing else changed the batch or its cards: a scan, rotation or
    /// other edit since would otherwise be thrown away without a word.
    func registerUndo(to before: Snapshot, named name: String, undoManager: UndoManager?) {
        let after = undoState
        // Each entry keeps a snapshot of the whole batch; a bounded history keeps memory in check.
        undoManager?.levelsOfUndo = 20
        undoManager?.registerUndo(withTarget: self) { target in
            guard !target.scanner.isScanning, target.undoState == after else {
                target.board.status = loc("This change can no longer be undone.")
                return
            }
            // Registered while undoing, the reverse step becomes the redo.
            let undone = target.snapshot
            target.restore(session: before.session, cards: before.cards, selection: before.selection)
            target.registerUndo(to: undone, named: name, undoManager: undoManager)
        }
        undoManager?.setActionName(name)
    }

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
        let applied = await edit(
            itemID, side, drawn: true, inDeck: { await $0.crop(side, to: pixelRect) }, image: { await $0.cropped($1, to: pixelRect) }
        )
        guard applied, undoState != uncropped, session.items.contains(where: { $0.id == itemID }) else { return }
        board.status = loc("Cropped by hand. Check both sides before saving the PDF.")
        registerUndo(to: before, named: loc("Crop"), undoManager: undoManager)
    }

    /// Crops `side` of the card along four `corners` placed on its uncropped scan. Undo brings the side before back.
    func crop(_ itemID: BatchItem.ID, side: CardSide, corners: [CGPoint], undoManager: UndoManager?) async {
        guard !scanner.isScanning else { return }
        let before = snapshot
        let uncropped = undoState
        let applied = await edit(
            itemID, side, drawn: true, inDeck: { await $0.crop(side, corners: corners) }, image: { await $0.cropped($1, corners: corners) }
        )
        guard applied, undoState != uncropped, session.items.contains(where: { $0.id == itemID }) else { return }
        board.status = loc("Cropped by hand. Check both sides before saving the PDF.")
        registerUndo(to: before, named: loc("Crop"), undoManager: undoManager)
    }

    /// Covers `pixelRects` of `side`, drawn on the image shown now, with black boxes. Undo brings the uncovered side back.
    func redact(_ itemID: BatchItem.ID, side: CardSide, _ pixelRects: [CGRect], undoManager: UndoManager?) async {
        guard !scanner.isScanning else { return }
        let before = snapshot
        let unredacted = undoState
        redactionsInFlight += 1
        defer { redactionsInFlight -= 1 }
        let applied = await edit(
            itemID, side, drawn: true, inDeck: { await $0.redact(side, pixelRects) }, image: { await $0.redacted($1, pixelRects) }
        )
        guard applied, undoState != unredacted, session.items.contains(where: { $0.id == itemID }) else { return }
        board.status = loc("Redacted. The covered area is black in the PDF and left out of its text.")
        registerUndo(to: before, named: loc("Redact"), undoManager: undoManager)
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

    /// Exchanges the backs of two cards the backs pass paired by the wrong order; a card without a back takes the
    /// other's, which is then left without one. Undo pairs them as before.
    func swapBacks(_ itemID: BatchItem.ID, with otherID: BatchItem.ID, undoManager: UndoManager?) {
        guard canRemoveItems, itemID != otherID,
              let first = session.items.firstIndex(where: { $0.id == itemID }),
              let second = session.items.firstIndex(where: { $0.id == otherID }),
              session.items[first].back != nil || session.items[second].back != nil else { return }
        let before = snapshot
        let firstBack = back(at: first)
        let secondBack = back(at: second)
        setBack(at: first, secondBack.image, info: secondBack.info)
        setBack(at: second, firstBack.image, info: firstBack.info)
        registerUndo(to: before, named: loc("Swap Backs"), undoManager: undoManager)
    }

    /// Takes the back off a card that has none of its own ("No back"); the page then shows its front only.
    /// Undo puts the back on again.
    func removeBack(_ itemID: BatchItem.ID, undoManager: UndoManager?) {
        guard canRemoveItems, let index = session.items.firstIndex(where: { $0.id == itemID }),
              session.items[index].back != nil else { return }
        let before = snapshot
        setBack(at: index, nil, info: nil)
        registerUndo(to: before, named: loc("No back"), undoManager: undoManager)
    }

    /// A saved card is edited and read in the deck (the classic interface may have changed it), so its back lives there.
    private func back(at index: Int) -> (image: SideImage?, info: CardInfo?) {
        guard session.committedCardIDs.indices.contains(index),
              let card = deck.cards.first(where: { $0.id == session.committedCardIDs[index] })
        else { return (session.items[index].back, session.items[index].recognition[.back]) }
        return (card.images[.back], card.recognition[.back])
    }

    /// Sets the back of the item at `index` and, once saved, of its deck card, with the recognition that belongs to it.
    private func setBack(at index: Int, _ back: SideImage?, info: CardInfo?) {
        let itemID = session.items[index].id
        recognition.cancel(itemID, side: .back)
        session.items[index].back = back
        session.items[index].recognition[.back] = info
        if session.committedCardIDs.indices.contains(index),
           let card = deck.cards.firstIndex(where: { $0.id == session.committedCardIDs[index] }) {
            deck.cards[card].images[.back] = back
            deck.cards[card].recognition[.back] = info
            deck.cards[card].backless = back == nil
            // A reading still running belonged to the old back and is dropped; the moved back is read again.
            deck.restartMissingRecognition()
        } else if back != nil, info == nil {
            recognize(.back, at: index)
        }
    }

    /// Edits one side: a saved card in the deck (`inDeck`, on its selected card), otherwise the batch item (`image`).
    /// `drawn`: the edit was drawn on the batch image, so it is skipped (false) when the deck holds another one; the
    /// batch then shows the deck's image to draw on again.
    @discardableResult
    private func edit(
        _ itemID: BatchItem.ID, _ side: CardSide, drawn: Bool = false, inDeck: (CardDeck) async -> Void,
        image change: (ImageProcessor, SideImage) async -> SideImage?
    ) async -> Bool {
        guard let index = session.items.firstIndex(where: { $0.id == itemID }) else { return true }
        if session.committedCardIDs.indices.contains(index) {
            // A saved card is edited in the deck, which the PDF is made from; the batch shows its result.
            let cardID = session.committedCardIDs[index]
            guard let card = deck.cards.first(where: { $0.id == cardID }) else { return true }
            // The classic interface may have edited the deck card meanwhile; a box drawn on the old image would miss.
            let current = !drawn || card.images[side]?.current.cgImage === image(side, of: session.items[index])?.current.cgImage
            if current {
                deck.selectedCardID = cardID
                await inDeck(deck)
            }
            guard let card = deck.cards.first(where: { $0.id == cardID }),
                  let index = session.items.firstIndex(where: { $0.id == itemID }) else { return current }
            if let front = card.images[.front] { session.items[index].front = front }
            session.items[index].back = card.images[.back]
            // What was read from an edited (e.g. redacted) side must not stay on show.
            session.items[index].recognition = card.recognition
            if !current { board.status = loc("This side was changed in the meantime. Draw on it again.") }
            return current
        }
        guard let start = image(side, of: session.items[index]),
              let edited = await change(scanner.processor, start),
              let index = session.items.firstIndex(where: { $0.id == itemID }),
              // A rescan may have replaced the side meanwhile.
              image(side, of: session.items[index])?.current.cgImage === start.current.cgImage
        else { return true }
        // Saved meanwhile: the deck now holds the unedited copy the PDF is made from, so edit it there.
        if session.committedCardIDs.indices.contains(index) {
            return await edit(itemID, side, drawn: drawn, inDeck: inDeck, image: change)
        }
        if side == .front { session.items[index].front = edited } else { session.items[index].back = edited }
        recognize(side, at: index)
        return true
    }

    private func image(_ side: CardSide, of item: BatchItem) -> SideImage? {
        side == .front ? item.front : item.back
    }
}
