import BeamScanCore
import SwiftUI

/// What the pane shows before anything is scanned: the system's empty-state view, with the type's symbol, the short
/// instruction as its title and the details under it. From File is the round button in the bottom bar, not repeated here.
struct GlassHintPane: View {
    let mode: ScanMode
    let title: String
    let text: String
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Each kind's pane is a new view, so its words fade in as the kind changes (owner), after the old kind's have
    /// faded out (GlassRootView): an even cross-fade overlapped the two titles halfway.
    @State private var isShown = false

    /// The details under the cards' and photos' title.
    static var spacing: String { loc("Keep them 1 cm apart and 3–5 mm in from the edges.") }

    var body: some View {
        ContentUnavailableView {
            // What to do is primary, not the system's grey title (dropping files needs no line: the window shows it).
            Label {
                // The kind's name above the instruction, so an empty pane also says which of the three it is.
                VStack(spacing: GlassMetrics.unit / 2) {
                    Text(verbatim: mode.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(verbatim: title).foregroundStyle(.primary)
                }
            } icon: {
                // As tall as the tallest of the three symbols, so the lines under it stand at the same height in every
                // mode (owner: the Documents text sat 6 pt lower than the ID Cards text); bottom-aligned, so the gap
                // from symbol to text stays the same too.
                ZStack(alignment: .bottom) {
                    ForEach(ScanMode.pickerModes, id: \.self) { Image(systemName: $0.symbol).hidden() }
                    Image(systemName: mode.symbol)
                }
            }
        } description: {
            // `.secondary`, not the view's own fainter grey, which was hard to read on the iPhone's dark glass.
            Text(verbatim: text.keepingUnitsWithNumbers).foregroundStyle(.secondary)
        } actions: {
            if state.connection.offersDemoScanner {
                Button("Try the Demo Scanner", systemImage: "scanner") {
                    state.connection.selectedScannerID = ScannerConnection.demoScannerID
                }
            }
        }
        #if os(macOS)
        // Without a button the system view keeps about 16 pt more room under its text than above its symbol, so the
        // hint sat 8 pt above the pane's centre (owner checked the axes); with the button it sat 2 pt below.
        // shortcut: measured on macOS 27, re-measure if the system view's padding changes.
        .padding(state.connection.offersDemoScanner ? .bottom : .top,
                 state.connection.offersDemoScanner ? GlassMetrics.unit / 2 : GlassMetrics.unit * 2)
        #endif
        .opacity(isShown || reduceMotion ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 0.3)) { isShown = true } }
    }
}

/// The scanner is working and has nothing to show yet but what it reports.
struct GlassFindingPane: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: GlassMetrics.margin) {
            ProgressView().controlSize(.large)
            Text(state.board.status)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: GlassMetrics.statusTextWidth)
        }
        .padding(GlassMetrics.margin)
    }
}

/// The full scan: everything the preview found, cut out of it and standing where it lies on the scanner glass, numbered
/// in the scanning order. The rest of the glass stays transparent, so the lid's white never shows.
struct GlassScanPreviewPane: View {
    /// Given by the caller, not read here: the scan's end clears it in the same update that removes this pane, and
    /// the leaving pane must keep its cards so they can slide to their places in the grid.
    let preview: ScanController.GlassPreview?
    /// The zoom id of each found card's place in the grid that follows, if it has one.
    var matchIDs: [String?] = []
    var namespace: Namespace.ID?
    /// "3 cards found.", "2 photos found.": the chip at the top.
    let foundText: (Int) -> String

    var body: some View {
        if let preview {
            GeometryReader { proxy in
                let size = CGSize(width: preview.image.width, height: preview.image.height)
                let room = CGSize(
                    width: proxy.size.width - 2 * GlassMetrics.margin,
                    height: proxy.size.height - 2 * GlassMetrics.margin
                )
                let scale = max(0, min(room.width / size.width, room.height / size.height))
                let fitted = CGSize(width: size.width * scale, height: size.height * scale)
                ZStack {
                    ForEach(Array(preview.rects.enumerated()), id: \.offset) { index, rect in
                        found(in: preview.image, number: index + 1, rect: rect, scale: scale)
                    }
                }
                // The positions count from the glass's top-left corner, so the cards must start there too.
                .frame(width: fitted.width, height: fitted.height)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            .overlay(alignment: .top) {
                Text(foundText(preview.rects.count))
                    .font(.callout)
                    .padding(.horizontal, GlassMetrics.unit * 2)
                    .frame(height: GlassMetrics.chipHeight)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.top, GlassMetrics.unit * 2)
            }
        } else {
            GlassFindingPane()
        }
    }

    /// One card or photo cut out of the preview at its place on the glass.
    private func found(in image: CGImage, number: Int, rect: CGRect, scale: CGFloat) -> some View {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let part = image.cropping(to: rect.integral.intersection(bounds))
        return Group {
            if let part { Image(decorative: part, scale: 1).resizable() }
        }
        .frame(width: rect.width * scale, height: rect.height * scale)
        // No more than a card's own corner at this size: the tile's rounding cut into small cards.
        .clipShape(.rect(cornerRadius: min(GlassMetrics.tileRadius, GlassMetrics.cardRadius(width: rect.width * scale))))
        .overlay(alignment: .bottomTrailing) { GlassNumberBadge(number: number).padding(GlassMetrics.unit) }
        .modifier(GlassMatch(id: matchIDs.indices.contains(number - 1) ? matchIDs[number - 1] : nil, namespace: namespace))
        // A layout position, not an offset, so the match measures the card where it lies on the glass.
        .position(x: rect.midX * scale, y: rect.midY * scale)
    }
}

/// A card's number in its bottom-right corner, where a card's printed title never is: the digit on a circle of the
/// same glass as the chips, so it reads on any card in either appearance, and the step's main button stays the one
/// tinted thing.
struct GlassNumberBadge: View {
    let number: Int

    var body: some View {
        Text(number, format: .number)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .frame(width: GlassMetrics.unit * 2.5, height: GlassMetrics.unit * 2.5)
            .glassEffect(.regular, in: .circle)
    }
}

/// One scan in a given proportion: the image, or the system's quiet fill with its name where it will be.
struct GlassImageTile: View {
    let image: CGImage?
    let placeholder: String
    let width: CGFloat
    var ratio = GlassMetrics.cardRatio
    /// The selected tile's image is outlined in the accent.
    var isSelected = false
    /// The same id in the grid and in the focused view zooms the tile from one place to the other.
    var matchID: String?
    var namespace: Namespace.ID?

    var body: some View {
        matched(content)
            // Inside the fixed frame, so the zoom can grow and shrink the image, not only move it.
            .frame(width: width, height: width / ratio)
    }

    private func matched(_ view: some View) -> some View {
        view.modifier(GlassMatch(id: matchID, namespace: namespace))
    }

    private var content: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: imageRadius))
                    .overlay {
                        if isSelected { RoundedRectangle(cornerRadius: imageRadius).strokeBorder(.tint, lineWidth: 2) }
                    }
            } else {
                Text(placeholder)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // The card's own corner, so a front and its missing back read as one pair.
                    .background(.quaternary, in: .rect(cornerRadius: imageRadius))
            }
        }
    }

    /// A card keeps its own standard corner at this size; the tile's larger rounding cut into it. A page gets a
    /// sheet of paper's small corner, not a card's.
    private var imageRadius: CGFloat {
        switch ratio {
        case GlassMetrics.cardRatio: GlassMetrics.cardRadius(width: width)
        case GlassMetrics.pageRatio: GlassMetrics.unit / 2
        default: GlassMetrics.tileRadius
        }
    }
}

/// `matchedGeometryEffect` when there is an id and a namespace to match in.
struct GlassMatch: ViewModifier {
    let id: String?
    let namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if let id, let namespace { content.matchedGeometryEffect(id: id, in: namespace) } else { content }
    }
}

/// Photos or pages as equal tiles in a centred grid. The tiles get as big as the pane allows; with too many for a
/// readable size the grid scrolls instead. With `ids` and a selection, a click selects a tile and `actions` is the
/// tile's context menu, given the tile's index.
struct GlassTileGrid<Actions: View>: View {
    let images: [CGImage]
    let ratio: CGFloat
    var maxTile = GlassMetrics.gridTileMaximum
    /// What VoiceOver says for a tile, from its number and the count: "Photo 2", "Page 2 of 5".
    let label: (Int, Int) -> String
    var ids: [UUID] = []
    var selection: Binding<UUID?>?
    @ViewBuilder var actions: (Int) -> Actions

    private let gap = GlassMetrics.unit * 2
    var smallestTile: CGFloat = 96

    var body: some View {
        GeometryReader { proxy in
            let space = CGSize(
                width: proxy.size.width - 2 * GlassMetrics.margin, height: proxy.size.height - 2 * GlassMetrics.margin
            )
            let fit = PairGridFit.best(
                count: images.count, size: space,
                metrics: .init(ratio: ratio, gap: gap, caption: 0, maxTile: maxTile, tilesPerCell: 1)
            )
            if fit.tile >= smallestTile {
                grid(columns: fit.columns, tile: fit.tile).frame(width: proxy.size.width, height: proxy.size.height)
            } else {
                ScrollView {
                    grid(columns: max(1, Int((space.width + gap) / (smallestTile + gap))), tile: smallestTile)
                        .frame(maxWidth: .infinity)
                        .padding(GlassMetrics.margin)
                }
            }
        }
    }

    private func grid(columns: Int, tile: CGFloat) -> some View {
        let starts = Array(stride(from: 0, to: images.count, by: columns))
        return VStack(spacing: gap) {
            ForEach(starts, id: \.self) { start in
                HStack(spacing: gap) {
                    ForEach(start..<min(start + columns, images.count), id: \.self) { index in
                        self.tile(index, width: tile)
                    }
                }
            }
        }
    }

    private func tile(_ index: Int, width: CGFloat) -> some View {
        let id = ids.indices.contains(index) ? ids[index] : nil
        let isSelected = id != nil && selection?.wrappedValue == id
        return GlassImageTile(image: images[index], placeholder: "", width: width, ratio: ratio, isSelected: isSelected)
            .contentShape(.rect)
            .onTapGesture { select(id) }
            .contextMenu { if selection != nil, id != nil { actions(index) } }
            .accessibilityElement()
            .accessibilityAddTraits(isSelected ? [.isImage, .isSelected] : .isImage)
            .accessibilityLabel(Text(verbatim: label(index + 1, images.count)))
            .accessibilityAction { select(id) }
    }

    private func select(_ id: UUID?) {
        if let id, let selection { selection.wrappedValue = id }
    }
}

extension GlassTileGrid where Actions == EmptyView {
    /// A grid that only shows its tiles.
    init(images: [CGImage], ratio: CGFloat, smallestTile: CGFloat = 96, label: @escaping (Int, Int) -> String) {
        self.init(images: images, ratio: ratio, label: label, actions: { _ in EmptyView() }, smallestTile: smallestTile)
    }
}

/// The "beam": while the scanner reads the glass, a soft band of the accent moves down the pane with the progress, as the
/// scan head moves under the cards. Only while scanning, and never with Reduce Motion.
struct GlassBeam: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let scanner = state.scanner
        let slice = ScanPhase.scanning.slice
        let share = min(1, max(0, (scanner.progress - slice.lowerBound) / (slice.upperBound - slice.lowerBound)))
        GeometryReader { proxy in
            if !reduceMotion, scanner.isScanning, scanner.phase == .scanning {
                LinearGradient(colors: [.accentColor.opacity(0), .accentColor.opacity(0.25), .accentColor.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: GlassMetrics.unit * 12)
                    .offset(y: share * proxy.size.height - GlassMetrics.unit * 6)
                    // The progress ticks; a short linear glide between ticks keeps the band moving steadily. The next
                    // photo of a multi-photo scan starts again at 0: the band jumps back to the top, it does not glide.
                    .animation(share == 0 ? nil : .linear(duration: 0.2), value: share)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// While a scan runs the step's buttons give way to one: the progress and a way out.
struct GlassCancelButton: View {
    /// What the processing says it works on ("Processing backs"); the scanner's own phase title without one.
    var processing: String?
    @Environment(AppState.self) private var state

    var body: some View {
        Button(role: .cancel) { state.scanner.cancel() } label: {
            Label {
                // Cutting out the cards can take many seconds after the transfer: a spinner, not a stuck 100 %.
                HStack(spacing: GlassMetrics.unit) {
                    if isProcessing { ProgressView().controlSize(.small) }
                    Text(verbatim: value).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    if !isProcessing {
                        ProgressView(value: state.scanner.progress).controlSize(.mini).frame(width: GlassMetrics.unit * 8)
                    }
                }
            } icon: {
                Image(systemName: "xmark").foregroundStyle(.secondary) // only the way out is quiet
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(GlassMetrics.stepControlSize)
        .buttonStyle(.glass)
        .frame(width: GlassStepButton.width)
        .help(Text("Cancel"))
        .accessibilityLabel(Text("Cancel"))
        .accessibilityValue(Text(verbatim: value))
    }

    private var isProcessing: Bool { state.scanner.phase == .processing }

    private var value: String {
        isProcessing ? processing ?? ScanPhase.processing.title : state.scanner.progress.formatted(.percent.precision(.fractionLength(0)))
    }
}

/// Equal widths need room for the widest ideal button, rather than the sum of unequal titles.
struct GlassSheetButtonLayout: Layout {
    let spacing: CGFloat

    /// The buttons' indices per row: all in one row while every slot holds the widest title; otherwise the last (Save)
    /// takes a row of its own, under the others in one row if they fit, else one per row.
    static func rows(widths: [CGFloat], available: CGFloat, spacing: CGFloat) -> [[Int]] {
        func fits(_ row: [Int]) -> Bool {
            (row.map { widths[$0] }.max() ?? 0) * CGFloat(row.count) + spacing * CGFloat(max(0, row.count - 1)) <= available
        }
        let all = Array(widths.indices)
        if fits(all) { return [all] }
        let others = Array(all.dropLast())
        if others.count > 1, fits(others) { return [others, [all.count - 1]] }
        return all.map { [$0] }
    }

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let rows = Self.rows(widths: subviews.map { $0.sizeThatFits(.unspecified).width }, available: width, spacing: spacing)
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        var y: CGFloat = 0
        for row in rows {
            let slot = max(0, width - spacing * CGFloat(row.count - 1)) / CGFloat(row.count)
            let height = row.map { subviews[$0].sizeThatFits(.init(width: slot, height: nil)).height }.max() ?? 0
            for (column, index) in row.enumerated() {
                frames[index] = CGRect(x: CGFloat(column) * (slot + spacing), y: y, width: slot, height: height)
            }
            y += height + spacing
        }
        return frames
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +)
            + spacing * CGFloat(max(0, subviews.count - 1))
        return CGSize(width: width, height: frames(in: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: .init(frame.size))
        }
    }
}
