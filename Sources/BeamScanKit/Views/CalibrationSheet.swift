import BeamScanCore
import SwiftUI

/// The scanner calibration wizard: the empty glass, an ID card in the corner the scanner marks and then in the opposite
/// corner (the scan's top-left and bottom-right), each shown in `CalibrationGuide`, then what was measured.
struct CalibrationSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var calibration: CalibrationController
    @State private var showsDetails = false

    init(state: AppState) {
        _calibration = State(initialValue: CalibrationController(scanner: state.scanner, connection: state.connection, board: state.board))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let result = calibration.result {
                    summary(result)
                } else {
                    stepSection
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Calibrate Scanner")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(calibration.result == nil ? "Cancel" : "Discard") { dismiss() }
                }
                if calibration.result != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            calibration.save()
                            dismiss()
                        }
                    }
                }
            }
        }
        #if os(macOS)
        // A step is its picture and a few lines; the summary scrolls once its details are open.
        .frame(width: 440, height: calibration.result == nil ? 300 + CalibrationGuide.height + GlassMetrics.margin * 2 : 380)
        #endif
        // However the sheet closes (Cancel, or a swipe down on iPhone), a calibration scan still running stops.
        .onDisappear { state.scanner.cancel() }
    }

    private var stepSection: some View {
        let scanner = state.scanner
        return Section {
            CalibrationGuide(step: calibration.step)
            Text(instruction)
            if let problem = calibration.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            if scanner.isScanning {
                ProgressView(value: min(max(scanner.progress, 0), 1))
            } else {
                Button("Scan") { Task { await calibration.scan() } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        } header: {
            Text(title)
        }
    }

    private var title: LocalizedStringKey {
        switch calibration.step {
        case .emptyGlass: "Empty Glass"
        // By the scanner's own mark, not by sides or the hinge, which differ between printers (owner, 2026-11-09): the
        // scan starts at the marked corner (`.topLeft` in the scan), the second corner is the diagonal opposite.
        case .topLeft: "Marked Corner"
        case .bottomRight, .summary: "Opposite Corner"
        }
    }

    private var instruction: LocalizedStringKey {
        switch calibration.step {
        case .emptyGlass: "Remove everything from the glass and close the lid."
        case .topLeft: "Press an ID card into the corner of the glass with the small mark, as shown, against both edges, and close the lid."
        case .bottomRight, .summary: "Move the card diagonally into the opposite corner, as shown, against both edges, and close the lid."
        }
    }

    @ViewBuilder
    private func summary(_ result: Calibration.Result) -> some View {
        // In plain words first; the measured values are for the curious and for support.
        Section {
            Text("The scanner is measured. Save to cut cards on it with these values.")
            LabeledContent("Largest hidden edge") {
                Text(verbatim: result.lostMillimetres.values.max().map(millimetres) ?? "–")
            }
            DisclosureGroup("Details", isExpanded: $showsDetails) {}
        }
        if showsDetails { details(result) }
    }

    @ViewBuilder
    private func details(_ result: Calibration.Result) -> some View {
        Section {
            LabeledContent("Lid Level") { Text(verbatim: result.profile.lidLevel.map(String.init) ?? "–") }
            LabeledContent("Edge Step") { Text(result.profile.edgeStep, format: .number.precision(.fractionLength(0...1))) }
            LabeledContent("Scale") {
                if result.xScale == nil, result.yScale == nil {
                    Text("Not measured")
                } else {
                    Text(verbatim: "x \(scale(result.xScale)) · y \(scale(result.yScale))")
                }
            }
        }
        Section("Frame") { edgeRows(result.frameMillimetres) }
        Section("Lost Edge") { edgeRows(result.lostMillimetres) }
    }

    private func edgeRows(_ values: [AutoCrop.Edge: Double]) -> some View {
        ForEach(AutoCrop.Edge.allCases, id: \.self) { edge in
            LabeledContent {
                Text(verbatim: values[edge].map(millimetres) ?? "–")
            } label: {
                Text(verbatim: edge.title.localizedCapitalized)
            }
        }
    }

    private func millimetres(_ value: Double) -> String {
        Measurement(value: value, unit: UnitLength.millimeters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    private func scale(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(4))) } ?? "–"
    }
}

/// Settings › Scanner: calibrate the selected scanner, or go back to its built-in values. The host shows
/// `CalibrationSheet` when `showsWizard` turns true, outside any part disabled while scanning.
struct ScannerCalibrationRow: View {
    @Environment(AppState.self) private var state
    @Binding var showsWizard: Bool

    var body: some View {
        let connection = state.connection
        let reset = Button("Reset to Default") { connection.saveScannerProfile(nil) }.disabled(!connection.hasSavedProfile)
        let calibrate = Button("Calibrate…") { showsWizard = true }.disabled(!connection.canCalibrate)
        #if os(macOS)
        LabeledContent("Calibration") { HStack { reset; calibrate } }
        #else
        // Two buttons in one list row would both fire on a tap.
        calibrate
        reset
        #endif
    }
}
