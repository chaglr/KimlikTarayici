import AppKit
import FoundationModels
import KimlikCore
import SwiftUI

struct IntelligenceSettingsTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var settings = state.intelligence
        Form {
            Section {
                Text(availability)
                if SystemLanguageModel.default.availability == .unavailable(.appleIntelligenceNotEnabled) {
                    Button("Open System Settings") {
                        let address = "x-apple.systempreferences:com.apple.ExtensionsPreferences"
                            + "?extensionPointIdentifier=com.apple.ml-extension"
                        if let url = URL(string: address) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
            Section {
                Toggle("Recognize documents", isOn: $settings.recognizeDocuments)
                caption(loc("Recognizes document types and checks paired sides using on-device OCR and rules."))
                Toggle("Use Apple Intelligence", isOn: $settings.useAppleIntelligence)
                    .disabled(!settings.recognizeDocuments)
                caption(loc("Uses the on-device model only when document rules cannot identify the type."))
                Toggle("Suggest file names", isOn: $settings.suggestFileNames)
                caption(loc("Suggests names from the recognized type using on-device rules."))
                Toggle("Select templates automatically", isOn: $settings.autoSelectTemplate)
                caption(loc("Sets a matching template using on-device rules until you choose one yourself."))
                Toggle("Warn about expired documents", isOn: $settings.warnExpired)
                caption(loc("Checks the MRZ expiry date using on-device rules."))
            }
            Text("Everything stays on this Mac. Recognized text is never saved.")
                .font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .formStyle(.grouped)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(Theme.textSecondary)
    }

    private var availability: String {
        switch SystemLanguageModel.default.availability {
        case .available: loc("Apple Intelligence is ready")
        case .unavailable(.appleIntelligenceNotEnabled): loc("Apple Intelligence is turned off in System Settings")
        case .unavailable(.deviceNotEligible): loc("Apple Intelligence is not available on this Mac")
        case .unavailable(.modelNotReady): loc("Apple Intelligence model is still downloading")
        @unknown default: loc("Apple Intelligence is not available on this Mac")
        }
    }
}
