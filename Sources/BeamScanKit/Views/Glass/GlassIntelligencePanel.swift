import FoundationModels
import BeamScanCore
import SwiftUI

/// Apple Intelligence in a floating glass column on the right, the mirror of the scanner column: whether it is ready,
/// what the on-device pipeline is doing and has done, what it recognised on the cards, and its options folded away.
/// Every value is the live one (`IntelligenceActivity`, the batch's recognitions); nothing here is decoration.
struct GlassIntelligencePanel: View {
    @Environment(AppState.self) private var state
    @Environment(GlassPanels.self) private var panels
    private let activity = IntelligenceActivity.shared

    private var availability: SystemLanguageModel.Availability { SystemLanguageModel.default.availability }

    /// "Ready" alone, as the scanner column's header says it: the title above already names Apple Intelligence.
    private var reason: String {
        if case .available = availability { return loc("Ready") }
        return PlatformText.intelligenceReason(availability)
    }

    /// Green ready, orange while the model is still being prepared, red when it cannot run here, grey when turned off.
    private var statusColor: Color {
        guard state.intelligence.policy.useAppleIntelligence else { return .secondary }
        switch availability {
        case .available: return .green
        case .unavailable(.modelNotReady): return .orange
        case .unavailable: return .red
        }
    }

    var body: some View {
        Form {
            // Engines and timings stay in Settings > Intelligence; here only what was done and found.
            Section {
                IntelligencePipelineRow(step: .visionOCR, name: loc("Text recognition"), compute: "",
                                        icon: "text.viewfinder", showsDetails: false)
                IntelligencePipelineRow(step: .mrzParse, name: loc("MRZ check"), compute: "", icon: "checkmark.shield",
                                        showsDetails: false)
                IntelligencePipelineRow(step: .modelClassify, name: loc("Document type"), compute: "", icon: "sparkles",
                                        showsDetails: false)
            }
            cards
            Section {
                DisclosureGroup("Settings") { IntelligenceOptionRows() }
            } footer: {
                Text(verbatim: PlatformText.processedOnDevice)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            header.padding(.horizontal, GlassMetrics.formInset).padding(.top, GlassMetrics.unit * 2)
        }
        .closesOnEscape { panels.showsIntelligence = false }
        .takesKeysOnAppear()
    }

    /// The model's symbol, the state it is in and why.
    private var header: some View {
        HStack(spacing: GlassMetrics.unit * 1.5) {
            Image(systemName: "apple.intelligence").resizable().scaledToFit()
                .foregroundStyle(
                    AngularGradient(colors: [.orange, .pink, .purple, .blue, .cyan, .orange], center: .center)
                )
                .frame(width: GlassMetrics.headerSymbolWidth, height: GlassMetrics.symbolHeight)
            VStack(alignment: .leading, spacing: 2) {
                Text("Apple Intelligence").font(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
                Label {
                    Text(verbatim: state.intelligence.policy.useAppleIntelligence ? reason : loc("Off"))
                } icon: {
                    Image(systemName: "circle.fill").imageScale(.small).foregroundStyle(statusColor)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            // The row above already says the state in words, so only work in progress gets its own mark.
            if activity.isWorking { ProgressView().controlSize(.small).accessibilityLabel(Text(verbatim: loc("Working"))) }
        }
    }

    /// What was recognised on the cards of this batch: the type, the country and whether it has expired.
    @ViewBuilder
    private var cards: some View {
        let recognised = state.batch.session.items.enumerated().filter { $0.element.cardInfo != nil }
        if !recognised.isEmpty {
            Section {
                ForEach(recognised, id: \.element.id) { index, item in
                    if let info = item.cardInfo {
                        LabeledContent {
                            VStack(alignment: .trailing, spacing: 2) {
                                if let type = info.documentType { Text(verbatim: type) }
                                if let expiry = info.expiry {
                                    Label {
                                        Text(expiry, format: .dateTime.year().month())
                                    } icon: {
                                        if DocumentExpiry.isExpired(expiry) { Image(systemName: "exclamationmark.triangle") }
                                    }
                                    .font(.footnote)
                                    .foregroundStyle(DocumentExpiry.isExpired(expiry) ? .orange : .secondary)
                                    // The triangle and colour alone do not reach VoiceOver.
                                    .accessibilityValue(DocumentExpiry.isExpired(expiry) ? Text("Expired") : Text(verbatim: ""))
                                }
                            }
                        } label: {
                            Text(loc("Card \(index + 1)"))
                        }
                    }
                }
            }
        }
    }
}
