import Foundation

/// The stages of one side's scan, in order.
public enum ScanPhase: Int, CaseIterable, Sendable {
    case connecting, preview, locating, scanning, processing

    public var title: String {
        switch self {
        case .connecting: loc("Connecting")
        case .preview: loc("Preview scan")
        case .locating: loc("Finding card")
        case .scanning: loc("Scanning")
        case .processing: loc("Processing")
        }
    }

    /// The part of 0…1 this phase owns.
    public var slice: ClosedRange<Double> {
        switch self {
        case .connecting: 0...0.05
        case .preview: 0.05...0.30
        case .locating: 0.30...0.35
        case .scanning: 0.35...0.90
        case .processing: 0.90...1.0
        }
    }
}

/// Estimates progress for a scanner that reports none: each phase eases asymptotically towards the end
/// of its slice over an expected duration and only reaches it when the phase really finishes.
public struct ScanProgressEstimator: Sendable {
    /// Share of the glass a card covers (about 54 × 86 mm of an A4 sheet).
    public static let cardAreaFraction = 0.08
    /// Resolution in dpi at which a card scan takes `referenceSeconds`.
    private static let referenceDPI = 600.0
    /// Measured seconds for a card at `referenceDPI`.
    private static let referenceSeconds = 12.0
    /// Scan time grows with dpi to this power (4 s at 300 dpi against 12 s at 600).
    private static let dpiExponent = 1.585
    /// Share of a card scan's time that does not depend on the scanned area…
    private static let fixedTimeShare = 0.35
    /// …and the share that grows with the scanned area.
    private static let areaTimeShare = 0.65
    /// Smallest area fraction used for the estimate, so a tiny region never predicts zero time.
    private static let minimumAreaFraction = 0.01
    /// Lowest dpi used for the estimate.
    private static let minimumDPI = 75
    /// The expected duration spans this many time constants of the easing curve (about 92 % of the slice).
    private static let timeConstantsPerPhase = 2.5
    /// Highest share of a slice the easing may reach before the phase really ends.
    private static let maxEasedShare = 0.98

    public var dpi: Int
    /// Fraction of the glass the high-resolution scan covers; nil scans everything.
    public var areaFraction: Double?

    public init(dpi: Int, areaFraction: Double? = nil) {
        self.dpi = dpi
        self.areaFraction = areaFraction
    }

    /// Expected duration in seconds of a phase.
    public func expectedDuration(of phase: ScanPhase) -> Double {
        switch phase {
        case .connecting: return 1.0
        case .preview: return 5.0
        case .locating: return 0.5
        case .processing: return 2.0
        case .scanning:
            // About 12 s for a card at 600 dpi and 4 s at 300 dpi: time grows with dpi^1.585.
            let area = min(max(areaFraction ?? 1, Self.minimumAreaFraction), 1)
            let dpiFactor = pow(Double(max(dpi, Self.minimumDPI)) / Self.referenceDPI, Self.dpiExponent)
            return Self.referenceSeconds * dpiFactor * (Self.fixedTimeShare + Self.areaTimeShare * area / Self.cardAreaFraction)
        }
    }

    /// Progress while `phase` has been running for `elapsed` seconds. Monotonic in `elapsed`, within
    /// the phase's slice, and strictly below its upper bound.
    public func progress(in phase: ScanPhase, elapsed: Double) -> Double {
        let slice = phase.slice
        let tau = expectedDuration(of: phase) / Self.timeConstantsPerPhase
        let eased = 1 - exp(-max(elapsed, 0) / tau)
        return slice.lowerBound + (slice.upperBound - slice.lowerBound) * min(eased, Self.maxEasedShare)
    }
}
