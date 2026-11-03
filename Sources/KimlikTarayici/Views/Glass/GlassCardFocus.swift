import KimlikCore
import SwiftUI

/// One card on its own, zoomed out of the grid: its front and back as large as the pane allows, or one side alone.
/// Clicking a side shows only that side; clicking it again shows both. The other cards wait in a row at the bottom.
/// The zoom is `matchedGeometryEffect`: SwiftUI's zoom navigation transition does not exist on macOS, and this is a
/// change inside one pane, not a navigation.
struct GlassCardFocus: View {
    let focus: CardFocus
    let step: GlassStep
    let zoom: Namespace.ID
    /// Moves the focus, or closes it with nil; the caller animates.
    let change: (CardFocus?) -> Void
    @Environment(AppState.self) private var state
    @Environment(GlassPanels.self) private var panels
    @Environment(\.undoManager) private var undoManager
    @FocusState private var takesKeys: Bool
    /// The side shown alone is being edited by drawing on it: a rectangle crops it, or each one blacks out an area.
    @State private var editor: SideEditor?
    private var cropping: Bool { editor != nil }
    /// A box is being burned in; the next one waits, or it would be drawn on an image about to be replaced and dropped.
    @State private var redactionPending = false

    enum SideEditor { case crop, redact }

    private let innerGap = GlassMetrics.unit
    private let stripTile: CGFloat = 96

    static func matchID(_ id: UUID, _ side: CardSide) -> String { "\(id)-\(side.rawValue)" }

    var body: some View {
        let items = state.batch.session.items
        GeometryReader { proxy in
            let others = items.indices.filter { items[$0].id != focus.itemID }
            let stripHeight = others.isEmpty ? 0 : stripTile / GlassMetrics.cardRatio + GlassMetrics.unit * 2
            // The close button's band at the top, the margin at the sides and the bottom, the row of other cards.
            let top = GlassMetrics.controlHeight + GlassMetrics.unit * 2
            let room = CGSize(
                width: proxy.size.width - 2 * GlassMetrics.margin,
                height: proxy.size.height - top - GlassMetrics.margin - stripHeight
            )
            VStack(spacing: 0) {
                if let index = items.firstIndex(where: { $0.id == focus.itemID }) {
                    large(items[index], number: index + 1, room: room)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, top)
                        .padding(.bottom, GlassMetrics.margin)
                }
                if !others.isEmpty { strip(items, others, width: proxy.size.width) }
            }
        }
        .overlay(alignment: .topTrailing) {
            GlassEffectContainer(spacing: GlassMetrics.unit) {
                HStack(spacing: GlassMetrics.unit) {
                    #if os(macOS)
                    rotateButton
                    pairingMenu
                    #endif
                    // Only a side shown alone is large enough to draw on.
                    if focus.side != nil {
                        editorButton(.crop, title: loc("Crop"), systemImage: "crop")
                        editorButton(.redact, title: loc("Redact"), systemImage: "rectangle.inset.filled")
                    }
                    #if os(macOS)
                    deleteButton
                    #else
                    // Six round buttons do not fit a 402 pt iPhone; rotate, swap and delete share one menu.
                    Menu {
                        rotateButton
                        pairingMenu
                        deleteButton
                    } label: {
                        Label(loc("More"), systemImage: "ellipsis")
                    }
                    #endif
                    Button { change(nil) } label: { Label("Close", systemImage: "xmark") }
                        .help("Close")
                }
                .labelStyle(.iconOnly)
                .glassIconButton()
            }
            // A glass container whose buttons come and go inside an animation updates twice in a frame (a SwiftUI
            // fault); its buttons appear without one.
            .transaction { $0.animation = nil }
            .padding(GlassMetrics.unit * 2)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($takesKeys)
        .onAppear { takesKeys = true; panels.showsCardFocus = true }
        .onDisappear { panels.showsCardFocus = false }
        .onChange(of: focus) { editor = nil }
        // The crop editor may hold the keys; when it goes, they come back here.
        .onChange(of: editor) { _, editor in if editor == nil { takesKeys = true } }
        // A closing side column hands the keys back, or Escape and the arrows would go nowhere.
        .onChange(of: panels.isOpen) { _, isOpen in if !isOpen { takesKeys = true } }
        // An open side column has no keys of its own, so Escape closes it first.
        .closesOnEscape {
            if cropping {
                editor = nil
            } else if panels.isOpen {
                panels.showsScanner = false
                panels.showsIntelligence = false
            } else {
                change(focus.back)
            }
        }
        // With a side column open the arrows belong to it, not to the cards behind it.
        .onKeyPress(.leftArrow) { move(by: -1) }
        .onKeyPress(.rightArrow) { move(by: 1) }
    }

    /// Turns the side shown alone, or both sides when both are shown.
    private var rotateButton: some View {
        Button("Rotate 90°", systemImage: "rotate.right") {
            let sides = focus.side.map { [$0] } ?? CardSide.allCases
            Task { await state.batch.rotate(focus.itemID, sides: sides, undoManager: undoManager) }
        }
        .disabled(state.scanner.isScanning || cropping)
        .help("Rotate 90°")
    }

    private var deleteButton: some View {
        Button("Delete", systemImage: "trash", action: remove)
            .disabled(!state.batch.canRemoveItems)
            .help("Delete")
    }

    /// Fixes a back the backs pass paired with the wrong front: swap it with another card's, or take it off.
    @ViewBuilder private var pairingMenu: some View {
        let items = state.batch.session.items
        if let item = items.first(where: { $0.id == focus.itemID }), items.contains(where: { $0.back != nil }) {
            Menu {
                Section(loc("Swap Back With…")) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, other in
                        if other.id != item.id {
                            Button(loc("Card \(index + 1)")) {
                                state.batch.swapBacks(item.id, with: other.id, undoManager: undoManager)
                            }
                            .disabled(item.back == nil && other.back == nil)
                        }
                    }
                }
                Button(loc("No back"), systemImage: "xmark.rectangle") {
                    state.batch.removeBack(item.id, undoManager: undoManager)
                }
                .disabled(item.back == nil)
            } label: {
                Label(loc("Swap Back With…"), systemImage: "arrow.left.arrow.right")
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .disabled(!state.batch.canRemoveItems || cropping)
            .help(loc("Swap Back With…"))
        }
    }

    /// Removes the card and moves on to the next one, or closes the focus when none is left.
    private func remove() {
        let next = focus.afterRemoval(from: state.batch.session.items.map(\.id))
        state.batch.remove(focus.itemID, undoManager: undoManager)
        change(next)
    }

    private func move(by step: Int) -> KeyPress.Result {
        guard !panels.isOpen, !cropping else { return .ignored }
        change(focus.moved(by: step, in: state.batch.session.items.map(\.id)))
        return .handled
    }

    /// Both sides side by side, or the chosen one alone, at the largest card size that fits.
    private func large(_ item: BatchItem, number: Int, room: CGSize) -> some View {
        let sides = focus.side.map { [$0] } ?? CardSide.allCases
        let fit = PairGridFit.best(
            count: 1, size: room,
            metrics: .init(
                ratio: GlassMetrics.cardRatio, gap: 0, caption: GlassMetrics.chipHeight, maxTile: GlassMetrics.focusTileMaximum,
                tilesPerCell: sides.count, innerGap: innerGap
            )
        )
        return VStack(spacing: 0) {
            HStack(spacing: innerGap) {
                ForEach(sides) { side in
                    if let editor, let image = (side == .front ? item.front : item.back)?.current {
                        sideEditor(editor, item, side, image: image, width: fit.tile)
                    } else {
                        sideButton(item, side, number: number, width: fit.tile)
                    }
                }
            }
            // The iPhone editor's hint and buttons stand where the caption is; on the Mac the hint does.
            ZStack {
                GlassCardCaption(item: item, number: number).opacity(editor == nil ? 1 : 0)
                #if os(macOS)
                if let editor {
                    Text(Self.editorHint(redacting: editor == .redact))
                        .font(.callout).lineLimit(2).multilineTextAlignment(.center)
                }
                #endif
            }
        }
    }

    /// Switches the editor on, or off when it is the one already on; the other editor gives way.
    private func editorButton(_ kind: SideEditor, title: String, systemImage: String) -> some View {
        let title = editor == kind ? loc("Cancel") : title
        return Button(title, systemImage: systemImage) { editor = editor == kind ? nil : kind }
            .disabled(state.scanner.isScanning)
            .help(title)
            // The symbol is tinted while on: the toolbar shows symbols only, so the swapped Cancel title is never seen.
            // The glass itself stays as it is; changing its variant inside the container is a SwiftUI fault.
            .foregroundStyle(editor == kind ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    }

    /// The crop editor on the side shown alone: the classic interface's on the Mac, `SideRectEditor` on the iPhone.
    /// Cropping: a drawn rectangle crops it and ends the editing. Redacting: each rectangle becomes a black box, and
    /// the editor stays for the next one.
    private func sideEditor(_ kind: SideEditor, _ item: BatchItem, _ side: CardSide, image: ScanImage, width: CGFloat) -> some View {
        let apply = { (rect: CGRect) in
            switch kind {
            case .crop:
                editor = nil
                Task { await state.batch.crop(item.id, side: side, to: rect, undoManager: undoManager) }
            case .redact:
                redactionPending = true
                Task {
                    await state.batch.redact(item.id, side: side, [rect], undoManager: undoManager)
                    redactionPending = false
                }
            }
        }
        #if os(macOS)
        // Redacting keeps the zoom while each box replaces the image.
        let editorView = CropImageView(
            image: image, purpose: kind == .redact ? .redact : .crop,
            resetToken: kind == .redact ? AnyHashable(item.id) : nil, onCrop: apply
        )
        .clipShape(.rect(cornerRadius: GlassMetrics.tileRadius))
        #else
        let editorView = SideRectEditor(image: image, isRedacting: kind == .redact, onApply: apply)
        #endif
        return editorView
            .frame(width: width, height: width / GlassMetrics.cardRatio)
            .allowsHitTesting(!state.scanner.isScanning && !redactionPending)
    }

    private func sideButton(_ item: BatchItem, _ side: CardSide, number: Int, width: CGFloat) -> some View {
        let image = side == .front ? item.front.current.cgImage : item.back?.current.cgImage
        let readability = (side == .front ? item.front : item.back)?.readability ?? []
        return Button {
            change(CardFocus(itemID: item.id, side: focus.side == nil ? side : nil))
        } label: {
            GlassImageTile(
                image: image, placeholder: side.title, width: width,
                isNext: image == nil && step == .flip,
                matchID: Self.matchID(item.id, side), namespace: zoom
            )
            .overlay(alignment: .bottomLeading) { GlassReadabilityNote(issues: readability) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // A back not scanned yet has nothing to show on its own.
        .disabled(image == nil)
        // The number tells VoiceOver which card the arrows and the strip moved to.
        .accessibilityLabel(loc("Card \(number), \(side.title)"))
        .accessibilityValue(image == nil ? loc("Not scanned yet") : readability.sorted().map(\.advice).joined(separator: " "))
        .accessibilityHint(image == nil ? "" : focus.side == nil ? loc("Shows this side on its own.") : loc("Shows both sides."))
    }

    /// The other cards, small, in scanning order; centred on the window's axis until they overflow and scroll.
    private func strip(_ items: [BatchItem], _ indices: [Int], width: CGFloat) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: GlassMetrics.unit) {
                ForEach(indices, id: \.self) { index in
                    Button { change(CardFocus(itemID: items[index].id)) } label: {
                        GlassImageTile(
                            image: items[index].front.thumbnail, placeholder: CardSide.front.title, width: stripTile,
                            matchID: Self.matchID(items[index].id, .front), namespace: zoom
                        )
                        .overlay(alignment: .topLeading) {
                            Image(systemName: "\(index + 1).circle.fill")
                                .foregroundStyle(.tint)
                                .padding(GlassMetrics.unit / 2)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(loc("Card \(index + 1)"))
                    .help(loc("Card \(index + 1)"))
                }
            }
            .padding(.horizontal, GlassMetrics.margin)
            .frame(minWidth: width)
        }
        .scrollIndicators(.hidden)
        // Lets the cards fly in and out of the row instead of popping at its edge.
        .scrollClipDisabled()
        .frame(height: stripTile / GlassMetrics.cardRatio)
        .padding(.bottom, GlassMetrics.unit * 2)
    }
}

extension GlassCardFocus {
    /// What to do once crop or redact is on: nothing on the card says it.
    static func editorHint(redacting: Bool) -> String {
        redacting ? loc("Drag across an area to black it out.") : loc("Drag across the card to crop it.")
    }
}
