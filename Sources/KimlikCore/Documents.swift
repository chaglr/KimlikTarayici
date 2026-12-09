import CoreGraphics
import Foundation

public enum ScanInputSource: String, Sendable {
    case platen = "Platen", feeder = "Feeder"
}

public enum ADFState: String, Sendable {
    case loaded = "ScannerAdfLoaded", empty = "ScannerAdfEmpty"
    case jam = "ScannerAdfJam", doorOpen = "ScannerAdfDoorOpen"
}

/// Hardware adjustment bounds; invalid capability ranges are ignored.
public struct ScanAdjustmentSupport: Sendable, Equatable {
    public let min: Int
    public let max: Int
    public let normal: Int

    init?(node: ESCLXMLNode) {
        guard let low = node.firstDescendant("Min").flatMap({ Int($0.value) }),
              let high = node.firstDescendant("Max").flatMap({ Int($0.value) }),
              let normal = node.firstDescendant("Normal").flatMap({ Int($0.value) }),
              low < high, (low...high).contains(normal) else { return nil }
        min = low
        max = high
        self.normal = normal
    }

    public func clamped(_ value: Int) -> Int { Swift.min(max, Swift.max(min, value)) }

    static func xml(_ name: String, value: Int?, support: Self?) -> String {
        guard let support, let value, support.clamped(value) != support.normal else { return "" }
        return "\n  <scan:\(name)>\(support.clamped(value))</scan:\(name)>"
    }
}

public enum DocumentsError: LocalizedError {
    case noFeeder, loadPaper, jam, doorOpen

    public var errorDescription: String? {
        switch self {
        case .noFeeder: loc("This scanner cannot scan A4 pages from a feeder. Use the glass for a single page.")
        case .loadPaper: loc("Load the paper face up in the feeder, or scan a single page on the glass.")
        case .jam: loc("Paper is jammed in the feeder. Clear the jam and add the remaining pages again.")
        case .doorOpen: loc("The feeder door is open. Close it and add the remaining pages again.")
        }
    }
}

/// Document scanning uses the feeder's own capabilities and preserves each page's physical dimensions.
public enum Documents {
    public static func feederDPI(_ requested: Int = 300, capabilities: ScannerCapabilities) -> Int {
        let values = capabilities.feederResolutions.filter { $0 <= 600 }
        let wanted = Swift.min(requested, 600)
        return values.min { abs(Double($0) - Double(wanted)) < abs(Double($1) - Double(wanted)) } ?? 300
    }

    static func intent(_ offered: [String]) -> String? {
        ["Document", "TextAndGraphic"].first { offered.contains($0) }
    }

    public static func validateFeeder(_ capabilities: ScannerCapabilities) throws {
        // A4 wide and at least Letter long: a Letter feeder (8.5 × 11 in) takes A4 pages minus their last 6 mm.
        guard capabilities.hasFeeder, capabilities.feederMaxWidth >= Glass.a4WidthUnits,
              capabilities.feederMaxHeight >= Glass.letterHeightUnits,
              capabilities.feederResolutions.contains(where: { $0 <= 600 }) else { throw DocumentsError.noFeeder }
    }

    public static func checkADF(_ status: ScannerStatus) throws {
        switch status.adfState {
        case .jam: throw DocumentsError.jam
        case .doorOpen: throw DocumentsError.doorOpen
        default: break
        }
    }

    public static func layout(for image: ScanImage, page: CGSize = PageLayout.a4, fillsPage: Bool = false) -> PageLayout {
        PageLayout(documentSize: image.sizeInMillimeters, page: page, fillsPage: fillsPage)
    }
}
