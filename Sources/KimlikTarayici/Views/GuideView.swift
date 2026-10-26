import KimlikCore
import SwiftUI

struct GuideView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var hasKeyboardFocus: Bool
    @State private var navigation = GuideNavigation()

    private let titles: [String.LocalizationValue] = ["Welcome to Beam Scan", "Four scanning modes", "Apple Intelligence", "Tips"]
    #if os(macOS)
    private let descriptions: [String.LocalizationValue] = [
        """
        Beam Scan finds scanners on your local network. When macOS asks for Local Network permission, \
        allow access to connect to your scanner.
        """,
        "Scan both sides of ID cards. Scan photos at 1200 dpi. For documents, use the feeder to create a multi-page PDF.",
        "Apple Intelligence reads ID and MRZ information and suggests file names on this Mac. Nothing leaves your device.",
        "Drag and drop files. Delete with Delete and undo with ⌘Z. Use the Share button. Open Help with ⌘?."
    ]
    #else
    private let descriptions: [String.LocalizationValue] = [
        """
        Beam Scan finds scanners on your local network. When iPhone asks for Local Network permission, \
        allow access to connect to your scanner.
        """,
        "Scan both sides of ID cards. Scan photos at 1200 dpi. For documents, use the feeder to create a multi-page PDF.",
        "Apple Intelligence reads ID and MRZ information and suggests file names on this iPhone. Nothing leaves your device.",
        "Swipe across the middle of the screen to change the type. Use the Share button to send the PDF."
    ]
    #endif
    private let symbols = ["scanner", "rectangle.stack", "apple.intelligence", "lightbulb"]

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: symbols[navigation.page])
                .font(.system(size: 56))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(verbatim: loc(titles[navigation.page]))
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: loc(descriptions[navigation.page]))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(0..<GuideNavigation.pageCount, id: \.self) { page in
                    Circle()
                        .fill(page == navigation.page ? Theme.accent : Theme.textSecondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: loc("Page") + " \(navigation.page + 1)/\(GuideNavigation.pageCount)"))
            HStack {
                Button("Previous") { changePage(forward: false) }
                    .buttonStyle(.glass)
                    .disabled(navigation.page == 0)
                Spacer()
                Button(action: advance) {
                    Text(verbatim: navigation.isLastPage ? loc("Finish") : loc("Next"))
                }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.primaryGlass)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .modifier(GuideFrame())
        .foregroundStyle(Theme.textPrimary)
        .background(Theme.background)
        .focusable()
        .focused($hasKeyboardFocus)
        .focusEffectDisabled()
        .onAppear { hasKeyboardFocus = true }
        .onKeyPress(.leftArrow) { changePage(forward: false); return .handled }
        .onKeyPress(.rightArrow) { changePage(forward: true); return .handled }
        .closesOnEscape { dismiss() }
    }

    private func advance() {
        if navigation.isLastPage { dismiss() } else { changePage(forward: true) }
    }

    private func changePage(forward: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            if forward { navigation.next() } else { navigation.back() }
        }
    }
}

/// A fixed sheet on the Mac; the whole screen on iPhone, where a 560 pt sheet would be cut off.
private struct GuideFrame: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.padding(36).frame(width: 560, height: 420)
        #else
        content.padding(GlassMetrics.margin).frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }
}
