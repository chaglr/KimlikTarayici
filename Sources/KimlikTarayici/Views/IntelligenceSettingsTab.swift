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
                Text(verbatim: PlatformText.intelligenceReason(SystemLanguageModel.default.availability))
                if SystemLanguageModel.default.availability == .unavailable(.appleIntelligenceNotEnabled) {
                    Button(PlatformText.openSettings) {
                        #if canImport(AppKit)
                        let address = "x-apple.systempreferences:com.apple.ExtensionsPreferences"
                            + "?extensionPointIdentifier=com.apple.ml-extension"
                        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
                        #else
                        // iOS opens only the app's own page; Apple Intelligence is one level up from there.
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        #endif
                    }
                }
            }
            Section {
                IntelligenceOptionRows()
            } footer: {
                Text(verbatim: PlatformText.staysOnDevice)
            }
        }
        .formStyle(.grouped)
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
