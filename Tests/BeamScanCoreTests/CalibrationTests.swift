import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

// Behaviour: the calibration wizard's measurements: lid and frame from an empty glass, sides of an ID-1 card pressed
// into a corner, and the profile made from them.
// Module: BeamScanCore, Calibration. Instruction: plan step 2, calibration wizard.

@Suite("Calibration", .serialized)
struct CalibrationTests {
    static let dpi = 300.0
    static var millimetre: Double { Units.pixelsPerMillimetre(dpi: dpi) }

    /// A glass of `size` mm with a lid of `lid` gray, dark frame bands (mm per edge) and cards given as top-left mm rects.
    static func glass(
        size: CGSize, lid: Double = 0.98, frame: [AutoCrop.Edge: Double] = [:], cards: [CGRect] = []
    ) throws -> ScanImage {
        let millimetre = Self.millimetre
        let width = Int(size.width * millimetre), height = Int(size.height * millimetre)
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        // Top-left origin in millimetres.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: millimetre, y: -millimetre)
        context.setFillColor(gray: lid, alpha: 1)
        context.fill(CGRect(origin: .zero, size: size))
        context.setFillColor(gray: 0.45, alpha: 1)
        for card in cards { context.fill(card) }
        context.setFillColor(gray: 0.2, alpha: 1)
        if let left = frame[.left] { context.fill(CGRect(x: 0, y: 0, width: left, height: size.height)) }
        if let right = frame[.right] { context.fill(CGRect(x: size.width - right, y: 0, width: right, height: size.height)) }
        if let top = frame[.top] { context.fill(CGRect(x: 0, y: 0, width: size.width, height: top)) }
        if let bottom = frame[.bottom] { context.fill(CGRect(x: 0, y: size.height - bottom, width: size.width, height: bottom)) }
        return ScanImage(cgImage: try #require(context.makeImage()), dpi: dpi)
    }

    @Test func emptyGlassGivesLidAndFramePerEdge() throws {
        let frame: [AutoCrop.Edge: Double] = [.left: 1.5, .top: 3, .bottom: 2]
        // A card in the middle does not disturb either measurement.
        let image = try Self.glass(size: CGSize(width: 120, height: 150), lid: 0.9, frame: frame,
                                   cards: [CGRect(x: 20, y: 50, width: 85.6, height: 53.98)])
        let glass = try #require(Calibration.glass(image))
        #expect(abs(glass.lidLevel - 230) <= 2)
        for edge in AutoCrop.Edge.allCases {
            #expect(abs((glass.frameMillimetres[edge] ?? -1) - (frame[edge] ?? 0)) < 0.2, "\(edge)")
        }
    }

    @Test func anOpenLidIsNoGlass() throws {
        #expect(Calibration.glass(try Self.glass(size: CGSize(width: 120, height: 150), lid: 0.2)) == nil)
    }

    @Test func cardInTheTopLeftShowsItsFarSides() throws {
        let frame: [AutoCrop.Edge: Double] = [.left: 1, .top: 1, .right: 1, .bottom: 1]
        // Pressed into the corner, 1 mm of its left and 2 mm of its top lie beyond the scan.
        let image = try Self.glass(size: CGSize(width: 130, height: 100), frame: frame,
                                   cards: [CGRect(x: -1, y: -2, width: 85.6, height: 53.98)])
        var profile = ScannerProfile.default
        profile.frameMillimetres = 1.5
        let card = try #require(Calibration.card(in: image, corner: .topLeft, profile: profile))
        #expect(card.left == nil && card.top == nil)
        #expect(abs((card.right ?? 0) - 84.6) < 0.2)
        #expect(abs((card.bottom ?? 0) - 51.98) < 0.2)
        #expect((card.edgeFall ?? 0) > 50)
        // There is no card in the other corner.
        #expect(Calibration.card(in: image, corner: .bottomRight, profile: profile) == nil)
    }

    @Test func cardInTheBottomRightShowsItsFarSidesAtScale() throws {
        let width = CardGeometry.id1LongSide * 1.01
        let image = try Self.glass(size: CGSize(width: 130, height: 100),
                                   cards: [CGRect(x: 45, y: 47, width: width, height: 53.98)])
        let card = try #require(Calibration.card(in: image, corner: .bottomRight, profile: .default))
        #expect(card.right == nil && card.bottom == nil)
        #expect(abs((card.left ?? 0) - 45) < 0.2)
        #expect(abs((card.top ?? 0) - 47) < 0.2)
        #expect(abs(card.glass.width - 130) < 0.1 && abs(card.glass.height - 100) < 0.1)
    }

    @Test func aCardAwayFromTheEdgesGivesBothSides() throws {
        let width = CardGeometry.id1LongSide * 1.01
        let image = try Self.glass(size: CGSize(width: 130, height: 100), cards: [CGRect(x: 6, y: 5, width: width, height: 53.98)])
        let card = try #require(Calibration.card(in: image, corner: .topLeft, profile: .default))
        let left = try #require(card.left), right = try #require(card.right)
        #expect(abs((right - left) / CardGeometry.id1LongSide - 1.01) < 0.003)
    }

    @Test func resultCombinesScaleLostEdgesAndStep() {
        let glass = Calibration.Glass(lidLevel: 240, frameMillimetres: [.left: 1.42, .top: 0, .right: 0.3, .bottom: 2])
        let size = CGSize(width: 216, height: 297)
        // Top-left: both horizontal sides seen (x scale 1.01), 2 mm of the top lost.
        let topLeft = Calibration.Card(left: 3, right: 3 + 85.6 * 1.01, top: nil, bottom: 51.98, glass: size, edgeFall: 20)
        let bottomRight = Calibration.Card(
            left: 216 - 86.456 + 1, right: nil, top: 297 - 53.98 + 3, bottom: nil, glass: size, edgeFall: 100
        )
        let result = Calibration.result(glass: glass, topLeft: topLeft, bottomRight: bottomRight, base: .default)
        #expect(abs((result.xScale ?? 0) - 1.01) < 1e-9)
        #expect(result.yScale == nil)
        #expect(result.profile.xScale == result.xScale && result.profile.yScale == 1)
        #expect(result.lostMillimetres[.left] == 0)
        #expect(abs((result.lostMillimetres[.top] ?? 0) - 2) < 1e-9)
        #expect(abs((result.lostMillimetres[.right] ?? 0) - 1) < 1e-9)
        #expect(abs((result.lostMillimetres[.bottom] ?? 0) - 3) < 1e-9)
        // The profile keeps them, so the app warns only where this scanner cuts a card off.
        #expect(result.profile.lostEdgeMillimetres == ["left": 0, "top": 2, "right": 1, "bottom": 3])
        #expect(result.profile.lidLevel == 240)
        #expect(result.profile.frameMillimetres == 2.5)
        // Median fall 100 would allow a step of 50: it stays the base's.
        #expect(result.profile.edgeStep == ScannerProfile.default.edgeStep)
        // Kept from the base.
        #expect(result.profile.lidOpenMargin == ScannerProfile.default.lidOpenMargin)
        #expect(result.profile.sizeTolerance == ScannerProfile.default.sizeTolerance)
    }

    @Test func softEdgesLowerTheStepButNotBelowTheLampRamp() {
        let glass = Calibration.Glass(lidLevel: 250, frameMillimetres: [:])
        func step(_ fall: Double) -> Double {
            let card = Calibration.Card(left: nil, right: nil, top: nil, bottom: nil, glass: .zero, edgeFall: fall)
            return Calibration.result(glass: glass, topLeft: card, bottomRight: card, base: .hpOfficeJet5200).profile.edgeStep
        }
        #expect(step(20) == 10)
        #expect(step(10) == Calibration.lowestEdgeStep)
        #expect(step(60) == ScanTuning.registrationStep)
    }

    @Test func edgesSofterThanTheProfileStepAreStillFoundAndLowerIt() throws {
        let millimetre = Self.millimetre
        let width = Int(130 * millimetre), height = Int(100 * millimetre)
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 0.98, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // A pale card whose edge falls at most 10 gray levels per pixel: softer than the default step of 12.
        let card = CGRect(x: 6 * millimetre, y: 40 * millimetre, width: 85.6 * millimetre, height: 53.98 * millimetre)
        var gray = 0.98
        for (inset, fall) in [3.0, 6, 9, 10, 9, 6, 3].enumerated() {
            gray -= fall / 255
            context.setFillColor(gray: gray, alpha: 1)
            context.fill(card.insetBy(dx: Double(inset), dy: Double(inset)))
        }
        let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: Self.dpi)
        let found = try #require(Calibration.card(in: image, corner: .topLeft, profile: .default))
        let left = try #require(found.left), right = try #require(found.right)
        #expect(abs(right - left - 85.6) < 1, "\(left) \(right)")
        let glass = Calibration.Glass(lidLevel: 250, frameMillimetres: [:])
        let result = Calibration.result(glass: glass, topLeft: found, bottomRight: found, base: .default)
        #expect(result.profile.edgeStep == Calibration.lowestEdgeStep)
    }

    /// The demo glass always holds six sample cards: every step still gives a result, so the wizard can be walked.
    @Test func demoGlassWalksEveryStep() throws {
        let image = ScanImage(cgImage: try #require(DemoScanner.glass(dpi: 150, gray: false, backs: false)), dpi: 150)
        let glass = try #require(Calibration.glass(image))
        let topLeft = try #require(Calibration.card(in: image, corner: .topLeft, profile: .default))
        let bottomRight = try #require(Calibration.card(in: image, corner: .bottomRight, profile: .default))
        let result = Calibration.result(glass: glass, topLeft: topLeft, bottomRight: bottomRight, base: .default)
        #expect(result.profile.lidLevel == glass.lidLevel)
    }
}
