import CoreGraphics

/// Lays out card pairs (front beside back) in a centred grid: how many pairs go in a row and how big each card
/// is, so every pair fits the space with the same gap between all cards, rows and captions.
public enum PairGridFit {
    public struct Result: Equatable, Sendable {
        public let columns: Int
        /// Width of one card; its height is `tile / ratio`.
        public let tile: CGFloat
    }

    public struct Metrics: Sendable {
        /// Width over height of a card.
        public let ratio: CGFloat
        /// The space between cards and between rows.
        public let gap: CGFloat
        /// The height under each pair.
        public let caption: CGFloat
        /// The largest a card may get: a single pair should not fill a wide window.
        public let maxTile: CGFloat
        /// Cards in one cell: 2 for a front beside its back, 1 for photos and pages.
        public let tilesPerCell: Int

        public init(ratio: CGFloat, gap: CGFloat, caption: CGFloat, maxTile: CGFloat, tilesPerCell: Int = 2) {
            self.ratio = ratio
            self.gap = gap
            self.caption = caption
            self.maxTile = maxTile
            self.tilesPerCell = tilesPerCell
        }
    }

    public static func best(count: Int, size: CGSize, metrics: Metrics) -> Result {
        let (ratio, gap, caption) = (metrics.ratio, metrics.gap, metrics.caption)
        guard count > 0, size.width > 0, size.height > 0, ratio > 0 else { return Result(columns: 1, tile: 0) }
        var best = Result(columns: 1, tile: 0)
        for columns in 1...count {
            let rows = (count + columns - 1) / columns
            let tiles = metrics.tilesPerCell * columns
            let byWidth = (size.width - CGFloat(tiles - 1) * gap) / CGFloat(tiles)
            let byHeight = ((size.height - CGFloat(rows - 1) * gap) / CGFloat(rows) - caption) * ratio
            let tile = max(0, min(byWidth, byHeight, metrics.maxTile))
            if tile > best.tile { best = Result(columns: columns, tile: tile) }
        }
        return best
    }
}
