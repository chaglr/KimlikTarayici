# Searchable PDF (invisible OCR text layer)
For Documents mode multi-page PDFs and the ID A4 PDF (PDFComposer.swift, Documents.swift).
- Reuse the Vision OCR approach in DocumentRecognition.swift (share a helper, no second OCR stack). VNRecognizeTextRequest accurate, language correction on, automatic language, off the main actor.
- Draw each recognized line as invisible text (text drawing mode invisible) positioned and scaled to its bounding box on the page in the CGContext PDF, so Preview search and selection work.
- Setting "Searchable PDF (OCR)", default on, next to the other output settings. Catalog strings for all 8 languages.
- OCR failure is non-fatal: save the image-only PDF.
- Swift Testing test: render known text into a bitmap with CoreText, compose the PDF, open it with PDFKit, expect the document string to contain the text.
