import BeamScanCore
import Synchronization

/// Replays cached activity and shares live updates with all callers of the same image.
final class RecognitionUpdates: Sendable {
    private struct Storage {
        var isComplete = false
        var trace = RecognitionTrace()
        var observers: [@Sendable (RecognitionTrace) -> Void] = []
    }
    private let storage = Mutex(Storage())
    func subscribe(_ observer: @escaping @Sendable (RecognitionTrace) -> Void) {
        storage.withLock {
            if !$0.isComplete { $0.observers.append(observer) }
            observer($0.trace)
        }
    }
    var trace: RecognitionTrace { storage.withLock { $0.trace } }
    func finish() {
        storage.withLock {
            $0.isComplete = true
            $0.observers.removeAll()
        }
    }
    func send(_ trace: RecognitionTrace) {
        storage.withLock {
            $0.trace = trace
            for observer in $0.observers { observer(trace) }
        }
    }
}
