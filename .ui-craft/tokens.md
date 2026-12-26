# FontManager-Qt Token Spine (`qt-ui/qml/Theme.qml`)

Single source of truth for the Qt 6 Quick shell. All values are expressed in logical `dp()` / `fs()` units (scaling cleanly across 100%–200% HiDPI) and mapped to semantic properties on the `Theme` QML singleton.

## Knobs

- `CRAFT_LEVEL`: 8
- `VISUAL_DENSITY`: 7
- `MOTION_INTENSITY`: 4
- `DESIGN_VARIANCE`: 4

## 1. Surface & Elevation Stack (Dark / Light)

| Semantic Token | Dark (`Theme.dark = true`) | Light (`Theme.dark = false`) | Role |
|---|---|---|---|
| `canvas` | `#0c0d10` | `#f3f4f6` | Main font-list stage behind cards |
| `sidebarBg` | `#101115` | `#f7f8fa` | Recessed navigation rail & custom title bar |
| `cardBg` | `#13141a` | `#ffffff` | Resting font cards & settings cards |
| `cardHover` | `#191b23` | `#fafbff` | Hovered card / row elevation |
| `cardSelected` | `#162136` | `#eef4ff` | Active selected family card / row |
| `panelBg` | `#16171d` | `#ffffff` | TopBar, DetailPanel, modals, popovers |
| `surfaceRaised` | `#20222c` | `#ffffff` | Interactive controls, inputs, active segments |
| `surfaceSunken` | `#090a0d` | `#eceef2` | Recessed slider tracks, inset path/log wells |
| `scrim` | `#b808090c` | `#520f172a` | Primary modal backdrop veil |
| `scrimSubtle` | `#8008090c` | `#360f172a` | Secondary modal / QuickBar / Settings backdrop |

### Elevation Rings & Shadows (Pure QtQuick — No `QtQuick.Effects`)

- **Dark mode**: top-edge inner highlight `edgeHighlight` (`#16ffffff` cards/controls) and `edgeHighlightStrong` (`#24ffffff` modals/floating bars) paired with crisp `border` / `borderHover`, replacing muddy shadows.
- **Light mode**: physical-pixel `hairline()` border + two-layer soft shadow (`shadowSoft` `#0a0f172a` ambient + `shadowDirect` `#120f172a` tight / `shadowDeep` `#1a0f172a` floating overlays).

## 2. Neutral Ink & Borders

| Semantic Token | Dark | Light | Role |
|---|---|---|---|
| `textPrimary` | `#f1f2f6` | `#111318` | Family names, headings, active labels, font previews |
| `textSecondary` | `#a1a6b5` | `#4f5665` | Secondary labels, inactive nav, descriptions |
| `textTertiary` | `#6e7384` | `#7d8494` | Section headers, metadata, placeholders |
| `textDisabled` | `#454958` | `#b2b8c4` | Disabled controls, inactive dots |
| `borderSubtle` | `#0cffffff` | `#0c0f172a` | Hairline inner dividers, quiet chips |
| `border` | `#16ffffff` | `#150f172a` | Standard container borders & panel seams |
| `borderHover` | `#2cffffff` | `#280f172a` | Hovered controls, modal frames, popovers |

## 3. Interactive Accent & Functional Status

| Semantic Token | Dark | Light | Role |
|---|---|---|---|
| `focusBlue` | `#5b9bff` | `#2563eb` | Primary interactive accent, focus rings, selection rails |
| `focusBlueHover` | `#6ea8ff` | `#1d4ed8` | Primary button hover |
| `focusBluePressed` | `#4788f5` | `#1e40af` | Primary button active/pressed |
| `focusBlueSoft` | `#1f5b9bff` | `#122563eb` | Selected nav/chip fill |
| `focusBlueSoftHover` | `#2d5b9bff` | `#1e2563eb` | Hovered active chip/button fill |
| `focusBlueBorder` | `#5e5b9bff` | `#4d2563eb` | Active chip/nav/card hairline border |
| `activeGreen` / `greenBg` | `#4ade80` / `#1c4ade80` | `#16a34a` / `#1416a34a` | Activated fonts, running PS/AI/CDR, commercial-free |
| `starAmber` / `amberBg` | `#fbbf24` / `#1cfbbf24` | `#d97706` / `#14d97706` | Favorites, ratings, paid/time-limited, warnings |
| `expiryRed` / `redBg` | `#f87171` / `#1ef87171` | `#dc2626` / `#14dc2626` | Destructive actions, missing/expired fonts, errors |
| `dangerHover` / `dangerPressed` | `#fb8484` / `#ef5350` | `#b91c1c` / `#991b1b` | Filled destructive CTA hover/press in confirm dialogs |

*Compatibility aliases*: `blueAccent` → `focusBlue`, `blueBg` → `focusBlueSoft`; `accent` (`#e4e5ec` / `#27272a`) retained for neutral high-contrast chrome only.

## 4. Typography

- `fontUi`: `"Microsoft YaHei"` (FreeType-rendered for crisp Windows CJK + Latin UI legibility).
- `fontMono`: `"Consolas"` (registered in FreeType with `Microsoft YaHei` fallback for CJK paths) — mandatory for numeric readouts, counts, pixel sizes, file sizes, PostScript names, Unicode hex codes (`U+4E2D`), variable font coordinates (`wght 700`), and keyboard shortcut keycaps (`Ctrl+K`).
- Scale (5 practical steps): `10px` (captions/badges/section kickers), `11px` (compact labels/metadata), `12px` (body/controls/nav), `14–15px` (panel/modal headings), `22–24px` (brand display in About).

## 5. Radii & Spacing Rhythm

- **Radii** (varied by role, concentric when nested):
  - `radiusXs`: `dp(4)` — keycaps, status pills, segmented inner thumb
  - `radiusSm`: `dp(6)` — inputs, buttons, nav rows, segmented track
  - `radius`: `dp(10)` — font cards, popovers, context menus, toast
  - `radiusLg`: `dp(14)` — modals, dialogs, floating selection bar, empty-state card
- **Spacing scale**: `spaceXs: dp(4)`, `spaceSm: dp(8)`, `spaceMd: dp(12)`, `spaceLg: dp(16)`, `spaceXl: dp(24)`. Invariant: within-group `<` between-groups `<` between-sections.

## 6. Motion Scale (Reduced-Motion Aware via `Theme.animMs()`)

| Token | Duration | Easing | Usage |
|---|---|---|---|
| `motionInstant` | `80ms` | `Easing.OutCubic` | Press scale (`0.975`), toggle thumb snap |
| `motionFast` | `120ms` | `Easing.OutCubic` | Hover color/border, focus ring, checkbox fade |
| `motionBase` | `180ms` | `Easing.OutCubic` | Inline card expansion, segmented/tab states |
| `motionMedium` | `220ms` | `Easing.OutCubic` | Modal/dialog/toast entrance (`opacity` + subtle scale/slide) |
| `motionExit` | `140ms` | `Easing.OutCubic` | Modal/toast/floating bar exit (~65–75% of enter) |

## 7. Iconography

Single icon family: Lucide SVG rendered via C++ `IconImageProvider` (`LucideIcon.qml`), stroke width `1.5–1.6` for regular UI icons (`2.0–2.4` for tiny `10–11dp` checks/crosses). Zero raw Unicode glyphs (`✕`, `✓`, `⚠`, `●`, `○`) standing in for UI icons.
