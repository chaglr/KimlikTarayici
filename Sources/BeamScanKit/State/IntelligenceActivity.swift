import Foundation
import BeamScanCore

@MainActor
@Observable
final class IntelligenceActivity {
    static let shared = IntelligenceActivity()
    private struct Job {
        let cardID: UUID
        var trace = RecognitionTrace()
    }
    private var jobs: [UUID: Job] = [:]
    private(set) var lastTrace = RecognitionTrace()
    /// The card that `lastTrace` belongs to; `forget` clears the trace once that card is removed.
    private var lastCardID: UUID?
    var isWorking: Bool { jobs.values.contains { $0.trace.isRunning } }
    var trace: RecognitionTrace { jobs.values.first(where: { $0.trace.isRunning })?.trace ?? lastTrace }
    func isRecognizing(_ cardID: UUID) -> Bool {
        jobs.values.contains { $0.cardID == cardID && $0.trace.isRunning }
    }
    func begin(_ token: UUID, cardID: UUID) { jobs[token] = Job(cardID: cardID) }
    func update(_ token: UUID, trace: RecognitionTrace) {
        guard jobs[token] != nil else { return }
        jobs[token]?.trace = trace
    }
    func finish(_ token: UUID) {
        guard let job = jobs.removeValue(forKey: token) else { return }
        var trace = job.trace
        for step in RecognitionTrace.Step.allCases where trace[step].state == .running {
            trace.record(step, state: .failed, duration: trace[step].duration)
        }
        lastTrace = trace
        lastCardID = job.cardID
    }
    /// Drops the last trace when it belongs to a removed card.
    func forget(_ cardID: UUID) {
        guard lastCardID == cardID else { return }
        lastTrace = RecognitionTrace()
        lastCardID = nil
    }
    func reset() { jobs.removeAll() }
}
