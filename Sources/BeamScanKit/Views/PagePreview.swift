#if os(macOS)
import BeamScanCore
import SwiftUI

/// Preview of several pages: shows the current page with a small accent "1 / 2" pager and opens the zoom sheet
/// for that page. With a single page the pager is hidden.
///
/// The small page draws the sides' thumbnails; the zoom sheet draws the full scans.
///
/// Usage: `PageSetPreview(pages: plan.pages.indices.map { (plan.pages[$0], sidesPerPage[$0]) })`.
struct PageSetPreview: View {
    let pages: [(layout: PageLayout, sides: [SideImage])]

    @State private var index = 0
    @State private var showsSheet = false
    @State private var isHovering = false

    private var current: Int { min(index, max(pages.count - 1, 0)) }

    var body: some View {
        VStack(spacing: 8) {
            if pages.isEmpty || pages.allSatisfy({ $0.sides.isEmpty }) {
                EmptyPagePreview(hint: loc("Not scanned yet"))
                    .aspectRatio(PageLayout.a4.width / PageLayout.a4.height, contentMode: .fit)
                    .frame(maxWidth: 160)
            } else if let page = pages[safe: current] {
                Button { showsSheet = true } label: {
                    PageSheetContent(layout: page.layout, images: page.sides.map(\.thumbnail))
                        .aspectRatio(page.layout.page.width / page.layout.page.height, contentMode: .fit)
                        .overlay(alignment: .bottomTrailing) {
                            if isHovering {
                                Image(systemName: "magnifyingglass")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.accent)
                                    .padding(7)
                                    .themeGlass(in: .circle)
                                    .padding(6)
                                    .transition(.opacity)
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.15), value: isHovering)
                .help("Click to enlarge")
                .accessibilityLabel("Enlarge page preview")
                .accessibilityValue(loc("Page \(current + 1) of \(pages.count)") + ", " + loc("\(page.sides.count) cards"))
                .sheet(isPresented: $showsSheet) {
                    PageZoomSheet(layout: page.layout, images: page.sides.map(\.current.cgImage))
                }
            }
            if pages.count > 1 {
                pager
            }
        }
    }

    private var pager: some View {
        HStack(spacing: 6) {
            Button { index = max(current - 1, 0) } label: {
                Label("Previous page", systemImage: "chevron.left")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .disabled(current == 0)
            Text(verbatim: "\(current + 1) / \(pages.count)")
                .font(.callout.weight(.medium)).monospacedDigit()
                .foregroundStyle(Theme.accent)
                .accessibilityLabel(loc("Page \(current + 1) of \(pages.count)"))
            Button { index = min(current + 1, pages.count - 1) } label: {
                Label("Next page", systemImage: "chevron.right")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .disabled(current >= pages.count - 1)
        }
        .accessibilityElement(children: .contain)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// The paper with its card images; resolution independent, so it stays crisp at any size.
struct PageSheetContent: View {
    let layout: PageLayout?
    let images: [CGImage]

    var body: some View {
        ZStack {
            // The drop shadow belongs to the paper only; on the canvas it would outline every card.
            Rectangle()
                .fill(.white)
                .overlay(Rectangle().stroke(.gray.opacity(0.5)))
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            Canvas { context, size in
                guard let layout else { return }
                let scale = size.width / layout.page.width
                for (image, frame) in zip(images, layout.frames) {
                    let rect = CGRect(
                        x: frame.minX * scale, y: frame.minY * scale,
                        width: frame.width * scale, height: frame.height * scale
                    )
                    context.draw(Image(decorative: image, scale: 1).interpolation(.high), in: rect)
                }
            }
        }
    }
}

/// Large "A4 Preview" sheet on the window background with the same zoom/pan behaviour as the card previews.
struct PageZoomSheet: View {
    let layout: PageLayout?
    let images: [CGImage]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Preview").font(.headline)
                Spacer()
                Text("Pinch or ⌘ + scroll  ·  Double-click: zoom").font(.callout).foregroundStyle(Theme.textSecondary)
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            ZoomableCanvas(
                contentSize: layout?.page ?? PageLayout.a4,
                resetToken: AnyHashable(0)
            ) { _ in
                PageSheetContent(layout: layout, images: images)
            }
            .padding(16)
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 760, idealHeight: 920)
        .background(Theme.background)
    }
}

/// A quiet paper placeholder shared by empty page and collection previews.
struct EmptyPagePreview: View {
    /// Below this paper width, retain the hint only for VoiceOver.
    private static let minimumHintWidth: CGFloat = 120
    let hint: String

    var body: some View {
        GeometryReader { proxy in
            let ratio = PageLayout.a4.width / PageLayout.a4.height
            let width = min(proxy.size.width, proxy.size.height * ratio, 280)
            ZStack {
                VStack(spacing: 10) {
                    Image(systemName: "doc").font(.title2).accessibilityHidden(true)
                    if width >= Self.minimumHintWidth {
                        Text(verbatim: hint)
                            .font(.callout)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                    }
                }
                .foregroundStyle(Theme.textSecondary)
                .padding(18)
            }
            .frame(width: width, height: width / ratio)
            .background(Theme.surface, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.separator, lineWidth: 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // A solid sheet, never dashed; callers give it an A4 shape so it stays inside its panel.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: hint))
    }
}
#endif
