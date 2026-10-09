import Foundation
import KimlikCore

/// Saving and printing the page: the PDF is built off the main actor, the window shows the panels.
extension AppState {
    /// Builds the PDF off the main actor, then asks the window for a place to save it.
    func savePDF() async {
        guard canSave, let layout else { return }
        do {
            let data = try await processor.pdfData(outputPages, limit: fileSizeLimit)
            exportRequest = PDFExport(data: data, fileName: fileBaseName, summary: "A4 · \(layout.arrangement.title)")
        } catch {
            present(error)
        }
    }

    /// Folder the save panel opens in: where the user saved last time, else Documents.
    var exportFolder: URL {
        defaults.url(forKey: "lastExportFolder") ?? URL.documentsDirectory
    }

    /// Result of the save panel; returns the saved file so the window can reveal it in Finder.
    func finishExport(_ result: Result<URL, any Error>) -> URL? {
        defer { exportRequest = nil }
        let export = pendingExport
        switch result {
        case .success(let url):
            defaults.set(url.deletingLastPathComponent(), forKey: "lastExportFolder")
            let size = Int64(export?.data.count ?? 0).formatted(.byteCount(style: .file))
            status = loc("Kaydedildi: \(url.lastPathComponent) — \(size) · \(export?.summary ?? "A4")")
            return url
        case .failure(let error):
            present(error)
            return nil
        }
    }

    /// Sends the page straight to a printer at 100 % scale (real card size).
    func printPage() async {
        let pages = outputPages
        guard canSave, !pages.isEmpty else { return }
        do {
            // Full quality for paper.
            let data = try await processor.pdfData(pages)
            printRequest = PrintJob(data: data, title: fileBaseName)
            status = loc("Yazdırma işi gönderildi (A4, \(Self.fullScale) ölçek – kartlar gerçek boyutta).")
        } catch {
            present(error)
        }
    }
}
