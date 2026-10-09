import Foundation
import KimlikCore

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
    }
    func reset() { jobs.removeAll() }
}
