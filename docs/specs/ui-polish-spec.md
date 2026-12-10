# UI polish A (views only, no BeamScanCore behaviour change)
1. Mode picker (ID / Photos / Documents segmented control): segment titles must stay fully readable at normal window widths (min window width included). Use icon+short label or ViewThatFits fallback to icon-only with help tooltips; never truncate.
2. Switching modes causes overlapping views during the transition. Make the content swap clean (single container keyed by mode, no stacked leftovers; respect Reduce Motion).
3. Documents screen: align its styling with the ID/Photos screens (same toolbar/footer layout, spacing, materials). Remove the duplicated scan button and the duplicated status text so each appears once.
4. Empty state: when there is no scan yet, show an A4-proportioned placeholder page (subtle, dashed or paper look, with a short hint) instead of blank space, in all modes where a page preview exists.
New user-visible strings: add to Localizable.xcstrings in all 8 languages (Turkish source). Run Tools/verify.sh at the end.
