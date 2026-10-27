import KimlikCore
import SwiftUI

/// What the pane shows before anything is scanned: the system's empty-state view, with the type's symbol and what to do.
struct GlassHintPane: View {
    let mode: ScanMode
    let text: String

    var body: some View {
        ContentUnavailableView {
            Label(mode.title, systemImage: mode.symbol)
        } description: {
            Text(text)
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
                .frame(maxWidth: 380)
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
        .clipShape(.rect(cornerRadius: GlassMetrics.tileRadius))
        .overlay(alignment: .topLeading) {
            Image(systemName: "\(number).circle.fill")
                .font(.title3)
                .symbolRenderingMode(.hierarchical)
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

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: GlassMetrics.tileRadius))
            } else {
                Text(placeholder)
                    .font(.callout)
                    .foregroundStyle(isNext ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary, in: .rect(cornerRadius: GlassMetrics.tileRadius))
            }
        }
        .frame(width: width, height: width / ratio)
    }
}

/// Photos or pages as equal tiles in a centred grid. The tiles get as big as the pane allows; with too many for a
/// readable size the grid scrolls instead.
struct GlassTileGrid: View {
    let images: [CGImage]
    let ratio: CGFloat

    private let gap = GlassMetrics.unit * 2
    private let smallestTile: CGFloat = 96

    var body: some View {
        GeometryReader { proxy in
            let space = CGSize(
                width: proxy.size.width - 2 * GlassMetrics.margin, height: proxy.size.height - 2 * GlassMetrics.margin
            )
            let fit = PairGridFit.best(
                count: images.count, size: space,
                metrics: .init(ratio: ratio, gap: gap, caption: 0, maxTile: 260, tilesPerCell: 1)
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
                        GlassImageTile(image: images[index], placeholder: "", width: tile, ratio: ratio)
                    }
                }
            }
        }
    }
}
