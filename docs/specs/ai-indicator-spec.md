# Apple Intelligence / Neural Engine activity UI
Goal: make on-device AI work visible and honest. There is NO public API for per-app Neural Engine utilization: never fake core counts or load graphs.
1. BeamScanCore: DocumentRecognition (and its Foundation Models path) reports a Sendable trace per card: steps [visionOCR, mrzParse, modelClassify] each with state (skipped/running/done/failed) and duration (ContinuousClock). Pure value types, Swift Testing tests.
2. Top bar "Intelligence" pill (SF Symbol "apple.intelligence", fallback "sparkles"):
   - Ready (available), Working (soft animated gradient glow/shimmer in Apple Intelligence colors while any step runs; static when Reduce Motion), Unavailable (reason from SystemLanguageModel.availability: device not eligible / not enabled / model not ready), Off (disabled in Settings > Intelligence).
3. Click opens a popover:
   - header "On-device · Apple silicon"
   - pipeline rows with icon, step name, compute label, live state, ms duration of the last card:
     Text recognition — "Vision · Neural Engine"; MRZ check — "CPU"; Document type — "Foundation Models · on-device".
   - footer: "Processed on this Mac. Nothing leaves the device." + button opening Settings > Intelligence.
4. While recognizing a card, its rail thumbnail shows a subtle glow border (same palette; none under Reduce Motion).
VoiceOver labels for every state. New strings in Localizable.xcstrings for all 8 languages (Turkish source). @MainActor UI, strict concurrency. Run Tools/verify.sh.
