import BeamScanCore
import SwiftUI

/// Photos in the shared frame: the same pane, buttons and information row as ID Cards. The photos go on the glass, a
/// quick preview finds them, each is scanned on its own, and they are saved as files.
struct GlassPhotosFlow: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @State private var showsOutput = false
    /// The photo whose crop is being placed.
    @State private var croppingID: ScannedPhoto.ID?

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
        .sheet(isPresented: Binding(get: { croppingID != nil }, set: { if !$0 { croppingID = nil } })) {
            if let id = croppingID, let photo = photos.photos.first(where: { $0.id == id }) {
                CornerCropSheet(image: photo.source, corners: photo.corners) { corners in
                    Task { await photos.crop(id, corners: corners, undoManager: undoManager) }
                }
            }
        }
        .outputSheetCommand(canSave: photos.canSave, canPrint: false) { showsOutput = true }
    }

    private func pane(_ step: GlassStep) -> some View {
        ZStack {
            switch step {
            case .finding: GlassFindingPane().transition(.opacity)
            case .scanning:
                GlassScanPreviewPane(preview: state.scanner.glassPreview) { loc("\($0) photos found.") }.transition(.opacity)
            case .done:
                GlassTileGrid(
                    images: photos.photos.map(\.thumbnail), ratio: Self.ratio, label: { number, _ in loc("Photo \(number)") },
                    ids: photos.photos.map(\.id), selection: Bindable(photos).selectedID,
                    actions: tileActions
                )
                .transition(.opacity)
            default:
                GlassHintPane(mode: .photos, title: loc("Place the photos face down on the glass"), text: GlassHintPane.spacing)
                    .transition(.opacity)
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
            GlassStepButton(title: loc("Save Photos…"), isPrimary: true, isEnabled: photos.canSave) {
                showsOutput = true
            }
        default:
            GlassStepSplitButton(title: loc("Scan Photos"), isEnabled: photos.canScan, scan: scan)
        }
    }

    /// Rotate, reorder and delete, all undoable through the window's undo manager.
    @ViewBuilder
    private func tileActions(_ index: Int) -> some View {
        // The menu can be built after the list shrank (Delete, Clear All), with a stale index.
        if photos.photos.indices.contains(index) {
            let id = photos.photos[index].id
            Group {
                Button(loc("Rotate 90°"), systemImage: "rotate.right") { Task { await photos.rotate(id, undoManager: undoManager) } }
                Button(loc("Crop…"), systemImage: "crop") { croppingID = id }
                Button(loc("Move Photo Earlier"), systemImage: "arrow.left") { photos.move(id, by: -1, undoManager: undoManager) }
                    .disabled(index == 0)
                Button(loc("Move Photo Later"), systemImage: "arrow.right") { photos.move(id, by: 1, undoManager: undoManager) }
                    .disabled(index == photos.photos.count - 1)
                Divider()
                Button(loc("Delete"), systemImage: "trash", role: .destructive) {
                    photos.selectedID = id
                    state.deleteSelection(undoManager: undoManager)
                }
            }
            .disabled(state.scanner.isScanning)
        }
    }

    private func scan() { Task { await photos.scanPhotos() } }
}
