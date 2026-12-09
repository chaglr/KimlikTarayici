import Foundation
import SwiftUI
import Testing
@testable import KimlikTarayici

// Each calibration step draws its picture of the glass; the renders land in the temporary folder for a look.

@MainActor
@Test(arguments: [CalibrationController.Step.emptyGlass, .topLeft, .bottomRight])
func calibrationGuideDrawsEveryStep(step: CalibrationController.Step) throws {
    let renderer = ImageRenderer(content: CalibrationGuide(step: step).frame(width: 300).padding().background(.white))
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    // The glass alone is 170 pt; with its two edge labels and the padding the picture is taller.
    #expect(image.height > Int(CalibrationGuide.height * 2))
    let url = FileManager.default.temporaryDirectory.appending(path: "calibration-guide-\(step).png")
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
}
