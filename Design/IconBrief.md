# App Icon Brief: "ID Scanner" (macOS 26+, Liquid Glass)

Paste this brief into any image or design AI. The result is assembled in Apple's **Icon Composer**, which outputs an `AppIcon.icon` file. The system then renders every appearance from that one source: Default, Dark, Clear (light and dark), and Tinted.

## What the app is
A small Mac utility that scans ID cards from a flatbed scanner's glass and lays them out on an A4 PDF. The brand idea is the **Scan Beam**: a thin band of light passing over a card.

## Apple rules to follow (Human Interface Guidelines, macOS 26 "Liquid Glass")
- Canvas is **1024 x 1024 px**. Do NOT draw the rounded-square shape, the shadow or the glass rim. The system applies the squircle mask, the specular highlights, the blur and the depth. Fill the full square with the background.
- Use a **simple, flat, front-facing** design. No perspective, no photorealism, no text, no letters, no numbers, no faces, no real ID details.
- Use 2-3 bold shapes that read clearly at 16 x 16 px.
- Keep important content inside the centre **~80 %** (the corner radius crops the edges).
- Use solid fills or very soft linear gradients only. No baked-in shadows, glows, noise or textures, because Liquid Glass adds its own lighting.

## Deliverables (separate layers, NOT one flattened image)
Export each layer as its own **1024 x 1024 PNG with a transparent background** (or SVG), all aligned to the same canvas:

| # | Layer | Content | Colour |
|---|-------|---------|--------|
| 0 | `background` | Solid fill or a gentle vertical gradient | Deep graphite `#0E1A17` to `#16302A` |
| 1 | `card` | One ID-1 card (ratio 85.6 : 54), rounded corners, tilted about -8 deg, centred. Inside: a simple photo circle on the left and 2-3 short horizontal lines on the right (abstract, no text) | Off-white `#F2F5F4`, details `#9AA8A4` |
| 2 | `beam` | A thin horizontal band of light crossing the card at about 60 % height, slightly wider than the card, fading out at both ends | Phosphor teal `#2EE6B8` |

The layers stack bottom to top in the order 0, 1, 2. In Icon Composer, the beam layer will get the strongest glass effect ("specular" plus a light blur) so it appears to glow.

## Appearance variants (Icon Composer)
- **Default (light):** as above. Optionally use a lighter background, `#E8EFEC` to `#D5E2DD`.
- **Dark:** graphite background. The card is slightly dimmed (`#DDE4E1`) and the beam stays teal.
- **Clear / Tinted ("transparent, lightly coloured"):** the system makes the icon translucent and monochrome. The design must still read **with shape only**, so the card silhouette and beam need high contrast against each other. Do not rely on colour.

## Style keywords
minimal, geometric, calm, precise, translucent glass, soft depth, Apple macOS Tahoe style, single focal object, generous negative space.

## Avoid
Copying other apps' icons (scanner lids, printers, generic document-with-magnifier). Lime green. Text. Drop shadows. 3D renders. Thin hairlines that disappear at small sizes.

## Hand-back
Send back three PNG layers (`background.png`, `card.png`, `beam.png`), plus an optional preview of the composed icon at 1024 px and 32 px. Those files go into `Design/IconLayers/`, and the developer builds `Resources/AppIcon.icon` from them in Icon Composer.
