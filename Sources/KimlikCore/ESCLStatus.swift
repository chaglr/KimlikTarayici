import Foundation

/// What the scanner reports about itself (`pwg:State` in ScannerStatus).
public enum ScannerState: String, Sendable {
    case idle = "Idle", processing = "Processing", testing = "Testing", stopped = "Stopped", down = "Down"

    /// A missing or unparsable state means the scanner is not answering sensibly (`stopped`);
    /// a state this enum does not know is treated as `idle` so a new firmware value never blocks scanning.
    public init(statusXML xml: String) {
        self = ScannerStatus(xml: xml).state
    }
}

/// Parsed ScannerStatus document.
public struct ScannerStatus: Sendable, Equatable {
    public var state: ScannerState
    /// `scan:AdfState`: true when `ScannerAdfLoaded`, false when `ScannerAdfEmpty`, nil if absent or something else (jam, ...).
    public var adfLoaded: Bool?
    /// `JobUri` of every job the scanner still lists (`scan:Jobs`); empty when it has none.
    public var jobURIs: [String]

    public init(state: ScannerState, adfLoaded: Bool? = nil, jobURIs: [String] = []) {
        self.state = state
        self.adfLoaded = adfLoaded
        self.jobURIs = jobURIs
    }

    public init(xml: String) {
        let root = ESCLXMLNode.parse(xml)
        if let value = root.firstDescendant("State")?.value, !value.isEmpty {
            state = ScannerState(rawValue: value) ?? .idle
        } else {
            state = .stopped
        }
        jobURIs = root.descendants("JobUri").map(\.value).filter { !$0.isEmpty }
        switch root.firstDescendant("AdfState")?.value {
        case "ScannerAdfLoaded": adfLoaded = true
        case "ScannerAdfEmpty": adfLoaded = false
        default: adfLoaded = nil
        }
    }
}
