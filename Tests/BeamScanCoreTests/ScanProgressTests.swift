import Testing
@testable import BeamScanCore

struct ScanProgressTests {
    private let estimator = ScanProgressEstimator(dpi: 600, areaFraction: ScanProgressEstimator.cardAreaFraction)

    @Test func slicesAreContiguousAndCoverUnitRange() {
        let phases = ScanPhase.allCases
        #expect(phases.first?.slice.lowerBound == 0)
        #expect(phases.last?.slice.upperBound == 1)
        for (first, second) in zip(phases, phases.dropFirst()) { #expect(first.slice.upperBound == second.slice.lowerBound) }
    }

    @Test func progressIsMonotonicAndStaysInsideSlice() {
        for phase in ScanPhase.allCases {
            var last = -1.0
            for step in 0...2000 {
                let value = estimator.progress(in: phase, elapsed: Double(step) * 0.1)
                #expect(value >= last)
                #expect(value >= phase.slice.lowerBound)
                #expect(value < phase.slice.upperBound)
                last = value
            }
        }
    }

    @Test func startsAtSliceStart() {
        #expect(estimator.progress(in: .scanning, elapsed: 0) == ScanPhase.scanning.slice.lowerBound)
    }

    @Test func scanDurationScalesWithDPIAndArea() {
        let card = ScanProgressEstimator.cardAreaFraction
        let high = ScanProgressEstimator(dpi: 600, areaFraction: card).expectedDuration(of: .scanning)
        let low = ScanProgressEstimator(dpi: 300, areaFraction: card).expectedDuration(of: .scanning)
        let glass = ScanProgressEstimator(dpi: 600, areaFraction: nil).expectedDuration(of: .scanning)
        #expect(abs(high - 12) < 0.01)
        #expect(abs(low - 4) < 0.5)
        #expect(glass > high * 5)
    }
}
