import Foundation
import BeamScanCore

/// Owns cancellable background recognition without retaining its UI owner.
@MainActor
final class RecognitionTasks {
    private struct Key: Hashable {
        let cardID: UUID
        let side: CardSide
    }
    private struct Job {
        let token: UUID
        let task: Task<Void, Never>
    }
    private var tasks: [Key: Job] = [:]

    func start(
        _ cardID: UUID, side: CardSide, image: ScanImage, processor: ImageProcessor,
        receive: @escaping @MainActor (CardInfo?) -> Void
    ) {
        let policy = IntelligenceSettings.shared.policy
        guard policy.recognizeDocuments else { return }
        let key = Key(cardID: cardID, side: side)
        if let previous = tasks[key] {
            previous.task.cancel()
            IntelligenceActivity.shared.finish(previous.token)
        }
        let token = UUID()
        IntelligenceActivity.shared.begin(token, cardID: cardID)
        let task = Task(priority: .background) { [weak self] in
            defer {
                IntelligenceActivity.shared.finish(token)
                if self?.tasks[key]?.token == token { self?.tasks[key] = nil }
            }
            let (stream, continuation) = AsyncStream<RecognitionTrace>.makeStream()
            let observer = Task { @MainActor in
                for await trace in stream { IntelligenceActivity.shared.update(token, trace: trace) }
            }
            let info = await processor.recognize(image, policy: policy) { continuation.yield($0) }
            continuation.finish()
            await observer.value
            guard !Task.isCancelled else { return }
            guard IntelligenceSettings.shared.policy.recognizeDocuments,
                  policy.useAppleIntelligence == IntelligenceSettings.shared.policy.useAppleIntelligence else { return }
            receive(info)
        }
        tasks[key] = Job(token: token, task: task)
    }

    func cancel(_ cardID: UUID, side: CardSide? = nil) {
        for key in Array(tasks.keys) where key.cardID == cardID && (side == nil || key.side == side) {
            if let job = tasks.removeValue(forKey: key) {
                job.task.cancel()
                IntelligenceActivity.shared.finish(job.token)
            }
        }
    }

    func cancelAll() {
        for job in tasks.values {
            job.task.cancel()
            IntelligenceActivity.shared.finish(job.token)
        }
        tasks.removeAll()
    }

    deinit {
        for job in tasks.values { job.task.cancel() }
    }
}
