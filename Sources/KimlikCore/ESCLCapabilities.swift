import Foundation

public enum ScanColor: String, CaseIterable, Identifiable, Sendable {
    case color = "RGB24"
    case gray = "Grayscale8"

    public var id: Self { self }
    public var title: String { self == .color ? loc("Full Color") : loc("Gray") }
}

/// How the scanner tunes the scan (`scan:Intent`). Automatic leaves it to the scanner.
public enum ScanIntent: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case photo = "Photo"
    case documentPage = "Document"
    case document = "TextAndGraphic"

    public var id: Self { self }

    public var title: String {
        switch self {
        case .automatic: loc("Automatic")
        case .photo: loc("Photo")
        case .documentPage: loc("Document")
        case .document: loc("Text and graphics")
        }
    }

    /// The eSCL value, nil for automatic.
    public var esclValue: String? { self == .automatic ? nil : rawValue }
}

public struct ScannerCapabilities: Sendable, Equatable {
    public var uuid: String?
    public var makeAndModel: String?
    public var version: String
    public var platenResolutions: [Int]
    /// Glass size in 1/300 inch.
    public var maxWidth: Int
    public var maxHeight: Int
    public var colorModes: [ScanColor]
    /// MIME types the platen can deliver, e.g. `image/jpeg`, `application/pdf`.
    public var documentFormats: [String]
    /// Scan intents the platen supports (`scan:Intent`), e.g. `Preview`, `Document`, `Photo`.
    public var intents: [String] = []
    /// `scan:MaxScanRegions`; 0 means the scanner takes no region and always scans its whole glass.
    public var maxScanRegions: Int?

    /// Image formats Beam Scan can read, best first: JPEG is small and embeds in PDFs as is, PNG is lossless,
    /// a PDF is rasterized page by page.
    public static let readableFormats = ["image/jpeg", "image/png", "application/pdf"]

    /// The first readable format the scanner offers, nil when it offers none of them.
    public static func preferredFormat(_ offered: [String]) -> String? {
        readableFormats.first { format in offered.contains { $0.caseInsensitiveCompare(format) == .orderedSame } }
    }

    public var platenDocumentFormat: String { Self.preferredFormat(documentFormats) ?? "image/jpeg" }

    /// The feeder's own list when it reports one, else the platen's.
    public var feederDocumentFormat: String {
        Self.preferredFormat(feederDocumentFormats.isEmpty ? documentFormats : feederDocumentFormats) ?? "image/jpeg"
    }

    public var feederResolutions: [Int] = []
    public var feederColorModes: [ScanColor] = []
    public var feederDocumentFormats: [String] = []
    public var feederIntents: [String] = []
    public var feederMaxWidth = 0
    public var feederMaxHeight = 0
    public var brightnessSupport: ScanAdjustmentSupport?
    public var contrastSupport: ScanAdjustmentSupport?
    public var hasFeeder: Bool { !feederResolutions.isEmpty }
    /// False for sheet-fed scanners, which have a feeder and no glass.
    public var hasPlaten = true

    public static let fallback = ScannerCapabilities(
        version: "2.0", platenResolutions: [150, 200, 300, 600], maxWidth: Glass.a4WidthUnits, maxHeight: Glass.a4HeightUnits
    )

    /// The supported resolution closest to `dpi`; the fallback list when none is known.
    public func clampedDPI(_ dpi: Int) -> Int {
        let list = platenResolutions.isEmpty ? Self.fallback.platenResolutions : platenResolutions
        if list.contains(dpi) { return dpi }
        return list.min { abs(Double($0) - Double(dpi)) < abs(Double($1) - Double(dpi)) } ?? 300
    }

    /// Resolutions a scanner may plausibly report; anything outside is a corrupt or hostile answer and ignored.
    static let plausibleResolutions = 50...4800
    /// Largest glass edge accepted from the network (1/300 inch, ~85 cm); keeps later size maths in range.
    static let maxPlausibleGlassUnits = 10_000

    /// Resolutions offered when a scanner only reports a continuous `ResolutionRange`.
    static let standardResolutions = [75, 100, 150, 200, 300, 400, 600, 1200]

    public init(
        version: String, platenResolutions: [Int], maxWidth: Int, maxHeight: Int,
        colorModes: [ScanColor] = ScanColor.allCases, documentFormats: [String] = ["image/jpeg"],
        uuid: String? = nil, makeAndModel: String? = nil
    ) {
        self.uuid = uuid
        self.makeAndModel = makeAndModel
        self.version = version
        self.platenResolutions = platenResolutions
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.colorModes = colorModes
        self.documentFormats = documentFormats
    }

    public init(xml: String) {
        let root = ESCLXMLNode.parse(xml)
        let platen = root.firstDescendant("Platen").map { $0.firstDescendant("PlatenInputCaps") ?? $0 }
        let resolutions = platen.map(Self.resolutions(in:)) ?? []
        let modes = (platen?.descendants("ColorMode") ?? []).compactMap { ScanColor(rawValue: $0.value) }
        var formats: [String] = []
        for node in (platen?.descendants("DocumentFormat") ?? []) + (platen?.descendants("DocumentFormatExt") ?? [])
        where !node.value.isEmpty && !formats.contains(node.value) { formats.append(node.value) }
        self.init(
            version: root.firstDescendant("Version").map(\.value).flatMap { $0.isEmpty ? nil : $0 } ?? Self.fallback.version,
            platenResolutions: resolutions.isEmpty ? Self.fallback.platenResolutions : resolutions,
            maxWidth: platen?.firstDescendant("MaxWidth").flatMap { Self.glassUnits($0.value) } ?? Self.fallback.maxWidth,
            maxHeight: platen?.firstDescendant("MaxHeight").flatMap { Self.glassUnits($0.value) } ?? Self.fallback.maxHeight,
            colorModes: modes.isEmpty ? ScanColor.allCases : Array(Set(modes)).sorted { $0.rawValue < $1.rawValue },
            documentFormats: formats.isEmpty ? ["image/jpeg"] : formats,
            uuid: root.firstDescendant("UUID")?.value, makeAndModel: root.firstDescendant("MakeAndModel")?.value
        )
        // Some feeders list only their two-sided caps; those scan one side as well when no duplex is asked for.
        if let feeder = root.firstDescendant("AdfSimplexInputCaps") ?? root.firstDescendant("AdfDuplexInputCaps") {
            feederResolutions = Self.resolutions(in: feeder)
            feederColorModes = feeder.descendants("ColorMode").compactMap { ScanColor(rawValue: $0.value) }
            feederDocumentFormats = (feeder.descendants("DocumentFormat") + feeder.descendants("DocumentFormatExt"))
                .map(\.value).filter { !$0.isEmpty }
            feederIntents = feeder.descendants("Intent").map(\.value)
            feederMaxWidth = feeder.firstDescendant("MaxWidth").flatMap { Self.glassUnits($0.value) } ?? Glass.a4WidthUnits
            feederMaxHeight = feeder.firstDescendant("MaxHeight").flatMap { Self.glassUnits($0.value) } ?? Glass.a4HeightUnits
        }
        brightnessSupport = root.firstDescendant("BrightnessSupport").flatMap(ScanAdjustmentSupport.init)
        contrastSupport = root.firstDescendant("ContrastSupport").flatMap(ScanAdjustmentSupport.init)
        intents = (platen?.descendants("Intent") ?? []).map(\.value).filter { !$0.isEmpty }
        maxScanRegions = platen?.firstDescendant("MaxScanRegions").flatMap { Int($0.value) }
        hasPlaten = platen != nil || root.firstDescendant("Adf") == nil
    }

    private static func glassUnits(_ text: String) -> Int? {
        Int(text).flatMap { (1...maxPlausibleGlassUnits).contains($0) ? $0 : nil }
    }

    private static func resolutions(in platen: ESCLXMLNode) -> [Int] {
        var result = Set<Int>()
        for node in platen.descendants("XResolution") {
            if node.children.isEmpty {
                if let value = Int(node.value), plausibleResolutions.contains(value) { result.insert(value) }
            } else if let low = node.firstDescendant("Min").flatMap({ Int($0.value) }),
                      let high = node.firstDescendant("Max").flatMap({ Int($0.value) }) {
                result.formUnion(derive(min: low, max: high, step: node.firstDescendant("Step").flatMap { Int($0.value) }))
            }
        }
        for range in platen.descendants("ResolutionRange") where range.firstDescendant("XResolution") == nil {
            if let low = range.firstDescendant("Min").flatMap({ Int($0.value) }),
               let high = range.firstDescendant("Max").flatMap({ Int($0.value) }) {
                result.formUnion(derive(min: low, max: high, step: range.firstDescendant("Step").flatMap { Int($0.value) }))
            }
        }
        return result.sorted()
    }

    /// Standard resolutions inside a continuous range, respecting its step.
    static func derive(min low: Int, max high: Int, step: Int?) -> [Int] {
        // Intersect with the plausible range so a bogus bound (e.g. Int.max) can neither trap nor leak through.
        let low = Swift.max(low, plausibleResolutions.lowerBound), high = Swift.min(high, plausibleResolutions.upperBound)
        guard low > 0, high >= low else { return [] }
        let values = standardResolutions.filter { value in
            value >= low && value <= high && (step.map { $0 <= 1 || (value - low) % $0 == 0 } ?? true)
        }
        return values.isEmpty ? Array(Set([low, high])).sorted() : values
    }
}
