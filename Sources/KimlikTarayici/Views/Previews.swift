import KimlikCore
import SwiftUI

// Xcode previews of the main screens in light and dark appearance. They compose the window's parts without
// `ContentView`'s start-up tasks, so a preview never browses the network or contacts a scanner.

/// The main window layout (sidebar, top bar, workspace, inspector) for previews.
private struct MainScreenPreview: View {
    let mode: ScanMode
    @State private var state = AppState()
    @State private var showsInspector = true
    @State private var showsCardList = true

    var body: some View {
        HStack(spacing: 0) {
            CardRail()
            VStack(spacing: 0) {
                TopBar(showsInspector: $showsInspector, showsCardList: $showsCardList)
                if state.scanMode == .multi { BatchWorkspace() } else { ScanWorkspace() }
            }
            OutputInspector()
        }
        .tint(Theme.accent)
        .background(Theme.background)
        .frame(width: 1100, height: 660)
        .environment(state)
        .onAppear { state.scanMode = mode }
    }
}

#Preview("Single – Light") {
    MainScreenPreview(mode: .single).preferredColorScheme(.light)
}

#Preview("Single – Dark") {
    MainScreenPreview(mode: .single).preferredColorScheme(.dark)
}

#Preview("Batch – Light") {
    MainScreenPreview(mode: .multi).preferredColorScheme(.light)
}

#Preview("Batch – Dark") {
    MainScreenPreview(mode: .multi).preferredColorScheme(.dark)
}

#Preview("Scan Progress") {
    HStack(spacing: 16) {
        ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
            ZStack {
                Theme.surface
                CardOutlineIllustration().padding(30)
                ScanProgressOverlay(phase: .scanning, progress: 0.62) {}
            }
            .aspectRatio(1.5, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 16))
            .frame(width: 360)
            .environment(\.colorScheme, scheme)
        }
    }
    .padding()
}
