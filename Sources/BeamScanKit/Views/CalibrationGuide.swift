import BeamScanCore
import SwiftUI

/// Where the card goes in a calibration step, drawn as the glass seen from the front of the printer: the one picture
/// the app draws besides `SideRectEditor` (spec rule 1, owner's request). The scan starts at the corner the scanner
/// marks on its glass (HP: a small corner symbol at the front right), so the steps name that mark, not sides or the
/// hinge, which differ between printers. A4 lies with its long side along the front edge, so the scan's short axis
/// runs front to back and a card "lengthwise" in the scan stands upright here (owner's photo, HP OfficeJet 5220).
struct CalibrationGuide: View {
    let step: CalibrationController.Step

    /// The glass (A4 landscape as seen from the front) and an upright ID-1 card, in millimetres.
    private static let glass = CGSize(width: 297, height: 216)
    private static let card = CGSize(width: CardGeometry.id1ShortSide, height: CardGeometry.id1LongSide)
    static let height: CGFloat = 170

    private var scale: CGFloat { Self.height / Self.glass.height }
    private var glassSize: CGSize { CGSize(width: Self.glass.width * scale, height: Self.height) }
    private var cardSize: CGSize { CGSize(width: Self.card.width * scale, height: Self.card.height * scale) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: GlassMetrics.unit / 4)
                .fill(.quaternary.opacity(0.5))
                .strokeBorder(.secondary, lineWidth: 1)
            switch step {
            case .emptyGlass:
                EmptyView()
            case .topLeft:
                card(at: marked, style: AnyShapeStyle(.tint))
            case .bottomRight, .summary:
                card(at: marked, style: AnyShapeStyle(.quaternary))
                card(at: opposite, style: AnyShapeStyle(.tint))
                Image(systemName: "arrow.up.left")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: glassSize.width, height: glassSize.height)
            }
        }
        .frame(width: glassSize.width, height: glassSize.height)
        // The scanner's own mark, on the frame just outside the marked corner, as printers print it.
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "square.on.square")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .alignmentGuide(.trailing) { $0[.leading] - GlassMetrics.unit / 2 }
                .alignmentGuide(.bottom) { $0[.top] - GlassMetrics.unit / 2 }
        }
        .padding(GlassMetrics.unit * 2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    /// The marked corner (the scan's top-left), drawn at the front right as on the owner's HP.
    private var marked: CGPoint { CGPoint(x: glassSize.width - cardSize.width, y: glassSize.height - cardSize.height) }
    /// The diagonally opposite corner (the scan's bottom-right).
    private var opposite: CGPoint { .zero }

    private func card(at origin: CGPoint, style: AnyShapeStyle) -> some View {
        RoundedRectangle(cornerRadius: GlassMetrics.cardRadius(width: cardSize.height))
            .fill(style)
            .frame(width: cardSize.width, height: cardSize.height)
            .offset(x: origin.x, y: origin.y)
    }

    private var label: Text {
        switch step {
        case .emptyGlass: Text("The empty glass, seen from above.")
        case .topLeft: Text("An ID card in the marked corner of the glass.")
        case .bottomRight, .summary: Text("The ID card moved from the marked corner to the opposite corner of the glass.")
        }
    }
}
