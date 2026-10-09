import KimlikCore
import SwiftUI

/// Front and back of the selected card side by side, with warnings and the status line underneath.
struct ScanWorkspace: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: 12) {
                SideTile(side: .front)
                SideTile(side: .back)
            }
            Spacer(minLength: 0)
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
            Text(state.board.status)
                .font(.callout)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
        .padding(14)
    }
}

/// One side of the card: the image (drag to crop by hand) with its controls on a dark surface.
struct SideTile: View {
    let side: CardSide
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flashing = false

    private var isUsed: Bool { state.deck.selectedCard.sides.contains(side) }
    private var image: ScanImage? { state.deck.image(for: side) }
    private var isScanningThis: Bool { state.scanner.scanningSide == side }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(side.title).themeLabel()
                Spacer()
                if let size = image?.sizeInMillimeters {
                    Text(verbatim: "\(size.width.oneDecimal) × \(size.height.oneDecimal) mm")
                        .font(.caption).monospacedDigit().foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 4)
            ZStack(alignment: .bottom) {
                // Card-shaped tiles (3:2) keep the layout compact instead of tall empty panels.
                RoundedRectangle(cornerRadius: 16).fill(Theme.surface)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scaleEffect(flashing ? 0.97 : 1)
                    .opacity(flashing ? 0.6 : 1)
                if isScanningThis {
                    ScanProgressOverlay(phase: state.scanner.phase, progress: state.scanner.progress) { state.scanner.cancel() }
                        .clipShape(.rect(cornerRadius: 16))
                        .transition(.opacity)
                }
                if isUsed && !isScanningThis { controls.padding(10) }
            }
            .aspectRatio(1.5, contentMode: .fit)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                isScanningThis || flashing ? Theme.accent.opacity(0.6) : Theme.surfaceStroke, lineWidth: 1
            ))
        }
        .onChange(of: state.scanner.scanningSide) { old, new in
            guard old == side, new == nil, image != nil else { return }
            flashing = true
        }
        // Briefly dims and springs the freshly scanned image in.
        .task(id: flashing) {
            guard flashing else { return }
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.65)) {
                flashing = false
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !isUsed {
            emptyState(title: loc("Arka yüz yok"), detail: loc("Bu belge türü tek yüzlü."), ring: false)
        } else if let image {
            CropImageView(image: image) { rect in Task { await state.deck.crop(side, to: rect) } }
                .padding(EdgeInsets(top: 12, leading: 12, bottom: 56, trailing: 12))
        } else {
            emptyState(title: loc("Henüz taranmadı"), detail: loc("Kartı cama koyup “Sıradakini Tara”ya basın."), ring: true)
        }
    }

    private func emptyState(title: String, detail: String, ring: Bool) -> some View {
        ZStack {
            if ring { ParticleRing(progress: nil, particleCount: 220).opacity(0.25).padding(8) }
            VStack(spacing: 4) {
                Text(title).themeLabel()
                Text(detail).font(.caption).foregroundStyle(Theme.textTertiary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
        }
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Button(image == nil ? loc("Tara") : loc("Yeniden tara"), systemImage: "scanner") {
                Task { await state.scanner.scan(side) }
            }
            .disabled(!state.scanner.canStart)
            .help(state.connection.printer.health == .unreachable ? loc("Tarayıcıya ulaşılamıyor") : loc("Bu yüzü tara"))
            Button("Dosyadan", systemImage: "folder") { state.export.requestImport(side) }
                .labelStyle(.iconOnly)
                .help("Görüntü veya PDF dosyasından al")
            Button("Döndür", systemImage: "rotate.right") { Task { await state.deck.rotate(side) } }
                .labelStyle(.iconOnly)
                .help("90° döndür")
                .disabled(image == nil)
            Button("Sıfırla", systemImage: "arrow.uturn.backward") { Task { await state.deck.reset(side) } }
                .labelStyle(.iconOnly)
                .help("Kırpmayı sıfırla; sonra kartın çevresini sürükleyerek elle seçebilirsiniz")
                .disabled(image == nil)
        }
        .buttonStyle(.plain)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.7), in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.surfaceStroke, lineWidth: 1))
    }
}
