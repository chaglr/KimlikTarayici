import Observation

/// Which side panel is open. The controls that open it and the window that draws it both read this.
@MainActor
@Observable
final class GlassPanels {
    /// Only one column is open at a time, so the pane keeps its width.
    var showsScanner = false { didSet { if showsScanner { showsIntelligence = false } } }
    var showsIntelligence = false { didSet { if showsIntelligence { showsScanner = false } } }

    var isOpen: Bool { showsScanner || showsIntelligence }
}
