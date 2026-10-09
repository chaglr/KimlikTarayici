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

    /// The loaded cards spread over A4 pages (real size, extra pages or shrinking per `settings.overflow`).
    var plan: PagePlan {
        PagePlan(
            cards: deck.cardsOnPage.map { $0.pageImages.map(\.sizeInMillimeters) },
            arrangement: settings.arrangement, sizeMode: settings.sizeMode, overflow: settings.overflow
        )
    }

    /// The preview's pages with the sides placed on each (thumbnails for the small page).
    var previewPages: [(layout: PageLayout, sides: [SideImage])] {
        let plan = plan
        return Array(zip(plan.pages, plan.split(deck.cardsOnPage.map(\.pageSides))))
    }

    /// The pages as they are saved and printed.
    var outputPages: [OutputPage] {
        let plan = plan
        return zip(plan.pages, plan.split(deck.cardsOnPage.map(\.pageImages))).map(OutputPage.init)
    }

    /// How the plan dealt with cards beyond one page: the page count, or that they were shrunk; nil otherwise.
    var overflowNote: String? {
        let plan = plan
        if plan.pages.count > 1 { return loc("Sayfa sayısı: \(plan.pages.count)") }
        if let scale = plan.pages.first?.scale, scale < 1 { return loc("Kartlar A4'e sığmak için küçültüldü.") }
        return nil
    }

    /// Folder the save panel opens in: where the user saved last time, else Documents.
    var exportFolder: URL {
        defaults.url(for: .lastExportFolder) ?? URL.documentsDirectory
    }

    /// Builds the PDF off the main actor, then asks the window for a place to save it.
    func savePDF() async {
        let pages = outputPages
        guard let first = pages.first else { return }
        do {
            let data = try await processor.pdfData(pages, limit: settings.fileSizeLimit)
            let summary = ["A4", pages.count > 1 ? loc("Sayfa sayısı: \(pages.count)") : nil, first.layout.arrangement.title]
            exportRequest = PDFExport(data: data, fileName: deck.fileBaseName, summary: summary.compactMap(\.self).joined(separator: " · "))
        } catch {
            board.present(error)
        }
    }

    /// Result of the save panel; returns the saved file so the window can reveal it in Finder.
    func finishExport(_ result: Result<URL, any Error>) -> URL? {
        defer { exportRequest = nil }
        let export = pendingExport
        switch result {
        case .success(let url):
            defaults.set(url.deletingLastPathComponent(), for: .lastExportFolder)
            let size = Int64(export?.data.count ?? 0).formatted(.byteCount(style: .file))
            board.status = loc("Kaydedildi: \(url.lastPathComponent) — \(size) · \(export?.summary ?? "A4")")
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
        do {
            // Full quality for paper.
            let data = try await processor.pdfData(pages)
            printRequest = PrintJob(data: data, title: deck.fileBaseName)
            board.status = loc("Yazdırma işi gönderildi (A4, \(OutputSettings.fullScale) ölçek – kartlar gerçek boyutta).")
        } catch {
            board.present(error)
        }
    }

    /// Asks the window for an image or PDF file for `side` of the selected card.
    func requestImport(_ side: CardSide) {
        importRequest = .image(side)
    }

    /// Asks the window for the folder that receives one A4 PDF per card.
    func requestFolderExport() {
        importRequest = .folder
    }

    /// The folder panel was closed without a choice.
    func folderNotChosen() {
        board.status = loc("Klasör seçilmedi. “Klasöre Kaydet…” ile yeniden deneyebilirsiniz.")
    }

    /// One A4 PDF per card in `folder`, named after each card's template; returns the files written so the
    /// window can reveal them in Finder.
    func exportSeparatePages(_ cards: [CardEntry], to folder: URL) async -> [URL] {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let jobs = pageJobs(cards, in: folder)
        do {
            for job in jobs {
                try await processor.writePDF([job.page], to: job.url, limit: settings.fileSizeLimit)
            }
            board.status = loc("Kaydedildi: \(jobs.map(\.url.lastPathComponent).formatted(.list(type: .and)))")
            return jobs.map(\.url)
        } catch {
            board.present(error)
            return []
        }
    }

    private struct PageJob {
        let page: OutputPage
        let url: URL
    }

    /// `Personalausweis.pdf`, `Personalausweis_2.pdf`, …; never overwrites a file already in the folder.
    private func pageJobs(_ cards: [CardEntry], in folder: URL) -> [PageJob] {
        var used: Set<String> = []
        return cards.compactMap { entry in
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
            let layout = PageLayout(
                cards: [images.map(\.sizeInMillimeters)], arrangement: settings.arrangement, sizeMode: settings.sizeMode
            )
            return PageJob(page: OutputPage(layout: layout, images: images), url: folder.appending(path: name + ".pdf"))
        }
    }
}
