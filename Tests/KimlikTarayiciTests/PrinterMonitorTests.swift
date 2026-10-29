import Foundation
import Testing
@testable import KimlikTarayici

/// Holds one address lookup open until the test answers it.
@MainActor
private final class LookupGate {
    private var continuation: CheckedContinuation<PrinterMonitor.Lookup, Never>?
    private(set) var asked = false

    func lookup() async -> PrinterMonitor.Lookup {
        asked = true
        return await withCheckedContinuation { continuation = $0 }
    }

    func answer(_ lookup: PrinterMonitor.Lookup) {
        continuation?.resume(returning: lookup)
        continuation = nil
    }
}

@MainActor
@Test func lookupFinishingAfterResetChangesNothing() async {
    let monitor = PrinterMonitor()
    let gate = LookupGate()
    monitor.start(resolve: { await gate.lookup() }, onTick: {})
    while !gate.asked { await Task.yield() }

    // The user picks another scanner while the old lookup is still running.
    monitor.reset()
    gate.answer(.offline)
    for _ in 0..<5 { await Task.yield() }

    #expect(monitor.health == .searching)
}

@MainActor
@Test func identityChangedLookupShowsWarningNotOutage() async {
    let monitor = PrinterMonitor()
    let gate = LookupGate()
    monitor.start(resolve: { await gate.lookup() }, onTick: {})
    while !gate.asked { await Task.yield() }

    gate.answer(.identityChanged)
    while monitor.health == .searching { await Task.yield() }

    #expect(monitor.health == .identityChanged)
    #expect(monitor.unreachableSince == nil)
    #expect(monitor.baseURL == nil)
    monitor.reset()
}
