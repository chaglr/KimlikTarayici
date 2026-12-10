import BeamScanCore
import SwiftUI

/// Text field for the scanner's IP address; the address is used once committed (Return or leaving the
/// field), not on every keystroke.
struct ManualAddressField: View {
    let connection: ScannerConnection
    var onCommit: () -> Void = {}
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("IP address", text: $text, prompt: Text(verbatim: "192.168.1.20"))
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .onAppear { text = connection.manualAddress }
            .onSubmit(commit)
            .onChange(of: isFocused) { _, focused in if !focused { connection.commitManualAddress(text) } }
            .onDisappear { connection.commitManualAddress(text) }
    }

    private func commit() {
        connection.commitManualAddress(text)
        onCommit()
    }
}
