# Dropped PDF page cap
ImageLoader.loadPages (Sources/BeamScanCore/ScanImage.swift), called by importDroppedFiles (State/WindowInput.swift), rasterizes every page with no limit; a big PDF can exhaust memory.
- Add a page limit constant (50) in the Constants.swift style.
- loadPages imports at most that many pages and reports skipped pages (small Sendable result struct).
- WindowInput shows a non-blocking warning through the existing board warning mechanism when pages were skipped ("Only the first 50 pages were imported."). Catalog strings for all 8 languages.
- If an existing downsampling helper exists, use it for huge image files.
- Swift Testing tests in Tests/BeamScanCoreTests/InputFileTests.swift (in-memory multi-page PDF; cap and skipped count).
