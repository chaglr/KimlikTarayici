import Foundation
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
        // The save panel opens once the sheet has closed, see `batchSheetDismissed`.
        batch.afterSheet = .savePDF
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
        batch.afterSheet = .chooseFolder
    }

    func previousBatchCard() {
        if batch.namingIndex > 0 {
            batch.namingIndex -= 1
        } else {
            batch.layout = nil
            batch.phase = .choosing
        }
    }

    /// Runs what the batch sheet left to do once it has closed (a panel cannot open over a closing sheet).
    func batchSheetDismissed() async {
        let next = batch.afterSheet
        batch.afterSheet = nil
        switch next {
        case .savePDF: await savePDF()
        case .chooseFolder: requestFolderExport()
        case nil: break
        }
    }

    /// Asks the window for the folder that receives one A4 PDF per card.
    func requestFolderExport() {
        importRequest = .folder
    }

    /// The folder panel was closed without a choice.
    func folderNotChosen() {
        status = loc("Klasör seçilmedi. “Klasöre Kaydet…” ile yeniden deneyebilirsiniz.")
    }

    /// One A4 PDF per card in `folder`, named after each card's template; returns the files written so the
    /// window can reveal them in Finder.
    func exportSeparatePages(to folder: URL) async -> [URL] {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let jobs = pageJobs(in: folder)
        let limit = fileSizeLimit
        do {
            for job in jobs {
                try await processor.writePDF([OutputPage(layout: job.layout, images: job.images)], to: job.url, limit: limit)
            }
            batch.savedFolder = folder
            status = loc("Kaydedildi: \(jobs.map(\.url.lastPathComponent).joined(separator: ", "))")
            return jobs.map(\.url)
        } catch {
            present(error)
            return []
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
