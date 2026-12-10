import BeamScanCore
import SwiftUI

/// The toolbar's type wheel reads the live mode, including changes from commands and imports.
struct GlassTypeSwitch: View {
    @Environment(AppState.self) private var state

    var paneMidX: CGFloat?

    private let modes = ScanMode.pickerModes
    private var selected: ScanMode { state.scanMode.usesCards ? .single : state.scanMode }

    #if os(iOS)
    private static let cell: CGFloat = 48
    private static let height: CGFloat = 44
    private static let symbolHeight = GlassMetrics.symbolHeight
    private static let narrowSymbolBoost: CGFloat = 0
    #else
    // Wide enough for the name under each symbol (owner, 2026-11-09: the three kinds were not named), as a Mac toolbar
    // shows icon and text.
    private static let cell: CGFloat = 96
    private static let height: CGFloat = 40
    private static let symbolHeight: CGFloat = 15
    /// The Documents symbol is narrow and upright, so at the same height it read smaller than the other two (review).
    private static let narrowSymbolBoost: CGFloat = 1
    #endif

    var body: some View {
        GlassWheel(values: modes, selection: Binding(get: { selected }, set: { select($0) }), cell: Self.cell, item: { mode in
            VStack(spacing: 1) {
                Image(systemName: mode.symbol).resizable().scaledToFit()
                    .frame(height: Self.symbolHeight + (mode == .documents ? Self.narrowSymbolBoost : 0))
                    // Laid out at the common height, so the larger symbol spills evenly and all names share a baseline.
                    .frame(height: Self.symbolHeight)
                #if os(macOS)
                Text(verbatim: mode.shortTitle).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                #endif
            }
            #if os(macOS)
            // The name's line keeps descender room below it, so the centred pair looked high in the lens (owner: the
            // symbol nearly touched its top); this evens the gap above the symbol and below the name's baseline.
            .offset(y: 2)
            #endif
            .help(mode.title)
        // Not tabbable: in the toolbar macOS kept handing it the window's first focus and its ring (owner: hide it);
        // the keyboard has Cmd-1/2/3, VoiceOver the slider below.
        }, lensMoves: true)
        .frame(width: Self.cell * 3, height: Self.height)
        .glassEffect(.regular, in: .capsule)
        #if os(iOS)
        .visualEffect { [paneMidX] content, geometry in
            content.offset(x: paneMidX.map { $0 - geometry.frame(in: .global).midX } ?? 0)
        }
        #endif
        // One element where the wheel is drawn. A hidden segmented picker laid its segments 30–43 pt off the symbols,
        // so a press on Photos chose Documents; a menu picker was named "chevron.popup". A slider is the system's
        // adjustable control: named "Type", its value the kind, swipe up/down steps it.
        .accessibilityRepresentation {
            Slider(value: Binding(
                get: { Double(modes.firstIndex(of: selected) ?? 0) },
                set: { select(Self.mode(after: .single, by: Int($0.rounded()))) }
            ), in: 0...Double(modes.count - 1), step: 1) {
                Text("Type")
            }
            .accessibilityLabel(Text("Type"))
            .accessibilityValue(Text(verbatim: selected.title))
        }
        .disabled(state.scanner.isScanning)
        .allowsHitTesting(!state.scanner.isScanning)
    }

    /// The kind `steps` along the wheel from `mode`, stopping at the ends.
    static func mode(after mode: ScanMode, by steps: Int) -> ScanMode {
        let modes = ScanMode.pickerModes
        let index = modes.firstIndex(of: mode.usesCards ? .single : mode) ?? 0
        return modes[min(max(index + steps, 0), modes.count - 1)]
    }

    private func select(_ mode: ScanMode) {
        // Accessibility actions are not stopped by `.disabled`; a scan in progress keeps its kind.
        guard !state.scanner.isScanning else { return }
        if mode != selected { state.scanMode = mode == .single ? .multi : mode }
    }
}

/// Both toolbar dials share their slots, lens, fading edges and user-only selection mechanics.
private struct GlassWheel<Value: Hashable, Item: View>: View {
    let values: [Value]
    @Binding var selection: Value
    let cell: CGFloat
    var picked: () -> Void = {}
    var moving: () -> Void = {}
    @ViewBuilder let item: (Value) -> Item
    /// Takes the keyboard when it appears, so the arrow keys step it on the Mac (the dpi wheel; the type wheel does not).
    var takesKeys = false
    /// The user is done: the centred value tapped again, Return or Escape, or the wheel lost the keyboard on the Mac.
    var confirmed: () -> Void = {}
    /// A click or tap (not a drag or scroll) settled a new value.
    var clicked: () -> Void = {}
    /// Reachable with Tab and the arrow keys on the Mac (the type wheel); see `GlassMacWheel.tabbable`.
    var tabbable = false
    /// On the Mac the values stay put and the lens slides (the type switch); see `GlassMacWheel.lensMoves`.
    var lensMoves = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var centred: Value?
    @State private var interaction = GlassWheelInteraction<Value>()

    var body: some View {
        #if os(macOS)
        GlassMacWheel(values: values, selection: $selection, cell: cell, picked: picked, moving: moving,
                      item: item, takesKeys: takesKeys, confirmed: confirmed, clicked: clicked, tabbable: tabbable,
                      lensMoves: lensMoves)
        #else
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(values, id: \.self) { value in
                            item(value)
                                .foregroundStyle(.secondary)
                                .opacity(value == centred ? 0 : 1)
                                .visualEffect { [cell, reduceMotion] content, geometry in
                                    let frame = geometry.frame(in: .scrollView(axis: .horizontal))
                                    let view = geometry.bounds(of: .scrollView(axis: .horizontal)) ?? frame
                                    let nearness = max(0, 1 - abs(frame.midX - view.midX) / cell)
                                    return content.scaleEffect(reduceMotion ? 1 : 1 + 0.2 * nearness)
                                }
                                .frame(width: cell, height: proxy.size.height)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if value == centred, interaction.tap == nil {
                                        interaction = .init()
                                        selection = value
                                        confirmed()
                                        return
                                    }
                                    interaction.tap = value
                                    interaction.moved = true
                                    moving()
                                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
                                        centred = value
                                        reader.scrollTo(value, anchor: .center)
                                    }
                                }
                                .id(value)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .contentMargins(.horizontal, max((proxy.size.width - cell) / 2, 0), for: .scrollContent)
                .scrollPosition(id: $centred, anchor: .center)
                .mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                           .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                )
                .onScrollPhaseChange { _, phase in
                    // Initial positioning can animate too; only a touch or an explicit tap may choose a value.
                    if phase == .tracking || phase == .interacting {
                        interaction.tap = nil
                        interaction.moved = true
                        moving()
                    }
                    if phase == .idle { commit() }
                }
                .onChange(of: selection, initial: true) { _, value in
                    guard value != centred else { return }
                    interaction = .init()
                    centred = value
                    reader.scrollTo(value, anchor: .center)
                }
                .onChange(of: values) { _, _ in
                    interaction = .init()
                    centred = selection
                    reader.scrollTo(selection, anchor: .center)
                }
                // Some programmatic scrolls never report a new phase; still finish their tap after the animation.
                .task(id: interaction.tap) {
                    guard interaction.tap != nil else { return }
                    if !reduceMotion {
                        do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                    }
                    commit()
                }
                .overlay {
                    Capsule().fill(.clear)
                        .frame(width: cell, height: proxy.size.height - GlassMetrics.unit)
                        .glassEffect(.clear, in: .capsule)
                        // Glass samples the capsule behind it; draw the chosen item sharply on its front surface.
                        .overlay {
                            if let centred {
                                item(centred).foregroundStyle(.primary).scaleEffect(reduceMotion ? 1 : 1.2)
                            }
                        }
                        .allowsHitTesting(false)
                }
            }
        }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: centred)
        #endif
        #endif
    }

    private func commit() {
        let tapped = interaction.tap != nil
        guard let value = interaction.settle(centred: centred, values: values) else { return }
        centred = value
        selection = value
        picked()
        if tapped { clicked() }
    }
}

/// A pending tap wins over a stale scroll position; a drag uses the position where it settled.
struct GlassWheelInteraction<Value: Hashable> {
    var tap: Value?
    var moved = false

    mutating func settle(centred: Value?, values: [Value]) -> Value? {
        guard moved, let value = tap ?? centred, values.contains(value) else { return nil }
        tap = nil
        moved = false
        return value
    }
}

/// The resolution as an emblem, its number in a rounded frame like the symbols beside it. A press turns the capsule
/// into the chooser, in place, so nothing opens off to one side.
struct GlassResolutionButton: View {
    @Environment(AppState.self) private var state
    let open: () -> Void

    var body: some View {
        Button(action: open) { GlassStepSplitButton.tapArea(GlassDPIEmblem(dpi: state.scanner.effectiveDPI)) }
            .disabled(state.scanner.isScanning)
            .help(Text(verbatim: "\(loc("Resolution")): \(state.scanner.effectiveDPI) dpi"))
            .accessibilityLabel(Text("Resolution"))
            .accessibilityValue(Text(verbatim: "\(state.scanner.effectiveDPI) dpi"))
    }
}

/// Every resolution the scanner offers on a wheel, like the system's camera dials: a glass lens fixed in the middle
/// of the capsule shows the choice, the emblems scroll left and right under a finger and snap into it, and a tap on
/// one brings it to the middle. The system's selection tick marks each step on the iPhone. Like the camera's dial it
/// stays open while it is used: every value it settles on applies at once, and it closes after `idle` without a touch,
/// or at once when the centred value is tapped again (Return, Escape or a click elsewhere on the Mac).
struct GlassResolutionChooser: View {
    @Environment(AppState.self) private var state
    @Binding var isOpen: Bool
    @State private var closing: Task<Void, Never>?

    /// How long the wheel waits, untouched, before it turns back into the capsule.
    private static let idle = Duration.seconds(3)
    /// After a click on a value: long enough to see it land in the lens, then the capsule comes back.
    private static let afterClick = Duration.milliseconds(600)

    var body: some View {
        let values = state.connection.resolutions
        GlassWheel(values: values, selection: Binding(
            get: { state.scanner.effectiveDPI }, set: { state.settings.dpi = $0 }
        ), cell: GlassMetrics.dpiEmblem.width * 2, picked: { closeSoon() }, moving: { closing?.cancel() }, item: { dpi in
            GlassDPIEmblem(dpi: dpi, framed: false)
        }, takesKeys: true, confirmed: { closeSoon(after: .zero) }, clicked: { closeSoon(after: Self.afterClick) })
        .accessibilityRepresentation {
            // The idle wait starts only for a pick made here: an `onChange` of the dpi also fired after every click on
            // the wheel and put its short close back to 3 s.
            Picker("Resolution", selection: Binding(get: { state.settings.dpi }, set: { state.settings.dpi = $0; closeSoon() })) {
                ForEach(values, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
            }
            .pickerStyle(.segmented)
        }
        // Opened and left alone, it also turns back after the same wait.
        .onAppear { closeSoon() }
        .onDisappear { closing?.cancel() }
    }

    private func closeSoon(after delay: Duration = Self.idle) {
        closing?.cancel()
        closing = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            isOpen = false
        }
    }
}

/// A resolution as an emblem: the number centred inside a rounded frame, drawn in the current colour. Proportional
/// digits, not fixed ones: a fixed-width "1" left a gap on its left, so "100" sat off centre in its frame. The frame
/// grows with the number, the same clear margin inside it on both sides: a fixed width squeezed "1200" and let the
/// digits touch the line.
struct GlassDPIEmblem: View {
    let dpi: Int
    /// False on the wheel: the number alone, same size and centre, so it still lands in the middle of the lens.
    var framed = true
    private static let line: CGFloat = 2

    var body: some View {
        // Centred on the digits' ink, not their advance: each digit has its own side bearings (a "6" less than a
        // "0"), which left 13 px on one side and 16 px on the other.
        let ink = Self.ink(of: "\(dpi)")
        Text(verbatim: "\(dpi)")
            .font(GlassMetrics.dpiEmblemFont)
            .lineLimit(1)
            .fixedSize()
            .offset(x: -ink.shift)
            .frame(width: Self.width(of: dpi), height: GlassMetrics.dpiEmblem.height)
            .overlay {
                RoundedRectangle(cornerRadius: GlassMetrics.dpiEmblem.height * 0.3, style: .continuous)
                    .strokeBorder(lineWidth: Self.line)
                    .opacity(framed ? 1 : 0)
            }
            .accessibilityHidden(true)
    }

    /// How wide the emblem of `dpi` is drawn.
    static func width(of dpi: Int) -> CGFloat {
        max(ink(of: "\(dpi)").width + 2 * (GlassMetrics.dpiEmblemInset + line), GlassMetrics.dpiEmblem.width)
    }

    /// The width of the ink of `text` in the emblem's font, and how far its centre lies right of the centre of the
    /// text's advance, from Core Text's glyph outlines.
    static func ink(of text: String) -> (width: CGFloat, shift: CGFloat) {
        let size = GlassMetrics.dpiEmblemFontSize
        #if os(macOS)
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        let font: CTFont = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        #else
        let base = UIFont.systemFont(ofSize: size, weight: .bold)
        let font: CTFont = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        #endif
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let glyphs = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let advance = CTLineGetBoundsWithOptions(line, [])
        return (glyphs.width, glyphs.midX - advance.midX)
    }
}
