import KimlikCore
import SwiftUI

/// What the pane shows before anything is scanned: the system's empty-state view, with the type's symbol, the short
/// instruction as its title and the details under it. From File is the round button in the bottom bar, not repeated here.
struct GlassHintPane: View {
    let mode: ScanMode
    let title: String
    let text: String
    @Environment(AppState.self) private var state

    /// The details under the cards' and photos' title.
    static var spacing: String { loc("Keep them 1 cm apart and 3–5 mm in from the edges.") }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: mode.symbol)
        } description: {
            #if os(macOS)
            Text(verbatim: text + "\n" + loc("You can also drop files here."))
            #else
            Text(verbatim: text)
            #endif
        } actions: {
            if state.connection.offersDemoScanner {
                Button("Try the Demo Scanner", systemImage: "scanner") {
                    state.connection.selectedScannerID = ScannerConnection.demoScannerID
                }
            }
        }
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
    /// "3 cards found.", "2 photos found.": the chip at the top.
    let foundText: (Int) -> String
    @Environment(AppState.self) private var state

    var body: some View {
        if let preview = state.scanner.glassPreview {
            GeometryReader { proxy in
                let size = CGSize(width: preview.image.width, height: preview.image.height)
                let room = CGSize(
                    width: proxy.size.width - 2 * GlassMetrics.margin,
                    height: proxy.size.height - 2 * GlassMetrics.margin
                )
                let scale = max(0, min(room.width / size.width, room.height / size.height))
                let fitted = CGSize(width: size.width * scale, height: size.height * scale)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(preview.rects.enumerated()), id: \.offset) { index, rect in
                        found(in: preview.image, number: index + 1, rect: rect, scale: scale)
                    }
                }
                // The offsets count from the glass's top-left corner, so the cards must start there too.
                .frame(width: fitted.width, height: fitted.height, alignment: .topLeading)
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
        .clipShape(.rect(cornerRadius: min(GlassMetrics.tileRadius,
                                           rect.width * scale * CardGeometry.id1CornerRadius / CardGeometry.id1LongSide)))
        .overlay(alignment: .topLeading) {
            Image(systemName: "\(number).circle.fill")
                .font(.title3)
                .foregroundStyle(.tint)
                .padding(GlassMetrics.unit)
        }
        .offset(x: rect.minX * scale, y: rect.minY * scale)
    }
}

/// One scan in a given proportion: the image, or the system's quiet fill with its name where it will be.
struct GlassImageTile: View {
    let image: CGImage?
    let placeholder: String
    let width: CGFloat
    var ratio = GlassMetrics.cardRatio
    /// The place the next scan fills: its outline takes the accent.
    var isNext = false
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

    @ViewBuilder
    private func matched(_ view: some View) -> some View {
        if let matchID, let namespace { view.matchedGeometryEffect(id: matchID, in: namespace) } else { view }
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
                    .foregroundStyle(isNext ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary, in: .rect(cornerRadius: GlassMetrics.tileRadius))
            }
        }
    }

    /// A card keeps its own standard corner at this size; the tile's larger rounding cut into it. A page gets a
    /// sheet of paper's small corner, not a card's.
    private var imageRadius: CGFloat {
        switch ratio {
        case GlassMetrics.cardRatio: width * CardGeometry.id1CornerRadius / CardGeometry.id1LongSide
        case GlassMetrics.pageRatio: GlassMetrics.unit / 2
        default: GlassMetrics.tileRadius
        }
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
    private let smallestTile: CGFloat = 96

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
    init(images: [CGImage], ratio: CGFloat, label: @escaping (Int, Int) -> String) {
        self.init(images: images, ratio: ratio, label: label) { _ in EmptyView() }
    }
}
