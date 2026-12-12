# Sigil design guide — "looks like Apple made it"

Goal: calm, minimal, native. Content (the user's drawings and their actions) is the
only thing with visual weight. If a decoration doesn't help someone understand or act,
remove it. Reference apps: System Settings, Notes, Shortcuts, Freeform, Finder.

## Colour — "colour lives in icons and ink, never in text"
Like System Settings, Shortcuts and Reminders: vivid where it identifies things,
calm everywhere you read.
- **Text**: only `Color.primary` / `.secondary` / `Theme.tertiary`. Never tinted.
- **Gesture colour**: each gesture has a colour from Apple's system palette
  (`Theme.palette`, `Theme.tint(gesture.hue)`; red, orange, yellow, green, mint, teal,
  cyan, blue, indigo, purple, pink — they adapt to Light/Dark). Used for: its ink
  (InkCanvas does this), its glyph tile background `Theme.tint(h).opacity(0.14)`
  (hover 0.20, selected 0.24), the result checkmark. Users pick it with `HueSwatches`.
- **Icon tiles** (`IconTile(symbol:color:size:)`, white symbol on a coloured rounded
  square with the system `.gradient`): sidebar items, Action Library rows, action-picker
  categories and tiles, the action line on cards/detail (small, 16–18 pt).
  Category colours: `Theme.categoryColor(category)` / `Theme.actionColor(action)`.
- **Accent** (`Color.accentColor`): interactive state only — primary button, selected
  filter chip (filled accent, white text), selection highlight, focus, links.
- Semantic only when meaning requires it: `.orange` warning, `.red` destructive/error,
  `.green` small on/granted status dot.
- NEVER: hard-coded RGB, `Color.white/black.opacity(...)` for UI fills/text (breaks Light
  mode — use `Color.primary.opacity(...)`), neon, vignettes, coloured glows/shadows.
  (White is fine for symbols on IconTiles; black only for the neutral ink halo.)
- App supports Light and Dark (Settings ▸ Appearance; default Dark).

## Interaction (make it feel alive, Apple-style)
- Hover: cards/rows get a slightly stronger fill and the glyph tile tint deepens; glyphs
  replay their stroke on hover.
- Press: `.opacity(0.85)` / `.scaleEffect(0.98)` max — subtle.
- Selection: filter chips and picker tiles animate with `matchedGeometryEffect` or
  `Theme.spring`; selected = accent.
- Success: result checkmark uses `.symbolEffect(.bounce)` once (already in ResultBadge).
- Toggling a gesture on/off dims its tile (opacity 0.45) with a smooth transition.

## Type
- SF Pro (system font) only. No `.rounded` design, no letter-spacing tricks, no ALL CAPS.
- Use text styles: `.largeTitle` (page titles, weight .bold), `.title2/.title3` (hero name),
  `.headline` (section headers, sentence case), `.body` (13 pt), `.subheadline`/`.callout`
  for secondary, `.caption` for meta. Secondary information = `.secondary` colour, not smaller+lighter+tinted.
- Text that can be long (names, action titles, app names) → `.lineLimit(1)` +
  `.truncationMode(.tail)`; keycaps `.fixedSize()`.

## Layout & surfaces
- 8-pt grid; page padding 24–28; section spacing 24; inside a group 12.
- Groups/cards: `sigilCard` (fill only, radius ≤ 10, no outline). Prefer native `Form`
  (.grouped), `List`, `GroupBox`, `LabeledContent`, `Divider` where they fit.
- No nested cards (a card inside a card). No borders around images/glyph tiles —
  a glyph sits on `Theme.panel` with radius 8.
- Sidebar: native `List(.sidebar)` look, no custom fills.

## Controls
- Prefer native controls: `Button` with `.bordered` / `.borderedProminent` (or
  `SigilButtonStyle`, which now mimics them), `Toggle` (`.switch`, `.controlSize(.small)`
  in rows), `Picker(.segmented)`, `.searchable`, `Menu`.
- One prominent button per view (the primary action). Others are bordered/plain.
- Toolbar: plain toolbar items + a native `Toggle` for Active/Paused — no coloured pills.

## Motion
- `Theme.spring` (= .smooth 0.25 s). Fades and gentle moves only. No bounce,
  no scale-up on hover, no hover "lift", no pulsing. Hover = subtle background change.
- Respect `accessibilityReduceMotion`.

## Ink & glow
- Solid single stroke in the accent colour. Stroke replay on hover is fine.
- Glow is NEUTRAL only: a soft black, blurred, low-opacity halo behind the ink
  (InkCanvas `glow`, default 1; GlyphView 0.8; screen overlay 1.6). It works on any
  background — depth on light, a quiet lift on dark, legibility over screen content.
- Never a coloured glow. Surfaces may use one soft neutral shadow
  (`.black.opacity(0.18)`, radius ≈ 8, y 2) sparingly for depth.

## Copy
- Short, plain, sentence case. No exclamation marks, no emoji, no marketing tone
  inside the app ("Draw it. Done." only in onboarding is fine).
