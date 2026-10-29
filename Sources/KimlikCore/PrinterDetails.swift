import Foundation

/// Brand-neutral printer details for the status popover, from HP LEDM or from IPP Get-Printer-Attributes.
public struct PrinterDetails: Sendable, Equatable {
    /// Things the user should look at on the device.
    public enum Attention: Sendable, Hashable {
        case inkLow
        case inkVeryLow
        case inkEmpty
        case cartridgeMissing
        case documentFeederJam
        case documentFeederDoorOpen
        case paperTrayEmptyOrOpen
        case paperJam
        case doorOrCoverOpen
    }

    /// IPP printer-state.
    public enum State: Sendable, Equatable {
        case idle, processing, stopped

        public init?(ippValue: Int) {
            switch ippValue {
            case 3: self = .idle
            case 4: self = .processing
            case 5: self = .stopped
            default: return nil
            }
        }
    }

    public struct RGB: Sendable, Equatable {
        public let red, green, blue: Double
    }

    public struct InkLevel: Sendable, Equatable {
        /// Marker name, or an HP label code such as "K" or "CMY"; may be empty.
        public let name: String
        /// 0...100, or nil when the device does not know.
        public let percent: Int?
        /// One or more "#RRGGBB" values, e.g. "#00FFFF#FF00FF#FFFF00" for a tri-color cartridge.
        public let colorHex: String?

        /// The colors in `colorHex`; invalid parts are skipped.
        public var colors: [RGB] {
            (colorHex ?? "").split(separator: "#").compactMap { part in
                guard part.count == 6, let value = UInt32(part, radix: 16) else { return nil }
                return RGB(
                    red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
                    blue: Double(value & 0xFF) / 255
                )
            }
        }

        public init(name: String, percent: Int?, colorHex: String?) {
            self.name = name
            self.percent = percent.flatMap { (0...100).contains($0) ? $0 : nil }
            self.colorHex = colorHex
        }
    }

    public typealias PowerSettings = HPPrinterStatus.PowerSettings

    public let inkLevels: [InkLevel]
    public let isInPowerSave: Bool
    public let attention: [Attention]
    /// HP LEDM only.
    public let power: PowerSettings?
    /// IPP only.
    public let state: State?
    /// IPP printer-make-and-model.
    public let makeAndModel: String?
    /// HP LEDM only.
    public let firmware: HPPrinterStatus.Firmware?

    public init(
        inkLevels: [InkLevel] = [], isInPowerSave: Bool = false, attention: [Attention] = [],
        power: PowerSettings? = nil, state: State? = nil, makeAndModel: String? = nil,
        firmware: HPPrinterStatus.Firmware? = nil
    ) {
        self.inkLevels = inkLevels
        self.isInPowerSave = isInPowerSave
        self.attention = attention.reduce(into: []) { result, item in
            if !result.contains(item) { result.append(item) }
        }
        self.power = power
        self.state = state
        self.makeAndModel = makeAndModel
        self.firmware = firmware
    }

    public var isEmpty: Bool {
        inkLevels.isEmpty && !isInPowerSave && attention.isEmpty && power == nil && state != .stopped && firmware == nil
    }

    // MARK: - HP LEDM

    public init(hp status: HPPrinterStatus) {
        self.init(
            inkLevels: status.inkLevels.map { InkLevel(name: $0.label, percent: $0.percent, colorHex: nil) },
            isInPowerSave: status.isInPowerSave,
            attention: status.categories.compactMap(Self.attention(for:)),
            power: status.power,
            firmware: status.firmware
        )
    }

    static func attention(for category: HPPrinterStatus.Category) -> Attention? {
        switch category {
        case .cartridgeLow: .inkLow
        case .cartridgeVeryLow: .inkVeryLow
        case .cartridgeMissing: .cartridgeMissing
        case .scannerAdfJam: .documentFeederJam
        case .scannerAdfDoorOpen: .documentFeederDoorOpen
        case .trayEmptyOrOpen: .paperTrayEmptyOrOpen
        case .jamInPrinter: .paperJam
        case .closeDoorOrCover: .doorOrCoverOpen
        default: nil
        }
    }

    // MARK: - IPP

    /// Details from a Get-Printer-Attributes response; nil when it carries nothing to show.
    public init?(ipp attributes: IPPAttributes) {
        let reasons = attributes.strings("printer-state-reasons").map(Self.reasonKeyword)
        let state = attributes.integers("printer-state").first.flatMap(State.init(ippValue:))
        let model = attributes.strings("printer-make-and-model").first.flatMap { $0.isEmpty ? nil : $0 }
        let details = PrinterDetails(
            inkLevels: Self.inkLevels(attributes),
            isInPowerSave: reasons.contains { Self.powerSaveReasons.contains($0) },
            attention: reasons.compactMap(Self.attention(forReason:)),
            state: state,
            makeAndModel: model
        )
        guard !details.isEmpty else { return nil }
        self = details
    }

    static let powerSaveReasons: Set = ["sleep", "power-save", "standby", "hibernate"]

    /// "toner-low-warning" → "toner-low"; RFC 8011 severity suffixes do not change the meaning.
    static func reasonKeyword(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespaces).lowercased()
        for suffix in ["-warning", "-error", "-report"] where value.hasSuffix(suffix) {
            return String(value.dropLast(suffix.count))
        }
        return value
    }

    /// Maps a printer-state-reasons keyword (with or without severity suffix) to an attention item.
    public static func attention(forReason raw: String) -> Attention? {
        switch reasonKeyword(raw) {
        case "toner-low", "marker-supply-low", "ink-low": .inkLow
        case "toner-empty", "marker-supply-empty", "ink-empty": .inkEmpty
        case "marker-supply-missing", "toner-missing", "ink-missing": .cartridgeMissing
        case "media-empty", "media-needed", "input-tray-missing": .paperTrayEmptyOrOpen
        case "media-jam", "input-tray-jam", "output-tray-jam": .paperJam
        case "cover-open", "door-open", "interlock-open": .doorOrCoverOpen
        default: nil
        }
    }

    /// Unknown levels (-1 unavailable, -2 unknown, -3 some remaining) get no percent.
    /// Waste containers and other non-colorant markers are left out.
    static func inkLevels(_ attributes: IPPAttributes) -> [InkLevel] {
        let names = attributes.strings("marker-names")
        let levels = attributes.integers("marker-levels")
        let colors = attributes.strings("marker-colors")
        let types = attributes.strings("marker-types")
        let count = max(names.count, levels.count)
        return (0..<count).compactMap { index in
            let type = types.indices.contains(index) ? types[index].lowercased() : nil
            if let type, type.hasPrefix("waste") || !(type.contains("ink") || type.contains("toner")) { return nil }
            let color = colors.indices.contains(index) ? colors[index] : nil
            return InkLevel(
                name: names.indices.contains(index) ? names[index] : "",
                percent: levels.indices.contains(index) ? levels[index] : nil,
                colorHex: color.flatMap { $0.hasPrefix("#") ? $0 : nil }
            )
        }
    }

    // MARK: - Fetching

    /// An HP device is asked over HP LEDM first, then IPP; any other brand over IPP only. `makeAndModel` nil (not
    /// known yet) asks as for an HP, then IPP.
    public static func fetch(scannerURL: URL, ippResourcePath: String? = nil, makeAndModel: String? = nil) async -> PrinterDetails? {
        if asksLEDM(makeAndModel: makeAndModel), let status = await HPDeviceInfoClient(baseURL: scannerURL).fetch() {
            return PrinterDetails(hp: status)
        }
        guard !Task.isCancelled, let host = scannerURL.host(percentEncoded: true) else { return nil }
        return await IPPClient(host: host, resourcePath: ippResourcePath).fetch()
    }

    /// Whether HP LEDM is worth asking: an HP device, or one whose model is not known yet.
    static func asksLEDM(makeAndModel: String?) -> Bool {
        makeAndModel == nil || ScannerProfile.isHP(makeAndModel: makeAndModel)
    }
}
