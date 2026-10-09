import KimlikCore
import SwiftUI

/// Photos mode: the instruction, a grid of the scanned photos (each can be turned or removed), the file
/// format and "Save Photos…".
struct PhotosWorkspace: View {
    @Environment(AppState.self) private var state

    @FocusState private var hasFocus: Bool
    @Environment(\.undoManager) private var undoManager

    private var photos: PhotosController { state.photos }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ZStack {
                PhotoGrid(photos: photos.photos, selection: Bindable(photos).selectedID, isScanning: state.scanner.isScanning) { id in
                    Task { await photos.rotate(id) }
                } onRemove: { id in
                    photos.selectedID = id
                    state.deleteSelection(undoManager: undoManager)
                }
                if state.scanner.isScanning {
                    ScanProgressOverlay(
                        phase: state.scanner.phase, progress: state.scanner.progress, detail: state.scanner.itemLabel
                    ) { state.scanner.cancel() }
                    .transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 16))
            .background(Theme.surface, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                state.scanner.isScanning ? Theme.accent : Theme.separator, lineWidth: 1
            ))
            .frame(maxHeight: .infinity)
            if let warning = state.board.warning {
                WarningBanner(text: warning) { state.board.warning = nil }
            }
            actions
            StatusLine(text: state.board.status)
        }
        .focusable()
        .focused($hasFocus)
        .simultaneousGesture(TapGesture().onEnded { hasFocus = true })
        .onDeleteCommand { state.deleteSelection(undoManager: undoManager) }
        .onKeyPress(.deleteForward) {
            guard state.canDeleteSelection else { return .ignored }
            state.deleteSelection(undoManager: undoManager)
            return .handled
        }
        .padding(14)
        .animation(.easeInOut(duration: 0.3), value: state.scanner.isScanning)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Photos").font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(PhotosController.instruction)
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if !photos.photos.isEmpty {
                Text(verbatim: loc("Photos: \(photos.photos.count)"))
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.accentFill, in: .capsule)
            }
        }
        .padding(.horizontal, 4)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Picker("File format", selection: Bindable(photos).format) {
                ForEach(PhotoFormat.allCases) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .help("JPEG files are smaller; TIFF keeps every detail without compression loss")
            Button(photos.savedFolder == nil ? loc("Save Photos…") : loc("Save Again…"), systemImage: "folder") {
                photos.requestSave()
            }
            .buttonStyle(.glassProminent)
            .disabled(!photos.canSave)
            Spacer(minLength: 8)
        }
        .disabled(state.scanner.isScanning)
    }
}

/// The scanned photos as thumbnails, each with Rotate and Remove; a dashed placeholder before the first scan.
private struct PhotoGrid: View {
    let photos: [ScannedPhoto]
    @Binding var selection: UUID?
    let isScanning: Bool
    let onRotate: (ScannedPhoto.ID) -> Void
    let onRemove: (ScannedPhoto.ID) -> Void

    private let columns = [GridItem(.adaptive(minimum: 180, maximum: 280), spacing: 14)]

    var body: some View {
        if photos.isEmpty {
            ContentUnavailableView {
                Label("No photos yet", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("Place the photos face down on the glass, at least 1 cm apart and 3–5 mm in from the edges.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        tile(photo, number: index + 1)
                    }
                }
                .padding(14)
            }
            .scrollIndicators(.automatic)
        }
    }

    private func tile(_ photo: ScannedPhoto, number: Int) -> some View {
        let size = photo.image.sizeInMillimeters
        let caption = loc("Photo \(number)") + " · "
            + loc("\(Int(size.width.rounded())) × \(Int(size.height.rounded())) mm")
        return VStack(spacing: 6) {
            Image(photo.thumbnail, scale: 1, label: Text(verbatim: caption))
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, minHeight: 140, maxHeight: 200)
            HStack(spacing: 6) {
                Text(verbatim: caption)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button("Rotate 90°", systemImage: "rotate.right") { onRotate(photo.id) }
                    .labelStyle(.iconOnly)
                    .help("Turn this photo a quarter turn clockwise")
                Button("Remove", systemImage: "trash") { onRemove(photo.id) }
                    .labelStyle(.iconOnly)
                    .help("Remove this photo; it will not be saved")
            }
            .buttonStyle(.borderless)
            .disabled(isScanning)
        }
        .contentShape(.rect)
        .onTapGesture { selection = photo.id }
        .padding(8)
        .background(Theme.background, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selection == photo.id ? Theme.accent : Theme.separator, lineWidth: 2))
        .accessibilityAddTraits(selection == photo.id ? .isSelected : [])
        .accessibilityElement(children: .contain)
    }
}
