# FontManager-Qt Design Brief

## 1. Product purpose

A native Windows desktop font manager built on Qt 6 Quick and Rust (`swash`) that previews, activates, organizes, deduplicates, and one-click applies local and variable fonts into Photoshop, Illustrator, and CorelDRAW with sub-100 MB memory overhead.

## 2. Primary user

CJK and Latin graphic, brand, and UI designers working daily on Windows 10/11 desktop monitors (1080p–4K, 100%–200% DPI scaling) alongside Adobe Photoshop, Illustrator, or CorelDRAW, switching between hundreds or thousands of fonts under deadline pressure.

## 3. Principles (ranked for conflict resolution)

1. **The font specimen is the hero; chrome recedes.** — Rendered 1:1 physical-pixel glyph previews always hold primary visual weight. Borders, metadata pills, sidebars, and toolbars stay low-chroma and quiet so typography commands first glance.
2. **Speed over decoration.** — High-frequency workspace actions (search, nav switching, keyboard stepping, activation toggles, command palette) respond immediately or within `≤ 120ms`. Never add bounce curves, scroll choreography, or entrance staggers to font lists.
3. **One cobalt interactive language, zero split accents.** — Interactive focus, active navigation, selection rails, active filters, and primary CTAs speak one cobalt blue accent (`#5B9BFF` dark / `#2563EB` light). Semantic green (active / running design app / commercial-free), amber (warning / paid / star), and red (destructive / expired / missing) are strictly functional.
4. **Both modes designed, neither inverted.** — Dark mode elevates surfaces through deliberate luminance stepping and subtle top-edge light rims rather than invisible black shadows; light mode separates planes via crisp physical-pixel hairlines and subtle two-layer shadows.

## 4. Success metric

A designer locates, previews at target size/weight, and activates or applies the right font (or resolves missing PSD fonts) in under 10 seconds with zero visual hunting between chrome, metadata, and glyph preview.

## 5. Out of scope

- No `QtQuick.Effects`, `QtQuick.Shapes`, or WebView2 dependencies (all surfaces, hairlines, and elevation layers are pure QtQuick primitives to keep release binary slim and RSS low).
- No multi-accent user theme builder or marketing-style gradients/glassmorphism blobs.
- No cloud font sync, account walls, or telemetry.
- No automatic font-family swap for CJK UI copy (`Microsoft YaHei` via FreeType stays the UI font for crisp Windows CJK rendering; `Consolas` with YaHei fallback serves tabular/monospace technical metadata).

## 6. Learned constraints

- **2026-12-26** — Keep the minimalist design-tool Graphite neutral + Cobalt blue aesthetic (`CRAFT_LEVEL=8`, `VISUAL_DENSITY=7`, `MOTION_INTENSITY=4`, `DESIGN_VARIANCE=4`). *Why:* Confirmed by user as FontManager's committed product identity; polish should unify tokens, strengthen dark/light elevation, eliminate template grids/text-glyph icons, and keep interactions crisp without slowing pro workflows.
