import KimlikCore
import SwiftUI

/// The top bar: the scanner status and the mode switch on the left, the one prominent scan action in the
/// middle, the panel toggle on the right. Controls float on Liquid Glass.
struct TopBar: View {
    @Environment(AppState.self) private var state
    @Binding var showsInspector: Bool

    var body: some View {
        HStack(spacing: 10) {
            ScannerStatusControl(connection: state.connection)
            ModePicker(mode: Bindable(state).scanMode)
                .layoutPriority(2)
                .disabled(state.scanner.isScanning)
            Spacer(minLength: 12)
            mainAction
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .controlSize(.large)
                .layoutPriority(1)
            Spacer(minLength: 12)
            IntelligenceIndicator()
            Button("Share…", systemImage: "square.and.arrow.up") {
                Task { await state.prepareShare() }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .disabled(!state.canShare)
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { showsInspector.toggle() }
            } label: {
                // Colour on the icon only: a style set on the button itself would also override the system's
                // dimmed look and leave the glass looking blank.
                // The window tint colours this glass in the accent, so the icon stays in the primary colour.
                Image(systemName: "sidebar.right")
                    .foregroundStyle(Theme.textPrimary)
            }
            .accessibilityLabel("Preview")
            .accessibilityAddTraits(showsInspector ? .isSelected : [])
            .buttonStyle(.glass)
            .tint(nil)
            .controlSize(.large)
            .help("Show/hide the A4 preview panel (⌥⌘I)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// The label colour of the prominent action: readable on the accent, plain secondary when it is disabled.
    private var mainActionStyle: Color {
        let enabled = switch state.scanMode {
        case .single: state.scanner.canStart
        case .multi: state.batch.canRunStep
        case .photos: state.photos.canScan
        case .documents: state.documents.canEdit
        }
        return enabled ? Theme.onAccent : Theme.textSecondary
    }

    /// ⌘T (Scan menu): the next missing side in Single mode, the current batch step in Batch mode.
    @ViewBuilder
    private var mainAction: some View {
        if state.scanMode == .documents {
            Button {
                Task { await state.documents.scan() }
            } label: {
                Label(loc("Scan Documents"), systemImage: "doc.on.doc")
                    .foregroundStyle(mainActionStyle)
            }
            .disabled(!state.documents.canEdit)
        } else if state.scanMode == .multi {
            Button {
                Task { await state.batch.runStep() }
            } label: {
                Label(state.batch.stepTitle, systemImage: state.scanner.isScanning ? "hourglass" : "square.stack.3d.down.right")
                    .lineLimit(1)
                    .foregroundStyle(mainActionStyle)
            }
            .disabled(!state.batch.canRunStep)
            .help("⌘T – next step of the batch scan")
        } else if state.scanMode == .photos {
            Button {
                Task { await state.photos.scanPhotos() }
            } label: {
                Label("Scan Photos", systemImage: state.scanner.isScanning ? "hourglass" : "photo.on.rectangle.angled")
                    .lineLimit(1)
                    .foregroundStyle(mainActionStyle)
            }
            .disabled(!state.photos.canScan)
            .help("⌘T – scans every photo on the glass at the highest resolution")
        } else {
            Button {
                Task { await state.scanNext() }
            } label: {
                Label(state.deck.nextStepTitle, systemImage: state.scanner.isScanning ? "hourglass" : "scanner")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(mainActionStyle)
            }
            .disabled(!state.scanner.canStart)
            .help("⌘T – scans the next missing side")
        }
    }
}

/// The scan mode switch, as wide as the window allows: text segments, then symbol segments, then a menu.
private struct ModePicker: View {
    @Binding var mode: ScanMode

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Picker("Mode", selection: $mode) {
                ForEach(ScanMode.allCases) { mode in
                    Label { Text(verbatim: mode.title) } icon: { Image(systemName: mode.symbol) }
                        .fixedSize()
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Picker("Mode", selection: $mode) {
                ForEach(ScanMode.allCases) { mode in
                    Image(systemName: mode.symbol).accessibilityLabel(mode.title).help(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Picker("Mode", selection: $mode) {
                ForEach(ScanMode.allCases) { mode in
                    Label { Text(verbatim: mode.title) } icon: { Image(systemName: mode.symbol) }.tag(mode)
                }
            }
            .pickerStyle(.menu)
            .fixedSize()
        }
        .labelsHidden()
        .help("""
            Single: one card at a time. Batch: all cards on the glass. \
            Photos: old photos at the highest resolution. Documents: pages from the feeder.
            """)
    }
}
