import FoundationModels
import KimlikCore
import SwiftUI

/// Apple Intelligence in a floating glass column on the right, the mirror of the scanner column: whether it is ready,
/// what the on-device pipeline is doing and has done, what it recognised on the cards, and its options folded away.
/// Every value is the live one (`IntelligenceActivity`, the batch's recognitions); nothing here is decoration.
struct GlassIntelligencePanel: View {
    @Environment(AppState.self) private var state
    @Environment(GlassPanels.self) private var panels
    private let activity = IntelligenceActivity.shared

    private var availability: SystemLanguageModel.Availability { SystemLanguageModel.default.availability }

    private var status: String {
        if activity.isWorking { return loc("Working") }
        if !state.intelligence.policy.useAppleIntelligence { return loc("Off") }
        if case .available = availability { return loc("Ready") }
        return loc("Unavailable")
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
        Form {
            Section { header }
            Section {
                IntelligencePipelineRow(step: .visionOCR, name: loc("Text recognition"),
                                        compute: loc("Vision · Neural Engine"), icon: "text.viewfinder")
                IntelligencePipelineRow(step: .mrzParse, name: loc("MRZ check"), compute: loc("CPU"), icon: "checkmark.shield")
                IntelligencePipelineRow(step: .modelClassify, name: loc("Document type"),
                                        compute: loc("Foundation Models · on-device"), icon: "sparkles")
            }
            cards
            Section {
                DisclosureGroup("Settings") { IntelligenceOptionRows() }
            } footer: {
                Text("Processed on this Mac. Nothing leaves the device.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .modifier(GlassPanelTitle(title: "Apple Intelligence"))
        .frame(width: GlassScannerPanel.width)
        .closesOnEscape { panels.showsIntelligence = false }
        .takesKeysOnAppear()
    }

    /// The model's symbol, the state it is in and why.
    private var header: some View {
        HStack(spacing: GlassMetrics.unit * 1.5) {
            Image(systemName: "apple.intelligence").font(.title2).foregroundStyle(
                AngularGradient(colors: [.orange, .pink, .purple, .blue, .cyan, .orange], center: .center)
            )
            // The pinned title above names the column; the row says how it is doing.
            Text(verbatim: state.intelligence.policy.useAppleIntelligence ? reason : loc("Off"))
                .font(.callout).foregroundStyle(.secondary).lineLimit(2)
            Spacer(minLength: 0)
            if activity.isWorking { ProgressView().controlSize(.small) } else {
                Text(verbatim: status).font(.footnote).foregroundStyle(.secondary)
            }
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
