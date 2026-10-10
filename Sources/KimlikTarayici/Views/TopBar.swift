import KimlikCore
import SwiftUI

/// The top bar: the scanner status and the mode switch on the left, the one prominent scan action in the
/// middle, the panel toggle on the right. Controls float on Liquid Glass.
struct TopBar: View {
    @Environment(AppState.self) private var state
    @Binding var showsInspector: Bool
    @Binding var showsCardList: Bool
    /// Clears the traffic lights, which sit over the top-left corner while the card list is hidden.
    private static let trafficLightInset: CGFloat = 78

    /// One control height for the whole bar, so the glass capsules share a baseline.
    private static let controlHeight: CGFloat = 28
    /// Space between items inside a group, and between the groups.
    private static let groupSpacing: CGFloat = 8
    private static let betweenGroups: CGFloat = 20

    var body: some View {
        HStack(spacing: 0) {
            // Group 1: where and with what. The list toggle and the scanner status.
            HStack(spacing: Self.groupSpacing) {
                // Always laid out, so the position never moves; dimmed where the mode has no column.
                Button {
                    showsCardList.toggle()
                } label: {
                    Image(systemName: "sidebar.left").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.textPrimary)
                        .frame(width: 28, height: Self.controlHeight)
                }
                .accessibilityLabel("Card list")
                .buttonStyle(.glass)
                .tint(nil)
                .keyboardShortcut("s", modifiers: [.command, .control])
                .help("Show/hide the card list (⌃⌘S)")
                .opacity(state.scanMode.usesCards ? 1 : 0)
                .disabled(!state.scanMode.usesCards)
                Button {
                    state.deck.addCard()
                } label: {
                    Image(systemName: "plus").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.textPrimary)
                        .frame(width: 28, height: Self.controlHeight)
                }
                .accessibilityLabel(loc("New Card"))
                .buttonStyle(.glass)
                .tint(nil)
                .help(loc("New Card") + " (⌘N)")
                .opacity(state.scanMode.usesCards ? 1 : 0)
                .disabled(!state.scanMode.usesCards || state.scanner.isScanning)
            }
            Spacer(minLength: Self.betweenGroups)
            // Group 2: what we are doing. The mode, then the one action that does it.
            HStack(spacing: Self.groupSpacing) {
                ModePicker(mode: Binding(
                    get: { state.scanMode == .multi ? .single : state.scanMode },
                    set: { state.scanMode = $0 }
                ))
                .frame(height: Self.controlHeight)
                .disabled(state.scanner.isScanning)
                mainAction
                    .buttonStyle(.glassProminent)
                    .tint(Theme.primaryGlass)
                    .frame(height: Self.controlHeight)
                    .layoutPriority(2)
            }
            Spacer(minLength: Self.betweenGroups)
            // Group 3: the output tools.
            HStack(spacing: Self.groupSpacing) {
                ScannerStatusControl(connection: state.connection)
                    .frame(height: Self.controlHeight)
                IntelligenceIndicator()
                    .frame(height: Self.controlHeight)
                Button("From File", systemImage: "square.and.arrow.down") {
                    state.export.requestFiles()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .tint(nil)
                .frame(width: 28, height: Self.controlHeight)
                .disabled(state.scanner.isScanning || state.isImporting)
                .help("Import from an image or PDF file")
                Button("Share…", systemImage: "square.and.arrow.up") {
                    Task { await state.prepareShare() }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .frame(width: 28, height: Self.controlHeight)
                .disabled(!state.canShare)
            }
            // Edge: the A4 panel toggle, set apart from the output tools.
            Button {
                showsInspector.toggle()
            } label: {
                // Colour on the icon only: a style set on the button itself would also override the system's
                // dimmed look and leave the glass looking blank.
                Image(systemName: "sidebar.right")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 28, height: Self.controlHeight)
            }
            .accessibilityLabel("Preview")
            .accessibilityAddTraits(showsInspector ? .isSelected : [])
            .buttonStyle(.glass)
            .tint(nil)
            .padding(.leading, Self.betweenGroups)
            .help("Show/hide the A4 preview panel (⌥⌘I)")
            .opacity(state.scanMode.usesCards ? 1 : 0)
            .disabled(!state.scanMode.usesCards)
        }
        .padding(.leading, Self.trafficLightInset)
        .padding(.trailing, 16)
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
        return enabled ? Theme.onPrimaryGlass : Theme.textSecondary
    }

    /// ⌘T (Scan menu): the next missing side in Single mode, the current batch step in Batch mode.
    @ViewBuilder
    private var mainAction: some View {
        if state.scanMode == .documents {
            Button {
                Task { await state.documents.scan() }
            } label: {
                Label(loc("Scan"), systemImage: "doc.on.doc")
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
                Label(loc("Scan"), systemImage: state.scanner.isScanning ? "hourglass" : "photo.on.rectangle.angled")
                    .lineLimit(1)
                    .foregroundStyle(mainActionStyle)
            }
            .disabled(!state.photos.canScan)
            .help("⌘T – scans every photo on the glass at the highest resolution")
        } else {
            Button {
                Task { await state.scanNext() }
            } label: {
                // A complete page starts a new card: the label must say so, not "Scan".
                if state.deck.nextStep == nil {
                    Label(loc("New Card"), systemImage: "plus")
                        .lineLimit(1)
                        .foregroundStyle(mainActionStyle)
                } else {
                    Label(loc("Scan"), systemImage: state.scanner.isScanning ? "hourglass" : "scanner")
                        .lineLimit(1)
                        .foregroundStyle(mainActionStyle)
                }
            }
            .disabled(!state.scanner.canStart)
            .help(state.deck.nextStepTitle + " (⌘T)")
        }
    }
}

/// The scan mode switch, as wide as the window allows: text segments, then symbol segments, then a menu.
/// The mode switch: a glass track with one capsule that slides to the chosen segment, like a native slider.
private struct ModePicker: View {
    @Binding var mode: ScanMode
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ScanMode.pickerModes) { item in
                let selected = item == mode
                Button {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { mode = item }
                } label: {
                    Text(verbatim: item.title)
                        .font(.callout.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                        .padding(.horizontal, 14)
                        .frame(height: 22)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Color.primary.opacity(0.14))
                                    .matchedGeometryEffect(id: "modeIndicator", in: indicator)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .fixedSize()
    }
}
