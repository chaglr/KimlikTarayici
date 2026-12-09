import Observation
import SwiftUI

/// Which side panel is open. The controls that open it and the window that draws it both read this.
@MainActor
@Observable
final class GlassPanels {
    /// Only one column is open at a time, so the pane keeps its width.
    var showsScanner = false { didSet { if showsScanner { showsIntelligence = false } } }
    var showsIntelligence = false { didSet { if showsIntelligence { showsScanner = false } } }

    var isOpen: Bool { showsScanner || showsIntelligence }
    /// A card is shown on its own: a sideways swipe over the pane then must not change the type of scan.
    var showsCardFocus = false
}

/// What a side column is, pinned above its scrolling form: the system's scroll edge keeps it readable on clear glass.
struct GlassPanelTitle: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content.pinnedOnTop {
            Text(verbatim: title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, GlassMetrics.formInset)
                .padding(.top, GlassMetrics.unit * 2)
        }
    }
}

extension View {
    /// A bar above a side column's form. On iPhone the column is a sheet, where `safeAreaBar`'s scroll edge ran
    /// UIKit into an observation feedback loop and the sheet stayed empty; a plain inset does not.
    @ViewBuilder
    func pinnedOnTop(@ViewBuilder _ bar: () -> some View) -> some View {
        #if os(macOS)
        safeAreaBar(edge: .top, content: bar)
        #else
        safeAreaInset(edge: .top, spacing: 0, content: bar)
        #endif
    }
}
