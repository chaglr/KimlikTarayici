import CoreGraphics
import Testing
@testable import BeamScanCore

// Decision (madde 13): a tilted photo's box grows by about 12 % at up to 5 degrees, so the largest sizes get
// that allowance; the smallest size stays exact. The exact check remains in PhotoScan.extractPhoto.
// Module: BeamScanCore (PhotoSizeLimits). Existing tests: PhotoTests.swift (sizeLimitsAreAParameter).
// Instruction: "karar ver".

@Test func tiltedPhotoBoxIsNotRejectedForItsLargerSize() {
    // A 218 mm photo tilted 3 degrees has a box about 233 mm across: still one photo, must not be dropped.
    #expect(PhotoSizeLimits.standard.admitsBoundingBox(CGSize(width: 233, height: 296)))
    #expect(!PhotoSizeLimits.standard.admitsBoundingBox(CGSize(width: 10, height: 10)))
    #expect(!PhotoSizeLimits.standard.admitsBoundingBox(CGSize(width: 400, height: 400)))
}
