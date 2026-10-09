import Foundation

/// Runs blocking image work (decoding, Vision, Core Image) on a GCD queue instead of Swift's shared
/// thread pool. Vision blocks its caller while it schedules its own work on that pool, so calling it
/// from tasks can starve the pool and deadlock.
enum ImageWork {
    private static let queue = DispatchQueue(label: "local.kimliktarayici.image-work", qos: .userInitiated)

    static func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    static func perform<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try work() }) }
        }
    }
}
