import KimlikCore
import SwiftUI

/// Scaled A4 page showing exactly where the PDF will place each side.
/// Clicking the page (or the magnifier) opens a large zoomable "A4 Önizleme" sheet.
struct PagePreview: View {
    let layout: PageLayout?
    let images: [ScanImage]

    @State private var showsSheet = false
    @State private var isHovering = false

    var body: some View {
        Button { showsSheet = true } label: {
            PageSheetContent(layout: layout, images: images)
                .aspectRatio(PageLayout.a4.width / PageLayout.a4.height, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    if isHovering {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(7)
                            .background(.black.opacity(0.72), in: .circle)
                            .padding(6)
                            .transition(.opacity)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .help("Büyütmek için tıklayın")
        .accessibilityLabel("A4 önizlemeyi büyüt")
        .accessibilityValue(loc("A4 sayfa, \(images.count) kart"))
        .sheet(isPresented: $showsSheet) {
            PageZoomSheet(layout: layout, images: images)
        }
    }
}

/// Preview of several pages: shows the current page with a small lime "1 / 2" pager and opens the zoom sheet
/// for that page. With a single page the pager is hidden.
///
/// Usage: `PageSetPreview(pages: layouts.indices.map { (layouts[$0], imagesPerPage[$0]) })`.
struct PageSetPreview: View {
    let pages: [(layout: PageLayout, images: [ScanImage])]

    @State private var index = 0
    @State private var showsSheet = false
    @State private var isHovering = false

    private var current: Int { min(index, max(pages.count - 1, 0)) }

    var body: some View {
        VStack(spacing: 8) {
            if let page = pages[safe: current] {
                Button { showsSheet = true } label: {
                    PageSheetContent(layout: page.layout, images: page.images)
                        .aspectRatio(PageLayout.a4.width / PageLayout.a4.height, contentMode: .fit)
                        .overlay(alignment: .bottomTrailing) {
                            if isHovering {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                                    .padding(7)
                                    .background(.black.opacity(0.72), in: .circle)
                                    .padding(6)
                                    .transition(.opacity)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.15), value: isHovering)
                .help("Büyütmek için tıklayın")
                .accessibilityLabel("A4 önizlemeyi büyüt")
                .accessibilityValue(loc("A4 sayfa, \(page.images.count) kart"))
                .sheet(isPresented: $showsSheet) {
                    PageZoomSheet(layout: page.layout, images: page.images)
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
                Label("Önceki sayfa", systemImage: "chevron.left")
            }
            .buttonStyle(.themeIcon)
            .disabled(current == 0)
            Text(verbatim: "\(current + 1) / \(pages.count)")
                .font(.system(size: 12, weight: .medium)).monospacedDigit()
                .foregroundStyle(Theme.accent)
                .accessibilityLabel(loc("Sayfa \(current + 1) / \(pages.count)"))
            Button { index = min(current + 1, pages.count - 1) } label: {
                Label("Sonraki sayfa", systemImage: "chevron.right")
            }
            .buttonStyle(.themeIcon)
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
    let images: [ScanImage]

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
                    context.draw(Image(decorative: image.cgImage, scale: 1).interpolation(.high), in: rect)
                }
            }
        }
    }
}

/// Large "A4 Önizleme" sheet on a dark background with the same zoom/pan behaviour as the card previews.
struct PageZoomSheet: View {
    let layout: PageLayout?
    let images: [ScanImage]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("A4 Önizleme").themeLabel()
                Spacer()
                Text("Çimdikle ya da ⌘ + kaydır  ·  Çift tık: yakınlaştır").themeLabel().opacity(0.6)
                Button("Kapat") { dismiss() }
                    .buttonStyle(.pill)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            ZoomableCanvas(
                contentSize: CGSize(width: PageLayout.a4.width, height: PageLayout.a4.height),
                resetToken: AnyHashable(0)
            ) { _ in
                PageSheetContent(layout: layout, images: images)
            }
            .padding(16)
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 760, idealHeight: 920)
        .background(Theme.background)
        .preferredColorScheme(.dark)
    }
}
