import Foundation
import BeamScanCore

extension AppState {
    var canDeleteSelection: Bool {
        guard !scanner.isScanning, !isImporting else { return false }
        switch scanMode {
        case .single, .multi:
            return (scanMode == .single || batch.session.phase == .done) && deck.selectedCardID != nil
        case .photos: return photos.photos.contains { $0.id == photos.selectedID }
        case .documents: return documents.canEdit && documents.pages.contains { $0.id == documents.selectedID }
        }
    }

    func deleteSelection(undoManager: UndoManager?) {
        guard canDeleteSelection else { return }
        switch scanMode {
        case .single, .multi:
            guard let selection = deck.selectedCardID,
                  let index = deck.cards.firstIndex(where: { $0.id == selection }) else { return }
            let card = deck.cards[index]
            let needsPlaceholder = deck.cards.count == 1
            deck.remove([selection])
            let placeholderID = needsPlaceholder ? deck.cards.first?.id : nil
            deck.cardAwaitingTemplate = nil
            // Each delete keeps a snapshot of a whole card; a bounded history keeps memory in check.
            undoManager?.levelsOfUndo = 20
            undoManager?.registerUndo(withTarget: deck) { target in
                if let placeholderID { target.cards.removeAll { $0.id == placeholderID && $0.images.isEmpty } }
                target.restore(card, at: index)
                target.selectedCardID = selection
            }
        case .photos:
            guard let selection = photos.selectedID,
                  let index = photos.photos.firstIndex(where: { $0.id == selection }) else { return }
            let entry = photos.photos[index]
            photos.remove(selection)
            photos.selectedID = nil
            undoManager?.registerUndo(withTarget: photos) { $0.restoreDeleted(entry, at: index) }
        case .documents:
            guard let selection = documents.selectedID,
                  let index = documents.pages.firstIndex(where: { $0.id == selection }) else { return }
            let entry = documents.pages[index]
            documents.delete(selection)
            documents.selectedID = nil
            undoManager?.registerUndo(withTarget: documents) { $0.restoreDeleted(entry, at: index) }
        }
        undoManager?.setActionName(loc("Delete"))
    }

    /// Clear All waits for scans, imports, page edits, exports, an open save panel and a share being prepared.
    var canClearAll: Bool {
        acceptsDrops && !isPreparingShare && !export.isBusy && export.exportRequest == nil && !photos.isSaving
    }

    /// "Clear All", for privacy at a front desk: cancels recognition and removes every ID card, photo and document
    /// page, the undo history (its entries hold the removed images) and the private temporary files except the
    /// latest share's. Deliberately not undoable.
    func clearAll(undoManager: UndoManager?, temporaryFolder: URL = PrivateTemp.directory) {
        guard canClearAll else { return }
        scanner.severalCards = nil
        batch.restart()
        deck.remove(deck.cards.map(\.id))
        deck.cardAwaitingTemplate = nil
        photos.removeAll()
        documents.removeAll()
        export.forgetLastSave()
        scanner.processor.cancelRecognition()
        IntelligenceActivity.shared.reset()
        undoManager?.removeAllActions()
        PrivateTemp.removeContents(of: temporaryFolder, keeping: lastShareFolder)
        board.warning = nil
        tabWarnings.removeAll()
        board.report(loc("Everything was cleared."))
    }

    /// Whether a drop can start an import now; the drop target and its highlight share this check.
    var acceptsDrops: Bool { !isImporting && documents.canEdit }

    /// Why a drop of `urls` is refused, or nil when it is accepted.
    static func dropRefusal(_ urls: [URL], acceptsDrops: Bool) -> String? {
        if !acceptsDrops { return loc("Wait for the current scan or import to finish, then drop the files again.") }
        if !urls.contains(where: InputFileTypes.accepts) {
            return loc("Only images (PNG, JPEG, HEIC, TIFF) and PDF files can be dropped.")
        }
        return nil
    }

    /// Runs one import in its own task, so the Cancel command can stop it.
    func startImport(_ urls: [URL]) {
        importTask = Task { await importDroppedFiles(urls) }
    }

    func cancelImport() {
        importTask?.cancel()
    }

    func importDroppedFiles(_ urls: [URL]) async {
        guard !scanner.isScanning, !isImporting, documents.canEdit else { return }
        isImporting = true
        var skippedPages = false
        // Pages kept across one import: a drop of many large PDFs must not fill memory.
        var pagesLeft = DocumentsController.maxPages
        defer {
            isImporting = false
            presentImportWarning(pagesSkipped: skippedPages)
        }
        let mode = scanMode
        if mode == .multi, batch.session.phase != .done { scanMode = .single }
        for url in InputFileTypes.admitted(urls) {
            guard !Task.isCancelled, pagesLeft > 0 else { break }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let result = try await scanner.processor.run { try ImageLoader.loadPages(Data(contentsOf: url)) }
                skippedPages = skippedPages || result.skippedPages > 0
                if result.images.count > pagesLeft { board.warning = loc("Only the first 200 pages were kept.") }
                pagesLeft -= try await add(result, mode: mode, limit: pagesLeft)
            } catch { board.present(error) }
        }
    }

    /// Adds the first `limit` pages of one file in the given mode; returns how many were added.
    private func add(_ result: ImageLoadResult, mode: ScanMode, limit: Int) async throws -> Int {
        let images = Array(result.images.prefix(limit))
        switch mode {
        case .photos: try await photos.importImages(images)
        case .documents: try await documents.importImages(images)
        case .single, .multi:
            for (image, detection) in zip(images, result.detectionPages) { try await acceptCardPage(image, detection: detection) }
        }
        return images.count
    }

    /// Every card on a page becomes a card in the deck. Two cards on one page are one ID card: front and back.
    private func acceptCardPage(_ image: ScanImage, detection: ScanImage) async throws {
        let sides = try await scanner.processor.run { MultiCard.cardSides(in: image, detection: detection) }
        if sides.isEmpty {
            if !deck.selectedCard.images.isEmpty { deck.addCard() }
            try await deck.accept(image, for: .front, cardID: deck.selectedCard.id, asksType: false)
            return
        }
        for side in sides {
            guard let front = image.cropped(to: side.front) else { continue }
            if !deck.selectedCard.images.isEmpty { deck.addCard() }
            let cardID = deck.selectedCard.id
            try await deck.accept(front, for: .front, cardID: cardID, asksType: false)
            if let rect = side.back, let back = image.cropped(to: rect) {
                try await deck.accept(back, for: .back, cardID: cardID, asksType: false)
            }
        }
    }

    private func presentImportWarning(pagesSkipped: Bool) {
        guard pagesSkipped else { return }
        let warning = loc("Only the first 50 pages were imported.")
        board.warning = [board.warning, warning].compactMap { $0 }.joined(separator: "\n")
    }

    var canShare: Bool {
        guard !scanner.isScanning, !isImporting, !isPreparingShare else { return false }
        switch scanMode {
        case .photos: return photos.canSave
        case .documents: return documents.canSave
        case .single, .multi: return batch.redactionsInFlight == 0 && outputCards.contains { !$0.pageImages.isEmpty }
        }
    }

    func prepareShare() async {
        guard canShare else { return }
        isPreparingShare = true
        defer { isPreparingShare = false }
        let folder = PrivateTemp.directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        lastShareFolder = folder
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var urls: [URL] = []
            // Photos and Documents are shared in the format chosen for saving: image files, or one PDF.
            let images = scanMode == .photos ? photos.photos.map(\.image) : documents.pages.map(\.image)
            let imageFormat = scanMode == .photos ? photos.format.imageFormat : scanMode == .documents ? documents.format.imageFormat : nil
            if let imageFormat {
                let prefix = scanMode == .photos ? "Photo" : "Page"
                for (index, image) in images.enumerated() {
                    let url = folder.appending(path: "\(prefix)_\(index + 1).\(imageFormat.fileExtension)")
                    try await scanner.processor.writePhoto(image, format: imageFormat, to: url)
                    urls.append(url)
                }
            } else if scanMode == .multi, batch.session.layout == .separatePages {
                for (index, card) in outputCards.enumerated() where !card.pageImages.isEmpty {
                    let plan = export.plan(for: [card])
                    let pages = zip(plan.pages, plan.split([card.pageImages])).map(OutputPage.init)
                    let url = folder.appending(path: "Card_\(index + 1).pdf")
                    try await scanner.processor.writePDF(pages, to: url, limit: settings.fileSizeLimit, searchable: false,
                                                         grayscale: settings.blackAndWhite, password: settings.pdfPassword,
                                                         watermark: settings.watermark)
                    urls.append(url)
                }
            } else {
                let pages: [OutputPage]
                if scanMode == .documents {
                    pages = documents.outputPages
                } else if scanMode == .photos {
                    pages = settings.pages(for: images)
                } else {
                    let cards = outputCards
                    let plan = export.plan(for: cards)
                    pages = zip(plan.pages, plan.split(cards.map(\.pageImages))).map(OutputPage.init)
                }
                let url = folder.appending(path: "Scan.pdf")
                // Only documents get the OCR text layer; ID card PDFs stay image-only.
                let searchable = scanMode == .documents && settings.searchablePDF
                try await scanner.processor.writePDF(pages, to: url, limit: settings.fileSizeLimit, searchable: searchable,
                                                     grayscale: settings.blackAndWhite, password: settings.pdfPassword,
                                                     watermark: [.single, .multi].contains(scanMode) ? settings.watermark : "")
                urls = [url]
            }
            shareURLs = urls
        } catch {
            try? FileManager.default.removeItem(at: folder)
            board.present(error)
        }
    }
}
