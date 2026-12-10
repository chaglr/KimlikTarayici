import BeamScanCore
import SwiftUI

/// The first-run guide as one page, the way Apple's own apps say what is new: a title, a few rows of a symbol, a name
/// and a sentence, and one Continue button.
struct GuideView: View {
    @Environment(\.dismiss) private var dismiss
    /// Escape reaches `closesOnEscape` only through a focused view.
    @FocusState private var hasKeyboardFocus: Bool

    private struct Row: Identifiable {
        let symbol: String
        let title: String
        let text: String
        var id: String { symbol }
    }

    private var rows: [Row] {
        #if os(macOS)
        let network = loc("""
            Beam Scan finds scanners on your local network. When macOS asks for Local Network permission, \
            allow access to connect to your scanner.
            """)
        let intelligence = loc("""
            Apple Intelligence reads ID and MRZ information and suggests file names on this Mac. \
            Nothing leaves your device.
            """)
        let tips = loc("Drag and drop files. Delete with Delete and undo with ⌘Z. Use the Share button. Open Help with ⌘?.")
        #else
        let network = loc("""
            Beam Scan finds scanners on your local network. When iPhone asks for Local Network permission, \
            allow access to connect to your scanner.
            """)
        let intelligence = loc("""
            Apple Intelligence reads ID and MRZ information and suggests file names on this iPhone. \
            Nothing leaves your device.
            """)
        let tips = loc("Swipe across the middle of the screen to change the type. Use the Share button to send the PDF.")
        #endif
        return [
            Row(symbol: "scanner", title: loc("Scanners on Your Network"), text: network),
            Row(
                symbol: "person.text.rectangle", title: loc("ID Cards, Photos and Documents"),
                text: loc("""
                    Scan both sides of ID cards. Scan photos at the scanner's highest resolution. \
                    For documents, use the feeder to create a multi-page PDF.
                    """)
            ),
            Row(symbol: "apple.intelligence", title: loc("Apple Intelligence"), text: intelligence),
            Row(symbol: "lightbulb", title: loc("Tips"), text: tips)
        ]
    }

    var body: some View {
        VStack(spacing: GlassMetrics.margin) {
            GuideScroll {
                VStack(alignment: .leading, spacing: GlassMetrics.margin) {
                    Text(verbatim: loc("Welcome to Beam Scan"))
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, GlassMetrics.unit)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(rows) { row in
                        HStack(alignment: .top, spacing: GlassMetrics.unit * 2) {
                            Image(systemName: row.symbol)
                                .font(.title)
                                .foregroundStyle(.tint)
                                .frame(width: GlassMetrics.unit * 6)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: GlassMetrics.unit / 2) {
                                Text(verbatim: row.title).font(.headline)
                                Text(verbatim: row.text).foregroundStyle(.secondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Button { dismiss() } label: {
                Text(verbatim: loc("Continue")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .modifier(GuideFrame())
        .background(Theme.background)
        .focusable()
        .focused($hasKeyboardFocus)
        .focusEffectDisabled()
        .onAppear { hasKeyboardFocus = true }
        .closesOnEscape { dismiss() }
    }
}

/// The Mac sheet is as tall as its rows; on the iPhone the rows scroll for large text and Continue stays at the
/// bottom, within the thumb's reach.
private struct GuideScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(macOS)
        content
        #else
        ScrollView { content }.scrollBounceBehavior(.basedOnSize)
        #endif
    }
}

/// A sheet of its content's height on the Mac; the whole screen on iPhone, where a 520 pt sheet would be cut off.
private struct GuideFrame: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.padding(GlassMetrics.margin * 1.5).frame(width: 520)
        #else
        content.padding(GlassMetrics.margin).frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }
}
