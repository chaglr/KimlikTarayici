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
    public var adfState: ADFState?
    /// `JobUri` of every job the scanner lists that is not finished (`scan:Jobs`); empty when it has none.
    /// Scanners keep finished jobs in the list for a while (`JobState` Completed, Canceled or Aborted);
    /// those are left out. A job without a readable state counts as active.
    public var jobURIs: [String]

    public init(state: ScannerState, adfLoaded: Bool? = nil, adfState: ADFState? = nil, jobURIs: [String] = []) {
        self.state = state
        self.adfLoaded = adfLoaded
        self.adfState = adfState
        self.jobURIs = jobURIs
    }

    public init(xml: String) {
        let root = ESCLXMLNode.parse(xml)
        if let value = root.firstDescendant("State")?.value, !value.isEmpty {
            state = ScannerState(rawValue: value) ?? .idle
        } else {
            state = .stopped
        }
        let jobs = root.descendants("JobInfo")
        let listed = jobs.isEmpty ? root.descendants("JobUri").map(\.value) : jobs.compactMap { job -> String? in
            guard !Self.finishedJobStates.contains(job.firstDescendant("JobState")?.value ?? "") else { return nil }
            return job.firstDescendant("JobUri")?.value
        }
        jobURIs = listed.filter { !$0.isEmpty }
        adfState = root.firstDescendant("AdfState").flatMap { ADFState(rawValue: $0.value) }
        switch adfState {
        case .loaded: adfLoaded = true
        case .empty: adfLoaded = false
        default: adfLoaded = nil
        }
    }

    static let finishedJobStates: Set<String> = ["Completed", "Canceled", "Aborted"]
}
