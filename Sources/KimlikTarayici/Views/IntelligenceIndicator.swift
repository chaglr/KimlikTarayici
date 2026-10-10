import AppKit
import FoundationModels
import KimlikCore
import SwiftUI

@MainActor
struct IntelligenceIndicator: View {
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsPopover = false
    @State private var availability = SystemLanguageModel.default.availability
    private let activity = IntelligenceActivity.shared

    private var status: String {
        if activity.isWorking { return loc("Working") }
        if !state.intelligence.policy.useAppleIntelligence { return loc("Off") }
        switch availability {
        case .available: return loc("Ready")
        case .unavailable: return loc("Unavailable")
        }
    }

    private var reason: String {
        switch availability {
        case .available: loc("Apple Intelligence is ready")
        case .unavailable(.deviceNotEligible): loc("Apple Intelligence is not available on this Mac")
        case .unavailable(.appleIntelligenceNotEnabled): loc("Apple Intelligence is turned off in System Settings")
        case .unavailable(.modelNotReady): loc("Apple Intelligence model is still downloading")
        @unknown default: loc("Apple Intelligence is not available on this Mac")
        }
    }

    var body: some View {
        Button { showsPopover.toggle() } label: {
            ViewThatFits(in: .horizontal) {
                Label {
                    Text(verbatim: "Apple Intelligence")
                } icon: {
                    intelligenceIcon
                }
                .fixedSize()
                intelligenceIcon
            }
        }
        .buttonStyle(.glass)
        // Neutral glass: the status pill is information, not an action, so it must not take the window accent.
        .tint(nil)
        .modifier(IntelligenceGlow(active: activity.isWorking, cornerRadius: 20, staticUnderReduceMotion: true))
        .accessibilityLabel(Text(verbatim: "Apple Intelligence, \(status)"))
        .accessibilityValue(Text(verbatim: status == loc("Unavailable") ? reason : status))
        .help(Text(verbatim: "Apple Intelligence · \(status)"))
        .popover(isPresented: $showsPopover) { popover }
        .onChange(of: showsPopover) { _, _ in availability = SystemLanguageModel.default.availability }
        .onChange(of: scenePhase) { _, _ in availability = SystemLanguageModel.default.availability }
        .task {
            while !Task.isCancelled {
                availability = SystemLanguageModel.default.availability
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }

    private var intelligenceIcon: some View {
        Image(systemName: NSImage(systemSymbolName: "apple.intelligence", accessibilityDescription: nil) == nil
              ? "sparkles" : "apple.intelligence")
    }

    private var popover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("On-device · Apple silicon").font(.headline)
            Text(verbatim: state.intelligence.policy.useAppleIntelligence ? reason : loc("Off"))
                .font(.caption).foregroundStyle(.secondary)
            pipelineRow(.visionOCR, name: loc("Text recognition"), compute: loc("Vision · Neural Engine"), icon: "text.viewfinder")
            pipelineRow(.mrzParse, name: loc("MRZ check"), compute: loc("CPU"), icon: "checkmark.shield")
            pipelineRow(.modelClassify, name: loc("Document type"),
                        compute: loc("Foundation Models · on-device"), icon: "sparkles")
            Divider()
            Text("Processed on this Mac. Nothing leaves the device.").font(.caption)
            SettingsLink { Text("Intelligence Settings…") }
                .simultaneousGesture(TapGesture().onEnded { IntelligenceSettingsNavigation.shared.selectIntelligence = true })
        }
        .padding(18)
        .frame(width: 390)
    }

    private func pipelineRow(_ step: RecognitionTrace.Step, name: String, compute: String, icon: String) -> some View {
        let entry = activity.trace[step]
        let duration = entry.duration.components
        let milliseconds = Double(duration.seconds) * 1_000 + Double(duration.attoseconds) / 1e15
        let label = switch entry.state {
        case .skipped: loc("Skipped")
        case .running: loc("Running")
        case .done: loc("Done")
        case .failed: loc("Failed")
        }
        return HStack {
            Image(systemName: icon).frame(width: 22)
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

/// A decorative gradient, animated only when motion is allowed.
@MainActor
struct IntelligenceGlow: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let active: Bool
    let cornerRadius: CGFloat
    var staticUnderReduceMotion = false
    private let colors: [Color] = [.cyan, .blue, .purple, .pink, .orange, .cyan]

    func body(content: Content) -> some View {
        content.overlay {
            if active && (!reduceMotion || staticUnderReduceMotion) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                    let angle = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) * 60
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(AngularGradient(colors: colors, center: .center, angle: .degrees(angle)), lineWidth: 2)
                        .shadow(color: .purple.opacity(0.25), radius: 4)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}
