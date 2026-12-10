import Foundation
import BeamScanCore

extension BatchController {
    func recognize(_ side: CardSide, at index: Int) {
        let item = session.items[index]
        guard let image = (side == .front ? item.front : item.back)?.current else { return }
        session.items[index].recognition[side] = nil
        recognition.start(item.id, side: side, image: image, processor: scanner.processor) { [weak self] info in
            guard let self, let index = session.items.firstIndex(where: { $0.id == item.id }) else { return }
            let current = side == .front ? session.items[index].front : session.items[index].back
            guard current?.current.cgImage === image.cgImage else { return }
            session.items[index].recognition[side] = IntelligenceSettings.shared.named(info)
            IntelligenceSettings.shared.report(info, board: board)
        }
    }

    /// Keeps edits and recognition when changing the batch layout.
    func takeBackEdits() {
        for (index, cardID) in session.committedCardIDs.enumerated() where session.items.indices.contains(index) {
            guard let card = deck.cards.first(where: { $0.id == cardID }) else { continue }
            if let front = card.images[.front] { session.items[index].front = front }
            session.items[index].back = card.images[.back] ?? session.items[index].back
            session.items[index].template = card.template
            session.items[index].recognition = card.recognition
            session.items[index].scanDate = card.scanDate
        }
    }

    func commitCards() {
        recognition.cancelAll()
        let entries = session.items.enumerated().map { $1.cardEntry(number: $0 + 1) }
        session.committedCardIDs = entries.map(\.id)
        deck.append(entries)
    }

    /// `cards`, once cut out, tell which cut-off edges were filled in.
    static func edgeNotes(
        _ rects: [CGRect], in preview: ScanImage, cards: [ExtractedCard] = [], profile: ScannerProfile
    ) -> [String] {
        rects.enumerated().compactMap { index, rect in
            if cards.indices.contains(index), cards[index].completedEdge {
                return loc("Card \(index + 1): the cut-off edge was filled in with the card's own colour.")
            }
            guard let edge = ScanController.edgeAdvice(touching: AutoCrop.touchedEdges(rect, of: preview), profile: profile)
            else { return nil }
            return loc("Card \(index + 1) touches the edge of the glass (\(edge.names)).") + " " + edge.advice
        }
    }

    /// A card at an edge this scanner is known to cut off stops the pass before the long scan, with the reason on the
    /// board. Pressing again with the cards unmoved scans anyway, and the backs, turned over in place, then follow
    /// without stopping. A scanner not calibrated yet never stops: the notes after the scan only suggest moving it.
    func stopsAtEdges(_ rects: [CGRect], in preview: ScanImage, profile: ScannerProfile, notes: [String]) -> Bool {
        let edges = rects.map { profile.cuttingEdges(AutoCrop.touchedEdges($0, of: preview)) ?? [] }
        guard Self.stopsAtEdges(edges, after: session.edgeStop) else { return false }
        session.edgeStop = edges
        board.status = loc("A card touches the edge of the glass.")
        board.warning = (Self.edgeNotes(rects, in: preview, profile: profile) + [Self.edgeChoice] + notes)
            .joined(separator: "\n")
        return true
    }

    /// Stop after the preview when a card touches the edge, unless the last pass already stopped for the same cards
    /// at the same edges: pressing the step again without moving them means scan anyway.
    static func stopsAtEdges(_ edges: [[AutoCrop.Edge]], after stop: [[AutoCrop.Edge]]?) -> Bool {
        edges.contains { !$0.isEmpty } && edges != stop
    }

    static var edgeChoice: String {
        loc("Or scan again without moving it: an ID card's cut-off edge is then filled in with its own colour.")
    }
}
