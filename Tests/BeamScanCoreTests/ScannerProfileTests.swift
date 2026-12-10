import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

// Behaviour: the values measured on the HP OfficeJet 5200 live in a scanner profile; the HP keeps them exactly, any
// other scanner gets a generic one, and the lid-open warning follows the lid a scanner really has.
// Module: BeamScanCore, ScannerProfile and AutoCrop.glassWarnings. Instruction: plan step 2, scanner profiles.

@Suite("Scanner profile", .serialized)
struct ScannerProfileTests {
    @Test func hpProfileHoldsTodaysConstants() {
        let hp = ScannerProfile.hpOfficeJet5200 // swiftlint:disable:this identifier_name
        #expect(hp.frameMillimetres == ScanTuning.glassFrameMillimetres)
        #expect(hp.id1FitMillimetres == CardGeometry.id1FitMillimetres)
        #expect(hp.lidLevel == 252)
        #expect(hp.lidLevel.map { $0 - hp.lidOpenMargin } == ScanTuning.lidOpenMeanGray)
        #expect(hp.edgeStep == ScanTuning.registrationStep)
        #expect(hp.sizeTolerance == ScanTuning.registrationSizeTolerance)
        #expect(hp.xScale == 1 && hp.yScale == 1)
        // The darker outline levels on a white lid stay what they were.
        #expect(ScanTuning.shadowFreeOffsets.map { 252 - $0 } == [235, 225, 210, 190])
    }

    @Test func theHPGetsItsProfileAndOthersTheDefault() {
        #expect(ScannerProfile.automatic(makeAndModel: "OfficeJet 5200 All-in-One Printer series") == .hpOfficeJet5200)
        #expect(ScannerProfile.automatic(makeAndModel: "HP OFFICEJET 5200 series") == .hpOfficeJet5200)
        #expect(ScannerProfile.automatic(makeAndModel: "OfficeJet Pro 9010") == .default)
        #expect(ScannerProfile.automatic(makeAndModel: "Canon PIXMA TS5300") == .default)
        #expect(ScannerProfile.automatic(makeAndModel: nil) == .default)
    }

    @Test func hpDevicesAreRecognisedByBrandOrProductLine() {
        for model in ["OfficeJet 5200 All-in-One Printer series", "HP LaserJet MFP M140w", "hp ENVY 6000", "DeskJet 2700"] {
            #expect(ScannerProfile.isHP(makeAndModel: model), "\(model)")
        }
        for model in ["Canon PIXMA TS5300", "EPSON ET-2850 Series", "Brother MFC-L2710DW", "WHP-1", ""] {
            #expect(!ScannerProfile.isHP(makeAndModel: model), "\(model)")
        }
        #expect(!ScannerProfile.isHP(makeAndModel: nil))
        // Printer details ask HP LEDM only when this is true, IPP alone otherwise.
        #expect(!ScannerProfile.isHP(makeAndModel: "Beam Scan Demo Scanner"))
    }

    /// The darker outline levels follow a grey lid when asked to: the card stands out by the same margin it would
    /// from a white lid, instead of the whole grey glass counting as darker than 235.
    @Test func darkerOutlineLevelFollowsAGreyLid() throws {
        let width = 400, height = 300
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 0.6, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0.3, alpha: 1)
        context.fill(CGRect(x: 100, y: 100, width: 160, height: 100))
        let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 75)
        let following = try #require(Deskew.silhouette(of: image, threshold: 235, followsLid: true))
        let plain = try #require(Deskew.silhouette(of: image, threshold: 235))
        let share = { (shape: Deskew.Silhouette) in Double(shape.mask.reduce(0) { $0 + Int($1) }) / Double(shape.mask.count) }
        #expect(abs(share(following) - 160.0 * 100 / Double(width * height)) < 0.03)
        #expect(share(plain) > 0.9)
    }

    @Test func profilesRoundTripThroughJSON() throws {
        for profile in [ScannerProfile.hpOfficeJet5200, .default] {
            let data = try JSONEncoder().encode(profile)
            #expect(try JSONDecoder().decode(ScannerProfile.self, from: data) == profile)
        }
    }

    /// The glass edge a card is cut off at is the HP's own: a scanner not calibrated claims nothing, and a calibrated
    /// one only where it measured a loss.
    @Test func cutOffEdgesFollowTheScannerNotTheHP() {
        #expect(ScannerProfile.hpOfficeJet5200.cuttingEdges([.left, .top]) == [.left, .top])
        #expect(ScannerProfile.hpOfficeJet5200.lostMillimetres(at: [.left]) == 2)
        #expect(ScannerProfile.default.cuttingEdges([.left]) == nil)
        var calibrated = ScannerProfile.default
        calibrated.lostEdgeMillimetres = ["left": 0, "top": 0.2, "right": 1.4, "bottom": 0]
        #expect(calibrated.cuttingEdges([.left, .top, .right]) == [.right])
        #expect(calibrated.lostMillimetres(at: [.right]) == 1.4)
    }

    /// A profile saved before the lost edges were kept still decodes, and the HP keeps its own values.
    @Test func profilesSavedWithoutLostEdgesStillLoad() throws {
        var old = ScannerProfile.hpOfficeJet5200
        old.lostEdgeMillimetres = nil
        old.lidLevel = 240
        let json = try JSONEncoder().encode(old)
        #expect(String(bytes: json, encoding: .utf8)?.contains("lostEdgeMillimetres") == false)
        #expect(try JSONDecoder().decode(ScannerProfile.self, from: json) == old)
        let hp = ScannerCapabilities( // swiftlint:disable:this identifier_name
            version: "2.63", platenResolutions: [300], maxWidth: 2550, maxHeight: 3508,
            uuid: "1C852A4D-B800-1F08-ABCD-0123456789AB", makeAndModel: "OfficeJet 5200 All-in-One Printer series"
        )
        let loaded = ScannerProfile.profile(for: hp, saved: ["1c852a4d-b800-1f08-abcd-0123456789ab": json])
        #expect(loaded.lidLevel == 240)
        #expect(loaded.lostEdgeMillimetres == ScannerProfile.hpOfficeJet5200.lostEdgeMillimetres)
    }

    @Test func profilesAreSavedPerScannerUUID() throws {
        let hp = ScannerCapabilities( // swiftlint:disable:this identifier_name
            version: "2.63", platenResolutions: [300], maxWidth: 2550, maxHeight: 3508,
            uuid: "urn:uuid:1C852A4D-B800-1F08-ABCD-0123456789AB", makeAndModel: "OfficeJet 5200 All-in-One Printer series"
        )
        let other = ScannerCapabilities(
            version: "2.63", platenResolutions: [300], maxWidth: 2550, maxHeight: 3508,
            uuid: "4509A320-00A0-008F-00B6-002507510EEB", makeAndModel: "Canon PIXMA TS5300"
        )
        #expect(ScannerProfile.profile(for: hp, saved: [:]) == .hpOfficeJet5200)
        #expect(ScannerProfile.profile(for: other, saved: [:]) == .default)
        #expect(ScannerProfile.profile(for: nil, saved: [:]) == .default)

        var calibrated = ScannerProfile.default
        calibrated.lidLevel = 160
        calibrated.xScale = 0.997
        let saved = ScannerProfile.saving(calibrated, for: other, in: [:])
        #expect(saved.keys.sorted() == ["4509a320-00a0-008f-00b6-002507510eeb"])
        #expect(ScannerProfile.profile(for: other, saved: saved) == calibrated)
        // Another scanner keeps its own; a model without a UUID cannot be saved for.
        #expect(ScannerProfile.profile(for: hp, saved: saved) == .hpOfficeJet5200)
        let noUUID = ScannerCapabilities(version: "2.63", platenResolutions: [300], maxWidth: 2550, maxHeight: 3508)
        #expect(ScannerProfile.saving(calibrated, for: noUUID, in: saved).count == 1)
        // Reset goes back to the automatic profile.
        #expect(ScannerProfile.saving(nil, for: other, in: saved).isEmpty)
        // A damaged entry falls back too.
        #expect(ScannerProfile.profile(for: other, saved: ["4509a320-00a0-008f-00b6-002507510eeb": Data("x".utf8)]) == .default)
    }

    /// The demo scanner's grey lid: the HP, whose lid is white, takes it for an open lid; the generic profile reads the
    /// lid from the preview and does not. A really open lid (the dark room all round on a white-lid HP) still warns.
    @Test func greyLidIsNotAnOpenLidForTheDefaultProfile() throws {
        // The demo's glass drawn directly, with its grey lid: setting `DemoScanner.profile` would race the demo suite.
        let glass = try #require(DemoScanner.glass(dpi: 75, gray: false, backs: false, lid: 0.6))
        let preview = ScanImage(cgImage: glass, dpi: 75)
        #expect(!AutoCrop.glassWarnings(in: preview, profile: .default).contains(.lidOpen))
        #expect(!AutoCrop.analyse(preview, profile: .default).warnings.contains(.lidOpen))
        #expect(AutoCrop.glassWarnings(in: preview, profile: .hpOfficeJet5200).contains(.lidOpen))

        let white = ScanImage(cgImage: try #require(DemoScanner.glass(dpi: 75, gray: false, backs: false)), dpi: 75)
        for profile in [ScannerProfile.hpOfficeJet5200, .default] {
            #expect(!AutoCrop.glassWarnings(in: white, profile: profile).contains(.lidOpen))
        }
    }

    /// A lid that is white in the middle of one side but dark along the others (lifted at the front) still warns
    /// with the generic profile: the lid is the lightest edge, and the rest is far darker than it.
    @Test func liftedLidWarnsForTheDefaultProfile() throws {
        let width = 620, height = 877
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // White lid over the top two thirds of the glass, the dark room below.
        context.setFillColor(gray: 0.98, alpha: 1)
        context.fill(CGRect(x: 0, y: height / 3, width: width, height: height * 2 / 3))
        let preview = ScanImage(cgImage: try #require(context.makeImage()), dpi: 75)
        #expect(AutoCrop.glassWarnings(in: preview, profile: .default).contains(.lidOpen))
    }
}
