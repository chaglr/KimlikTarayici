import KimlikCore
import SwiftUI

/// One step of the on-device recognition: what it does, where it runs, how it went and how long it took. Reads the live
/// trace, so it changes while a card is being recognised. Shared by the classic indicator and the glass column.
struct IntelligencePipelineRow: View {
    let step: RecognitionTrace.Step
    let name: String
    let compute: String
    let icon: String
    private let activity = IntelligenceActivity.shared

    var body: some View {
        let entry = activity.trace[step]
        let duration = entry.duration.components
        let milliseconds = Double(duration.seconds) * 1_000 + Double(duration.attoseconds) / 1e15
        let label = switch entry.state {
        case .skipped: loc("Skipped")
        case .running: loc("Running")
        case .done: loc("Completed")
        case .failed: loc("Failed")
        case .timedOut: loc("Timed out")
        }
        HStack {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 22)
            VStack(alignment: .leading) {
                Text(verbatim: name)
                Text(verbatim: compute).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(verbatim: label)
                Text(verbatim: milliseconds.formatted(.number.precision(.fractionLength(0))) + " ms")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
