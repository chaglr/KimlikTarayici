import Foundation

/// Actual pipeline activity, without inferring hardware utilization.
public struct RecognitionTrace: Sendable, Equatable {
    public enum Step: String, Sendable, CaseIterable { case visionOCR, mrzParse, modelClassify }
    public enum State: String, Sendable { case skipped, running, done, failed, timedOut }
    public struct Entry: Sendable, Equatable {
        public var state: State = .skipped
        public var duration: Duration = .zero
    }
    public private(set) var entries: [Step: Entry] = [:]
    public init() {}
    public subscript(step: Step) -> Entry { entries[step] ?? Entry() }
    public var isRunning: Bool { entries.values.contains { $0.state == .running } }
    public mutating func record(_ step: Step, state: State, duration: Duration = .zero) {
        entries[step] = Entry(state: state, duration: duration)
    }
}
