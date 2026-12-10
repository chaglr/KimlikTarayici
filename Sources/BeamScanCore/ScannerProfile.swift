import Foundation

/// What one scanner model needs for finding and cutting cards: the values that were measured on the HP OfficeJet 5200
/// and differ between scanners. Stored per scanner; `automatic(makeAndModel:)` picks one when none is stored.
public struct ScannerProfile: Codable, Equatable, Sendable {
    /// Millimetres along each edge of a glass preview that show the scanner's frame, not the glass.
    public var frameMillimetres: Double
    /// An outline within this many millimetres of ID-1 is cut at exactly that size.
    public var id1FitMillimetres: Double
    /// Gray level of the blank lid; nil follows the lid each scan shows.
    public var lidLevel: Int?
    /// The lid counts as open when the preview's edge band is this many gray levels darker than the lid.
    public var lidOpenMargin: Int
    /// Smallest fall in brightness (gray levels per pixel) taken for a card's edge.
    public var edgeStep: Double
    /// How far (share of the size) two found sides may lie from the ID-1 size apart and still both be used.
    public var sizeTolerance: Double
    /// Measured size over true size on each axis, from calibration. Shown in its summary only: detection and cutting
    /// do not read it, so a scaled scan is not corrected.
    public var xScale: Double
    public var yScale: Double
    /// Millimetres of a card this scanner does not show at each glass edge (keys are `AutoCrop.Edge` raw values), from
    /// calibration; nil while not measured. Optional, so profiles saved before it existed still decode.
    public var lostEdgeMillimetres: [String: Double]?

    public init(
        frameMillimetres: Double, id1FitMillimetres: Double, lidLevel: Int?, lidOpenMargin: Int,
        edgeStep: Double, sizeTolerance: Double, xScale: Double = 1, yScale: Double = 1,
        lostEdgeMillimetres: [String: Double]? = nil
    ) {
        self.frameMillimetres = frameMillimetres
        self.id1FitMillimetres = id1FitMillimetres
        self.lidLevel = lidLevel
        self.lidOpenMargin = lidOpenMargin
        self.edgeStep = edgeStep
        self.sizeTolerance = sizeTolerance
        self.xScale = xScale
        self.yScale = yScale
        self.lostEdgeMillimetres = lostEdgeMillimetres
    }

    /// Less than this lost at an edge does not show on a card.
    public static let cutOffMillimetres = 0.5

    /// Of the `edges` a card touches, those where this scanner is known to cut a card off; nil while that is not
    /// measured, so the app does not claim a cut-off it cannot know.
    public func cuttingEdges(_ edges: [AutoCrop.Edge]) -> [AutoCrop.Edge]? {
        lostEdgeMillimetres.map { lost in edges.filter { (lost[$0.rawValue] ?? 0) >= Self.cutOffMillimetres } }
    }

    /// The most this scanner loses at any of `edges`, in millimetres.
    public func lostMillimetres(at edges: [AutoCrop.Edge]) -> Double {
        edges.compactMap { lostEdgeMillimetres?[$0.rawValue] }.max() ?? 0
    }

    /// The values the app was tuned with on the HP OfficeJet 5200: a white lid at 252, open below 200.
    public static let hpOfficeJet5200 = Self(
        frameMillimetres: ScanTuning.glassFrameMillimetres, id1FitMillimetres: CardGeometry.id1FitMillimetres,
        lidLevel: ScanTuning.whiteLid, lidOpenMargin: ScanTuning.whiteLid - ScanTuning.lidOpenMeanGray,
        edgeStep: ScanTuning.registrationStep, sizeTolerance: ScanTuning.registrationSizeTolerance,
        // It does not show the outer ~2 mm of the glass on any side.
        lostEdgeMillimetres: Dictionary(uniqueKeysWithValues: AutoCrop.Edge.allCases.map { ($0.rawValue, 2.0) })
    )

    /// Any other scanner until it is calibrated: the lid is read from each scan, so a grey lid is not taken for an
    /// open one, and two found sides may differ a little more from the ID-1 size.
    public static let `default` = Self(
        frameMillimetres: ScanTuning.glassFrameMillimetres, id1FitMillimetres: CardGeometry.id1FitMillimetres,
        lidLevel: nil, lidOpenMargin: ScanTuning.whiteLid - ScanTuning.lidOpenMeanGray,
        edgeStep: ScanTuning.registrationStep, sizeTolerance: 0.01
    )

    /// The HP profile for an HP OfficeJet 5200 (eSCL `MakeAndModel`, e.g. "OfficeJet 5200 All-in-One Printer
    /// series"), `.default` for anything else.
    public static func automatic(makeAndModel: String?) -> Self {
        let model = makeAndModel?.lowercased() ?? ""
        return model.contains("officejet 5200") ? .hpOfficeJet5200 : .default
    }

    /// Whether a make and model names an HP device. HP's eSCL `MakeAndModel` often leaves out the brand
    /// ("OfficeJet 5200 All-in-One Printer series"), so its product lines count too.
    public static func isHP(makeAndModel: String?) -> Bool {
        let words = (makeAndModel ?? "").lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let brands: Set = ["hp", "hewlett", "officejet", "deskjet", "laserjet", "envy", "photosmart", "pagewide", "designjet"]
        return words.contains { brands.contains($0) }
    }

    // MARK: - Saved per scanner

    /// The profile saved for this scanner's UUID in `saved` (JSON by lowercased UUID, as `saving` writes it), or the
    /// automatic one for its model. A scanner without a UUID cannot have one saved.
    public static func profile(for capabilities: ScannerCapabilities?, saved: [String: Any]) -> Self {
        let stored = RememberedScanner.normalizedUUID(capabilities?.uuid).flatMap { saved[$0] as? Data }
        let automatic = automatic(makeAndModel: capabilities?.makeAndModel)
        guard var profile = stored.flatMap({ try? JSONDecoder().decode(Self.self, from: $0) }) else { return automatic }
        // Saved before calibration kept the lost edges: the model's own values, if it has any.
        if profile.lostEdgeMillimetres == nil { profile.lostEdgeMillimetres = automatic.lostEdgeMillimetres }
        return profile
    }

    /// Whether `saved` holds a profile for this scanner's UUID.
    public static func isSaved(for capabilities: ScannerCapabilities?, in saved: [String: Any]) -> Bool {
        RememberedScanner.normalizedUUID(capabilities?.uuid).map { saved[$0] != nil } ?? false
    }

    /// `saved` with `profile` stored for this scanner's UUID, or removed with nil (back to the automatic one);
    /// unchanged for a scanner without a UUID.
    public static func saving(_ profile: Self?, for capabilities: ScannerCapabilities?, in saved: [String: Any]) -> [String: Any] {
        guard let uuid = RememberedScanner.normalizedUUID(capabilities?.uuid) else { return saved }
        var result = saved
        result[uuid] = profile.flatMap { try? JSONEncoder().encode($0) }
        return result
    }
}
