#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import FoundationModels
import KimlikCore
import SwiftUI

struct IntelligenceSettingsTab: View {
    var body: some View {
        Form {
            Section {
                Text(availability)
                if SystemLanguageModel.default.availability == .unavailable(.appleIntelligenceNotEnabled) {
                    Button("Open System Settings") {
                        let address = "x-apple.systempreferences:com.apple.ExtensionsPreferences"
                            + "?extensionPointIdentifier=com.apple.ml-extension"
                        if let url = URL(string: address) {
                            #if canImport(AppKit)
                            NSWorkspace.shared.open(url)
                            #else
                            UIApplication.shared.open(url)
                            #endif
                        }
                    }
                }
            }
            Section {
                IntelligenceOptionRows()
            } footer: {
                Text("Everything stays on this Mac. Recognized text is never saved.")
            }
        }
        .formStyle(.grouped)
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

/// The five switches of what Apple Intelligence may do, each with its explanation in the same row. In a form section.
struct IntelligenceOptionRows: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var settings = state.intelligence
        option(
            "Recognize documents",
            loc("Recognizes document types and checks paired sides using on-device OCR and rules."),
            $settings.recognizeDocuments
        )
        option(
            "Use Apple Intelligence",
            loc("Names the type of every card with the on-device model, in the card's own words."),
            $settings.useAppleIntelligence
        )
        .disabled(!settings.recognizeDocuments)
        option(
            "Suggest file names",
            loc("Suggests names from the recognized type using on-device rules."),
            $settings.suggestFileNames
        )
        option(
            "Warn about expired documents",
            loc("Checks the MRZ expiry date using on-device rules."),
            $settings.warnExpired
        )
    }

    /// A toggle with its explanation in the same row, so the caption stays with its switch.
    private func option(_ title: LocalizedStringKey, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}
