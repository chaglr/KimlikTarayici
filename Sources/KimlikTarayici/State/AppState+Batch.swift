import Foundation
import KimlikCore

/// Çoklu tarama: every card on the glass in one pass, fronts first, then the backs in the same order.
extension AppState {
    var batchStepTitle: String {
        switch batch.phase {
        case .fronts: loc("Ön Yüzleri Tara")
        case .backs where batch.backCountMismatch != nil: loc("Arka Yüzleri Yeniden Tara")
        case .backs: loc("Arka Yüzleri Tara")
        case .choosing: loc("Nasıl Kaydedilsin?")
        case .naming: loc("Kartları Adlandır")
        case .done: loc("Yeni Çoklu Tarama")
        }
    }

    var canRunBatchStep: Bool {
        switch batch.phase {
        case .fronts, .backs: canStartScan
        case .choosing, .naming, .done: !isScanning
        }
    }

    /// The primary action of the current step (⌘T in Çoklu mode).
    func runBatchStep() async {
        switch batch.phase {
        case .fronts: await scanBatchPass(.front)
        case .backs: await scanBatchPass(.back)
        case .choosing, .naming: batch.showsChoice = true
        case .done: restartBatch()
        }
    }

    func restartBatch() {
        guard !isScanning else { return }
        batch = BatchSession()
        warning = nil
        status = BatchPhase.fronts.instruction + " " + loc("Sonra “Ön Yüzleri Tara”ya basın.")
    }

    /// "Arka yüz yok": the cards have no back worth scanning (passport data pages, for example).
    func skipBacks() {
        guard batch.phase == .backs, !isScanning else { return }
        for index in batch.items.indices { batch.items[index].back = nil }
        batch.backCountMismatch = nil
        warning = nil
        status = loc("Arka yüzler atlandı; kartlar yalnız ön yüzle kaydedilecek.")
        askForLayout()
    }

    /// Keeps the backs paired by order although their number did not match the fronts.
    func acceptMismatchedBacks() {
        guard batch.phase == .backs, batch.backCountMismatch != nil else { return }
        batch.backCountMismatch = nil
        warning = nil
        askForLayout()
    }

    private func askForLayout() {
        batch.phase = .choosing
        batch.showsChoice = true
    }

    private func scanBatchPass(_ side: CardSide) async {
        let pass = side == .front ? loc("Ön yüzler") : loc("Arka yüzler")
        let message = side == .front
            ? loc("Ön yüzler taranıyor (\(dpi) dpi)… Kapağı açmayın.")
            : loc("Arka yüzler taranıyor (\(dpi) dpi)… Kapağı açmayın.")
        await runScan(side, status: message) {
            try await self.performBatchScan(side, pass: pass)
        }
    }

    private func performBatchScan(_ side: CardSide, pass: String) async throws {
        let client = try await client()
        let caps = try await resolvedCapabilities(client)
        enter(.preview)
        status = loc("\(pass): hızlı ön izleme taranıyor…")
        let preview = try await previewImage(client, caps: caps)
        enter(.locating)
        let rects = await ImageWork.run { MultiCard.detectCards(in: preview) }
        // Several objects on the glass are the point here; only the open lid is worth a warning.
        let glassNotes = await ImageWork.run {
            AutoCrop.glassWarnings(in: preview).filter { $0 != .severalObjects }.map(\.message)
        }
        guard let first = rects.first, let region = MultiCard.scanRegion(for: rects, previewDPI: preview.dpi) else {
            status = loc("\(pass): camda kart bulunamadı.")
            let hint = loc("""
                Camda kart bulunamadı. Kartları kenarlardan 3–5 mm içeride, aralarında en az 1 cm boşlukla \
                yerleştirin, kapağı kapatıp yeniden tarayın.
                """)
            warning = ([hint] + glassNotes).joined(separator: "\n")
            return
        }
        status = loc("\(rects.count) kart bulundu.") + " " + loc("Yalnızca kartların bölgesi \(dpi) dpi taranıyor…")
        expectScan(of: rects.dropFirst().reduce(first) { $0.union($1) }, in: preview)
        enter(.scanning)
        let data = try await client.scanPlaten(dpi: dpi, color: color, capabilities: caps, region: region)
        enter(.processing)
        let (scanDPI, previewDPI) = (Double(dpi), preview.dpi)
        // A back has the size of the front at the same position.
        let expected = side == .back ? batch.items.map(\.front.cardSize) : []
        let cut = try await ImageWork.perform {
            let scan = try ImageLoader.load(data, dpi: scanDPI)
            let crops = MultiCard.crops(of: rects, previewDPI: previewDPI, from: scan, region: region)
            return crops.enumerated().map { index, crop in
                (crop, Deskew.extractCard(from: crop, expectedSize: index < expected.count ? expected[index] : nil))
            }
        }
        let sides = cut.map { SideImage(original: $0.0, current: $0.1.image, cardSize: $0.1.cardSize) }
        var notes = glassNotes + Self.edgeNotes(rects, in: preview)
        for (index, card) in cut.map(\.1).enumerated() {
            if !card.foundEdges {
                notes.append(loc("Kart \(index + 1): sınırı bulunamadı; Tekli modda kartı seçip elle kırpabilirsiniz."))
            } else if card.sizeMismatch, side == .back {
                notes.append(loc("Kart \(index + 1): arka yüz ön yüzle aynı ölçüde değil, sıra karışmış olabilir."))
            }
        }
        if side == .front { storeFronts(sides) } else { notes += storeBacks(sides) }
        warning = notes.isEmpty ? nil : notes.joined(separator: "\n")
    }

    private func storeFronts(_ sides: [SideImage]) {
        batch.items = sides.map { BatchItem(front: $0) }
        batch.backCountMismatch = nil
        batch.phase = .backs
        status = loc("\(sides.count) kart bulundu.") + " "
            + loc("Şimdi kartları aynı yerde, aynı sırayla çevirin ve “Arka Yüzleri Tara”ya basın. Arka yüzleri yoksa “Arka yüz yok”.")
    }

    /// Pairs backs with fronts by order; returns a warning when the counts differ.
    private func storeBacks(_ sides: [SideImage]) -> [String] {
        let fronts = batch.items.count
        for index in batch.items.indices { batch.items[index].back = index < sides.count ? sides[index] : nil }
        guard sides.count != fronts else {
            batch.backCountMismatch = nil
            status = loc("\(fronts) kartın arka yüzü eşleşti.")
            askForLayout()
            return []
        }
        batch.backCountMismatch = sides.count
        let paired = min(sides.count, fronts)
        status = loc("Arka yüz sayısı ön yüzlerle uyuşmuyor.")
        return [[
            loc("Kart sayısı: ön yüzler \(fronts), arka yüzler \(sides.count)."),
            loc("Sıraya göre ilk \(paired) kart eşleştirildi."),
            sides.count < fronts ? loc("Kalanların arka yüzü boş kaldı.") : loc("Fazla arka yüzler kullanılmadı."),
            loc("Kartları aynı yerde, aynı sırayla çevirip arka yüzleri yeniden tarayın ya da “Yine de devam et”e basın.")
        ].joined(separator: " ")]
    }

    /// Why a card at the edge of the glass is a problem, after the sentence naming the edges.
    static var edgeAdvice: String {
        loc("Tarayıcı camın en dış ~2 mm'sini göremez, kartın o tarafı kesik çıkar. Kartı kenardan 3–5 mm içeri alıp yeniden tarayın.")
    }

    private static func edgeNotes(_ rects: [CGRect], in preview: ScanImage) -> [String] {
        rects.enumerated().compactMap { index, rect in
            let edges = AutoCrop.touchedEdges(rect, of: preview).map(\.title)
            guard !edges.isEmpty else { return nil }
            return loc("Kart \(index + 1) camın kenarına dayalı (\(edges.joined(separator: ", "))).") + " " + edgeAdvice
        }
    }
}
