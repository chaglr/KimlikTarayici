import CoreGraphics
@testable import BeamScanCore
import Testing

/// The glass interface shows card pairs in a centred grid; the fit must always stay inside the space.
struct PairGridFitTests {
    private let ratio: CGFloat = 85.6 / 53.98
    private let gap: CGFloat = 16
    private let caption: CGFloat = 28

    private func fit(_ count: Int, _ width: CGFloat, _ height: CGFloat) -> PairGridFit.Result {
        PairGridFit.best(
            count: count, size: CGSize(width: width, height: height),
            metrics: .init(ratio: ratio, gap: gap, caption: caption, maxTile: 260)
        )
    }

    @Test(arguments: [1, 2, 3, 4, 6, 9])
    func gridStaysInsideTheSpace(count: Int) {
        for (width, height) in [(360.0, 300.0), (800.0, 420.0), (1200.0, 700.0)] {
            let result = fit(count, width, height)
            let columns = CGFloat(result.columns)
            let rows = CGFloat((count + result.columns - 1) / result.columns)
            let usedWidth = 2 * columns * result.tile + (2 * columns - 1) * gap
            let usedHeight = rows * (result.tile / ratio + caption) + (rows - 1) * gap
            #expect(result.tile > 0)
            #expect(usedWidth <= width + 0.001)
            #expect(usedHeight <= height + 0.001)
        }
    }

    @Test func aSinglePairIsOneColumnAndNeverFillsAWideWindow() {
        let result = fit(1, 1400, 800)
        #expect(result.columns == 1)
        #expect(result.tile == 260)
    }

    @Test func singleTilesFitTheSpaceToo() {
        let size = CGSize(width: 800, height: 400)
        let result = PairGridFit.best(
            count: 7, size: size, metrics: .init(ratio: 1.5, gap: gap, caption: 0, maxTile: 260, tilesPerCell: 1)
        )
        let columns = CGFloat(result.columns)
        let rows = CGFloat((7 + result.columns - 1) / result.columns)
        #expect(columns * result.tile + (columns - 1) * gap <= size.width + 0.001)
        #expect(rows * result.tile / 1.5 + (rows - 1) * gap <= size.height + 0.001)
    }

    @Test func aCloserFrontAndBackStillFitTheSpace() {
        let width: CGFloat = 800, height: CGFloat = 420, inner: CGFloat = 8
        let result = PairGridFit.best(
            count: 6, size: CGSize(width: width, height: height),
            metrics: .init(ratio: ratio, gap: 24, caption: caption, maxTile: 260, innerGap: inner)
        )
        let columns = CGFloat(result.columns)
        #expect(result.tile > 0)
        #expect(2 * columns * result.tile + columns * inner + (columns - 1) * 24 <= width + 0.001)
    }

    @Test func aWideWindowPutsManyPairsInARow() {
        #expect(fit(4, 1400, 500).columns > 1)
    }

    private func photos(_ count: Int, _ width: CGFloat, _ height: CGFloat) -> PairGridFit.Result {
        PairGridFit.best(
            count: count, size: CGSize(width: width, height: height),
            metrics: .init(ratio: 1.5, gap: gap, caption: 0, maxTile: 260, tilesPerCell: 1)
        )
    }

    @Test func atTheLargestSizeFewerRowsWin() {
        // 2 and 3 columns both reach 260 pt: two rows of three, not three rows of two.
        #expect(photos(6, 1000, 800) == .init(columns: 3, tile: 260))
    }

    @Test func equalRowsKeepTheFewerColumns() {
        // 3, 4 and 5 columns all give two rows at 260 pt: 3 + 3, never 5 + 1.
        #expect(photos(6, 1380, 800).columns == 3)
    }

    @Test func nothingFitsNothing() {
        #expect(fit(0, 800, 600).tile == 0)
        #expect(fit(3, 0, 600).tile == 0)
    }
}
