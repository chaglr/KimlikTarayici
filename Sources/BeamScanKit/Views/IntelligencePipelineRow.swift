import BeamScanCore
import SwiftUI

/// One step of the on-device recognition: what it does and how it went; with `showsDetails`, also where it runs and how
/// long it took. Reads the live trace, so it changes while a card is being recognised. The glass column shows the quiet
/// form, Settings and the classic indicator the detailed one.
struct IntelligencePipelineRow: View {
    let step: RecognitionTrace.Step
    let name: String
    let compute: String
    let icon: String
    var showsDetails = true
    private let activity = IntelligenceActivity.shared

    var body: some View {
        let entry = activity.trace[step]
        let duration = entry.duration.components
        let milliseconds = Double(duration.seconds) * 1_000 + Double(duration.attoseconds) / 1e15
        HStack {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 22)
            VStack(alignment: .leading) {
                Text(verbatim: name)
                if showsDetails { Text(verbatim: compute).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing) {
                if showsDetails {
                    Text(verbatim: label(entry.state))
                    Text(verbatim: milliseconds.formatted(.number.precision(.fractionLength(0))) + " ms")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                } else if entry.state == .failed || entry.state == .timedOut {
                    // What went wrong, not only that it did.
                    Label {
                        Text(verbatim: reason(entry.state)).foregroundStyle(.secondary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                } else {
                    Text(verbatim: label(entry.state)).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func label(_ state: RecognitionTrace.State) -> String {
        switch state {
        case .skipped: loc("Skipped")
        case .running: loc("Running")
        case .done: loc("Completed")
        case .failed: loc("Failed")
        case .timedOut: loc("Timed out")
        }
    }

    private func reason(_ state: RecognitionTrace.State) -> String {
        if state == .timedOut { return loc("Took too long") }
        return switch step {
        case .visionOCR: loc("Text could not be read")
        case .modelClassify: loc("Type not recognized")
        case .mrzParse: loc("MRZ not valid")
        }
    }
}
