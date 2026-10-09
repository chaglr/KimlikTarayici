import Foundation
import KimlikCore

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
        tasks[key]?.task.cancel()
        let token = UUID()
        let task = Task(priority: .background) { [weak self] in
            let info = await processor.recognize(image, policy: policy)
            guard !Task.isCancelled else { return }
            guard IntelligenceSettings.shared.policy.recognizeDocuments,
                  policy.useAppleIntelligence == IntelligenceSettings.shared.policy.useAppleIntelligence else { return }
            receive(info)
            if self?.tasks[key]?.token == token { self?.tasks[key] = nil }
        }
        tasks[key] = Job(token: token, task: task)
    }

    func cancel(_ cardID: UUID, side: CardSide? = nil) {
        for key in Array(tasks.keys) where key.cardID == cardID && (side == nil || key.side == side) {
            tasks.removeValue(forKey: key)?.task.cancel()
        }
    }

    func cancelAll() {
        for job in tasks.values { job.task.cancel() }
        tasks.removeAll()
    }

    deinit {
        for job in tasks.values { job.task.cancel() }
    }
}
