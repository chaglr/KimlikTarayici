import AppKit
import KimlikCore

/// Saving a batch: all cards on one A4 page under a general name, or one named PDF per card.
extension AppState {
    /// Cards already on the page that the batch is added to (empty placeholder cards are dropped).
    var cardsKeptWithBatch: Int { cards.filter { !$0.images.isEmpty }.count }

    func chooseOnePage() {
        guard !batch.items.isEmpty else { return }
        batch.layout = .onePage
        batch.showsChoice = false
        commitBatchCards()
        batch.phase = .done
        let count = cards.filter { !$0.pageImages.isEmpty }.count
        status = loc("\(batch.items.count) kart tek A4 sayfaya yerleştirildi.")
            + (count > Self.realSizeCardLimit ? " " + loc("Kartlar A4'e sığmak için küçültüldü.") : "")
        // Let the sheet close before the save panel opens.
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            await savePDF()
        }
    }

    func chooseSeparatePages() {
        guard !batch.items.isEmpty else { return }
        batch.layout = .separatePages
        batch.namingIndex = 0
        batch.phase = .naming
    }

    /// Names the card being asked about and moves to the next; after the last one the PDFs are written.
    func nameBatchCard(_ template: DocumentTemplate) {
        guard batch.phase == .naming, batch.items.indices.contains(batch.namingIndex) else { return }
        batch.items[batch.namingIndex].template = template
        if batch.namingIndex + 1 < batch.items.count {
            batch.namingIndex += 1
            return
        }
        batch.showsChoice = false
        commitBatchCards()
        batch.phase = .done
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            await exportSeparatePages()
        }
    }

    func previousBatchCard() {
        if batch.namingIndex > 0 {
            batch.namingIndex -= 1
        } else {
            batch.layout = nil
            batch.phase = .choosing
        }
    }

    /// One A4 PDF per card in a folder the user picks, named after each card's template.
    func exportSeparatePages() async {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = loc("Buraya Kaydet")
        panel.message = loc("Her kart bu klasöre ayrı bir A4 PDF olarak kaydedilecek.")
        guard panel.runModal() == .OK, let folder = panel.url else {
            status = loc("Klasör seçilmedi. “Klasöre Kaydet…” ile yeniden deneyebilirsiniz.")
            return
        }
        let jobs = pageJobs(in: folder)
        let limit = fileSizeLimit
        do {
            for job in jobs {
                try await processor.writePDF([OutputPage(layout: job.layout, images: job.images)], to: job.url, limit: limit)
            }
            batch.savedFolder = folder
            status = loc("Kaydedildi: \(jobs.map(\.url.lastPathComponent).joined(separator: ", "))")
            NSWorkspace.shared.activateFileViewerSelecting(jobs.map(\.url))
        } catch {
            present(error)
        }
    }

    private struct PageJob: Sendable {
        let images: [ScanImage]
        let layout: PageLayout
        let url: URL
    }

    /// `Personalausweis.pdf`, `Personalausweis_2.pdf`, …; never overwrites a file already in the folder.
    private func pageJobs(in folder: URL) -> [PageJob] {
        var used: Set<String> = []
        return batch.items.enumerated().compactMap { index, item in
            let entry = item.cardEntry(number: index + 1)
            let images = entry.pageImages
            guard !images.isEmpty else { return nil }
            let base = ASCIIName.fileName(for: [entry.name])
            var name = base, counter = 1
            while used.contains(name.lowercased())
                || FileManager.default.fileExists(atPath: folder.appending(path: name + ".pdf").path) {
                counter += 1
                name = "\(base)_\(counter)"
            }
            used.insert(name.lowercased())
            let layout = PageLayout(cards: [images.map(\.sizeInMillimeters)], arrangement: arrangement, sizeMode: sizeMode)
            return PageJob(images: images, layout: layout, url: folder.appending(path: name + ".pdf"))
        }
    }

    /// Adds the batch to the card list (for review and printing). Cards that were already scanned stay;
    /// empty placeholder cards are replaced.
    private func commitBatchCards() {
        let entries = batch.items.enumerated().map { $1.cardEntry(number: $0 + 1) }
        guard !entries.isEmpty else { return }
        cards.removeAll { $0.images.isEmpty }
        cards += entries
        selectedCardID = entries.first?.id
    }
}
