import KimlikCore
import SwiftUI

/// Photos in the shared frame: the same pane, buttons and information row as ID Cards. The photos go on the glass, a
/// quick preview finds them, each is scanned on its own, and they are saved as files.
struct GlassPhotosFlow: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @State private var showsOutput = false

    private var photos: PhotosController { state.photos }
    /// A photo is about 3:2.
    private static let ratio: CGFloat = 1.5

    var body: some View {
        let step = GlassStep.collection(state, isEmpty: photos.photos.isEmpty)
        GlassScaffold {
            pane(step)
        } buttons: {
            buttons(step)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: step)
        .sheet(isPresented: $showsOutput) { GlassOutputSheet() }
        .outputSheetCommand(canSave: photos.canSave, canPrint: false) { showsOutput = true }
    }

    private func pane(_ step: GlassStep) -> some View {
        ZStack {
            switch step {
            case .finding: GlassFindingPane().transition(.blurReplace)
            case .scanning: GlassScanPreviewPane { loc("\($0) photos found.") }.transition(.blurReplace)
            case .done:
                GlassTileGrid(
                    images: photos.photos.map(\.thumbnail), ratio: Self.ratio, label: { number, _ in loc("Photo \(number)") },
                    ids: photos.photos.map(\.id), selection: Bindable(photos).selectedID,
                    actions: { tileActions(photos.photos[$0].id) }
                )
                .transition(.blurReplace)
            default: GlassHintPane(mode: .photos, text: PhotosController.instruction).transition(.blurReplace)
            }
        }
    }

    @ViewBuilder
    private func buttons(_ step: GlassStep) -> some View {
        switch step {
        case .finding, .scanning:
            GlassCancelButton()
        case .done:
            GlassStepSplitButton(title: loc("Scan Photos"), isPrimary: false, isEnabled: photos.canScan, scan: scan)
            GlassStepButton(title: loc("Save Photos…"), isPrimary: true, isEnabled: photos.canSave) { showsOutput = true }
        default:
            GlassStepSplitButton(title: loc("Scan Photos"), isEnabled: photos.canScan, scan: scan)
        }
    }

    /// The classic grid's Rotate and Remove; the delete goes through the window's undoable path.
    @ViewBuilder
    private func tileActions(_ id: ScannedPhoto.ID) -> some View {
        Group {
            Button(loc("Rotate 90°"), systemImage: "rotate.right") { Task { await photos.rotate(id) } }
            Button(loc("Delete"), systemImage: "trash", role: .destructive) {
                photos.selectedID = id
                state.deleteSelection(undoManager: undoManager)
            }
        }
        .disabled(state.scanner.isScanning)
    }

    private func scan() { Task { await photos.scanPhotos() } }
}
