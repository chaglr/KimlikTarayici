import KimlikCore
import SwiftUI

/// Çoklu mode: the step header, one row per card found (front and back), and the actions of the step.
struct BatchWorkspace: View {
    @Environment(AppState.self) private var state

    private var batch: BatchSession { state.batch.session }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ZStack {
                BatchCardList(batch: batch)
                if state.scanner.isScanning {
                    ScanProgressOverlay(phase: state.scanner.phase, progress: state.scanner.progress) { state.scanner.cancel() }
                        .transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 16))
            .background(Theme.surface, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                state.scanner.isScanning ? Theme.accent.opacity(0.6) : Theme.surfaceStroke, lineWidth: 1
            ))
            .frame(maxHeight: .infinity)
            if let warning = state.board.warning {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.warning.opacity(0.10), in: .rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.warning.opacity(0.35), lineWidth: 1))
            }
            actions
            Text(state.board.status)
                .font(.callout)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
        .padding(14)
        .animation(.easeInOut(duration: 0.3), value: state.scanner.isScanning)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(verbatim: "\(batch.phase.number)")
                .font(Theme.display(52))
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text(batch.phase.title).font(Theme.display(34))
                Text(batch.phase.instruction)
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if !batch.items.isEmpty {
                StatColumn(value: "\(batch.items.count)", caption: loc("kart bulundu"), size: 30)
            }
        }
        .padding(.horizontal, 4)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button {
                Task { await state.batch.runStep() }
            } label: {
                Label(state.batch.stepTitle, systemImage: batch.phase == .done ? "plus" : "scanner")
            }
            .buttonStyle(.pillProminent)
            .disabled(!state.batch.canRunStep)
            if batch.phase == .backs {
                if batch.backCountMismatch != nil {
                    Button("Yine de devam et") { state.batch.acceptMismatchedBacks() }
                        .buttonStyle(.pill)
                        .disabled(state.scanner.isScanning)
                }
                Button("Arka yüz yok") { state.batch.skipBacks() }
                    .buttonStyle(.pill)
                    .disabled(state.scanner.isScanning)
                    .help("Kartların arka yüzü yok (ör. pasaport): yalnız ön yüzlerle devam et")
            }
            if batch.phase == .done { doneActions }
            Spacer(minLength: 8)
            if batch.phase != .done, batch.phase != .fronts || !batch.items.isEmpty {
                Button("Baştan başla", systemImage: "arrow.counterclockwise") { state.batch.restart() }
                    .buttonStyle(.pill)
                    .disabled(state.scanner.isScanning)
                    .help("Bu çoklu taramayı bırakıp ön yüzlerden yeniden başla; listeye eklenen kartlar kalır")
            }
        }
    }

    @ViewBuilder
    private var doneActions: some View {
        if batch.layout == .separatePages {
            Button(batch.savedFolder == nil ? loc("Klasöre Kaydet…") : loc("Yeniden Kaydet…"), systemImage: "folder") {
                state.export.requestFolderExport()
            }
            .buttonStyle(.pill)
        } else {
            Button("PDF Kaydet…", systemImage: "square.and.arrow.down") { Task { await state.savePDF() } }
                .buttonStyle(.pill)
                .disabled(!state.canSave)
            Button("Yazdır…", systemImage: "printer") { Task { await state.printPage() } }
                .buttonStyle(.pill)
                .disabled(!state.canSave)
        }
    }
}

/// The cards in glass order: number, front, back; dashed placeholders for what is still to be scanned.
private struct BatchCardList: View {
    let batch: BatchSession

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if batch.items.isEmpty {
                    ForEach(1...2, id: \.self) { number in
                        row(number: number, front: nil, back: nil, name: nil)
                    }
                    .opacity(0.7)
                } else {
                    ForEach(Array(batch.items.enumerated()), id: \.element.id) { index, item in
                        row(number: index + 1, front: item.front.thumbnail, back: item.back?.thumbnail, name: item.template?.name)
                    }
                }
            }
            .padding(14)
        }
        .scrollIndicators(.automatic)
    }

    private func row(number: Int, front: CGImage?, back: CGImage?, name: String?) -> some View {
        HStack(spacing: 14) {
            Text(verbatim: "\(number)")
                .font(Theme.display(30))
                .monospacedDigit()
                .foregroundStyle(front == nil ? Theme.textTertiary : Theme.textPrimary)
                .frame(width: 34)
            CardThumbnail(image: front, placeholder: CardSide.front.title)
            CardThumbnail(image: back, placeholder: backPlaceholder(hasFront: front != nil))
            if let name {
                Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.accent).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func backPlaceholder(hasFront: Bool) -> String {
        switch batch.phase {
        case .fronts, .backs: CardSide.back.title
        case .choosing, .naming, .done: hasFront ? loc("Arka yüz yok") : CardSide.back.title
        }
    }
}

/// A scanned side at card proportions, or a dim ring in a dashed outline while it is still missing.
struct CardThumbnail: View {
    /// The side's thumbnail (`SideImage.thumbnail`).
    let image: CGImage?
    let placeholder: String
    var maxWidth: CGFloat = 220

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 6))
                    .padding(6)
            } else {
                ParticleRing(progress: nil, particleCount: 120).opacity(0.15).padding(6)
                Text(placeholder).themeLabel()
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
        .frame(maxWidth: maxWidth)
        .background(Color.black.opacity(0.25), in: .rect(cornerRadius: 10))
        .overlay {
            if image == nil {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Theme.surfaceStroke, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            } else {
                RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.surfaceStroke, lineWidth: 1)
            }
        }
    }
}
