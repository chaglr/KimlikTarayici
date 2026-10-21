import Foundation
import KimlikCore

extension BatchController {
    func recognize(_ side: CardSide, at index: Int) {
        let item = session.items[index]
        guard let image = (side == .front ? item.front : item.back)?.current else { return }
        session.items[index].recognition[side] = nil
        recognition.start(item.id, side: side, image: image, processor: scanner.processor) { [weak self] info in
            guard let self, let index = session.items.firstIndex(where: { $0.id == item.id }) else { return }
            let current = side == .front ? session.items[index].front : session.items[index].back
            guard current?.current.cgImage === image.cgImage else { return }
            session.items[index].recognition[side] = info
            let template = info.flatMap {
                RecognitionPolicy.suggestedTemplate(for: $0, hasScannedBack: session.items[index].back != nil)
            }
            let templateSet = IntelligenceSettings.shared.policy.autoSelectTemplate
                && session.items[index].template == nil && template != nil
            if templateSet { session.items[index].template = template }
            IntelligenceSettings.shared.report(info, templateSet: templateSet, board: board)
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

    static func edgeNotes(_ rects: [CGRect], in preview: ScanImage) -> [String] {
        rects.enumerated().compactMap { index, rect in
            let edges = AutoCrop.touchedEdges(rect, of: preview).map(\.title)
            guard !edges.isEmpty else { return nil }
            return loc("Card \(index + 1) touches the edge of the glass (\(edges.formatted(.list(type: .and)))).") + " "
                + ScanController.edgeAdvice
        }
    }
}
