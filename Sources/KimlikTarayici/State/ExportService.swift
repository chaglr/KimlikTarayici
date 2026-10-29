import Foundation
import KimlikCore

/// Saving and printing: the PDF is built off the main actor, then a request asks the window for the panel.
@MainActor
@Observable
final class ExportService {
    /// A PDF ready to be saved; the window shows the save panel. Closing the panel clears it, so the
    /// result handler reads `pendingExport`.
    var exportRequest: PDFExport? {
        didSet { if let exportRequest { pendingExport = exportRequest } }
    }
    private(set) var pendingExport: PDFExport?
    /// A PDF ready to be printed; the window runs the print panel.
    var printRequest: PrintJob?
    /// The window shows an open panel for this; `pendingImport` keeps it for the result handler.
    var importRequest: ImportRequest? {
        didSet { if let importRequest { pendingImport = importRequest } }
    }
    private(set) var pendingImport: ImportRequest?
    /// True while a PDF is built for saving or printing, or cards are written to a folder; Clear All waits for it.
    private(set) var isBusy = false

    private let deck: CardDeck
    private let settings: OutputSettings
    private let board: StatusBoard
    private let processor: ImageProcessor
    private let defaults: UserDefaults

    init(
        deck: CardDeck, settings: OutputSettings, board: StatusBoard,
        processor: ImageProcessor = .shared, defaults: UserDefaults = .standard
    ) {
        self.deck = deck
        self.settings = settings
        self.board = board
        self.processor = processor
        self.defaults = defaults
    }

    /// The loaded cards spread over pages of the chosen paper, always at real size; cards that do not fit continue on the next page.
    var plan: PagePlan { plan(for: deck.cardsOnPage) }

    /// `cards` spread over pages of the chosen paper under `arrangement` (the current one by default), each at the size it was
    /// scanned at.
    func plan(for cards: [CardEntry], arrangement: Arrangement? = nil) -> PagePlan {
        PagePlan(cards: cards.map { $0.pageImages.map(\.sizeInMillimeters) }, arrangement: arrangement ?? settings.arrangement,
                 page: settings.paper.size)
    }

    /// The preview's pages with the sides placed on each (thumbnails for the small page).
    var previewPages: [(layout: PageLayout, sides: [SideImage])] { previewPages(for: deck.cardsOnPage) }

    /// The preview of `cards` as they would be laid out under `arrangement` (the current one by default): every page.
    func previewPages(
        for cards: [CardEntry], arrangement: Arrangement? = nil
    ) -> [(layout: PageLayout, sides: [SideImage])] {
        let plan = plan(for: cards, arrangement: arrangement)
        return Array(zip(plan.pages, plan.split(cards.map(\.pageSides))))
    }

    /// The pages as they are saved and printed.
    var outputPages: [OutputPage] {
        let plan = plan
        return zip(plan.pages, plan.split(deck.cardsOnPage.map(\.pageImages))).map(OutputPage.init)
    }

    /// How the plan dealt with cards beyond one page: the page count, or that they were shrunk; nil otherwise.
    var overflowNote: String? {
        let plan = plan
        if plan.pages.count > 1 { return loc("Pages: \(plan.pages.count)") }
        if let scale = plan.pages.first?.scale, scale < 1 { return loc("The cards were scaled down to fit on \(settings.paper.title).") }
        return nil
    }

    /// Folder the save panel opens in: where the user saved last time, else Documents.
    var exportFolder: URL {
        defaults.url(for: .lastExportFolder) ?? URL.documentsDirectory
    }

    /// Builds the PDF off the main actor, then asks the window for a place to save it; `fileName` is the name the
    /// save sheet built (`Surname_Name_Date_Type`), else the deck's own.
    func savePDF(fileName: String? = nil) async {
        isBusy = true
        defer { isBusy = false }
        do {
            if let export = try await pagePDF(fileName: fileName) { exportRequest = export }
        } catch {
            board.present(error)
        }
    }

    /// The PDF `savePDF` hands to the save panel (also what the Shortcuts scan returns); nil when nothing is on the page.
    func pagePDF(fileName: String? = nil) async throws -> PDFExport? {
        let pages = outputPages
        guard let first = pages.first else { return nil }
        let data = try await processor.pdfData(pages, limit: settings.fileSizeLimit, searchable: false,
                                               grayscale: settings.blackAndWhite, password: settings.pdfPassword,
                                               watermark: settings.watermark)
        let summary = [settings.paper.title, pages.count > 1 ? loc("Pages: \(pages.count)") : nil, first.layout.arrangement.title]
        let name = fileName.map(CardDeck.limitedFileBaseName) ?? deck.fileBaseName
        return PDFExport(data: data, fileName: name, summary: summary.compactMap(\.self).joined(separator: " · "))
    }

    /// The PDF `savePDF` would write with the current settings, for a preview; nil when nothing is on the page.
    func previewPDF() async -> Data? {
        let pages = outputPages
        guard !pages.isEmpty else { return nil }
        // No password: the preview must open without one.
        return try? await processor.pdfData(pages, limit: settings.fileSizeLimit, searchable: false, grayscale: settings.blackAndWhite,
                                            watermark: settings.watermark)
    }

    /// Result of the save panel; returns the saved file so the window can reveal it in Finder.
    func finishExport(_ result: Result<URL, any Error>) -> URL? {
        let export = pendingExport
        // The PDF has been handed to the panel; do not keep the scans' bytes around any longer.
        defer { exportRequest = nil; pendingExport = nil }
        switch result {
        case .success(let url):
            defaults.set(url.deletingLastPathComponent(), for: .lastExportFolder)
            let size = Int64(export?.data.count ?? 0).formatted(.byteCount(style: .file))
            board.report(loc("Saved: \(url.lastPathComponent) — \(size) · \(export?.summary ?? settings.paper.title)"))
            return url
        case .failure(let error):
            board.present(error)
            return nil
        }
    }

    /// Sends the page straight to a printer at 100 % scale (real card size).
    func printPage() async {
        let pages = outputPages
        guard !pages.isEmpty else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            // Full quality for paper.
            let data = try await processor.pdfData(pages, searchable: false, grayscale: settings.blackAndWhite,
                                                   watermark: settings.watermark)
            board.status = loc("Opening the print panel…")
            printRequest = PrintJob(data: data, title: deck.fileBaseName)
        } catch {
            board.present(error)
        }
    }

    /// The print panel closed: say whether the job went out, and warn about paper that does not suit the layout.
    func printFinished(sent: Bool, warnings: [String]) {
        if sent {
            board.report(loc("Print job sent (\(settings.paper.title), \(OutputSettings.fullScale) scale – cards at real size)."))
            board.warning = warnings.isEmpty ? nil : warnings.joined(separator: "\n")
        } else {
            board.report(loc("Printing canceled."))
        }
    }

    /// Asks the window for images or PDFs; each file is added the way a drop adds it.
    func requestFiles() {
        importRequest = .files
    }

    /// Asks the window for the folder that receives one PDF per card.
    func requestFolderExport() {
        importRequest = .folder
    }

    /// The folder panel was closed without a choice.
    func folderNotChosen() {
        board.report(loc("No folder chosen. You can try again with “Save to Folder…”."))
    }

    /// One PDF per card in `folder`, named after each card's template; returns the files written so the
    /// window can reveal them in Finder.
    func exportSeparatePages(_ cards: [CardEntry], to folder: URL) async -> [URL] {
        isBusy = true
        defer { isBusy = false }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let jobs = pageJobs(cards, in: folder)
        var written: [URL] = []
        var failures: [(name: String, error: any Error)] = []
        for job in jobs {
            // Write next to the target under a hidden name, then move into place: no half-written PDFs.
            let partial = folder.appending(path: ".\(UUID().uuidString).pdf.part")
            do {
                try await processor.writePDF([job.page], to: partial, limit: settings.fileSizeLimit, searchable: false,
                                             grayscale: settings.blackAndWhite, password: settings.pdfPassword,
                                             watermark: settings.watermark)
                try FileManager.default.moveItem(at: partial, to: job.url)
                written.append(job.url)
            } catch {
                try? FileManager.default.removeItem(at: partial)
                failures.append((job.url.lastPathComponent, error))
                if error is CancellationError { break }
            }
        }
        if !written.isEmpty {
            board.report(loc("Saved: \(written.map(\.lastPathComponent).formatted(.list(type: .and)))"))
        }
        if let first = failures.first {
            let names = failures.map(\.name).formatted(.list(type: .and))
            board.warning = loc("Not saved: \(names)") + " " + first.error.localizedDescription
            if written.isEmpty { board.report(loc("Saving failed.")) }
        }
        return written
    }

    private struct PageJob {
        let page: OutputPage
        let url: URL
    }

    /// `Personalausweis.pdf`, `Personalausweis_2.pdf`, …; never overwrites a file already in the folder.
    private func pageJobs(_ cards: [CardEntry], in folder: URL) -> [PageJob] {
        let cards = cards.filter { !$0.pageImages.isEmpty }
        let suggestedNames = cards.map {
            (IntelligenceSettings.shared.policy.suggestFileNames ? $0.suggestedFileName : nil) ?? ASCIIName.fileName(for: [$0.name])
        }
        let names = FileNaming.uniqueNames(for: suggestedNames) { name in
            FileManager.default.fileExists(atPath: folder.appending(path: name + ".pdf").path)
        }
        return zip(cards, names).map { entry, name in
            let images = entry.pageImages
            let layout = PageLayout(cards: [images.map(\.sizeInMillimeters)], arrangement: settings.arrangement,
                                    page: settings.paper.size)
            return PageJob(page: OutputPage(layout: layout, images: images), url: folder.appending(path: name + ".pdf"))
        }
    }
}
