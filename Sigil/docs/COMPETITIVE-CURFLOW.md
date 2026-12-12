# Sigil vs Curflow — design study and what we do better

Studied 2026-12-12 from curflow.app (site copy + the four app screenshots it publishes:
My Flows, Edit Flow, Gesture Library, Action Library).

## What Curflow is
Mouse/trackpad gesture launcher for macOS 14+: hold right-click (mouse) or ⌥ (trackpad) and
draw; a direction-based recogniser maps the shape to a "Flow" (gesture + app scope + action).
Paid ($9.99–29.99 one-time, 14-day trial). Requires Accessibility for everything.

## What they do well (we keep / match)
| Strength | Sigil |
|---|---|
| **Card grid of flows** — each card shows the gesture glyph, trigger chips, action + keycaps, on/off switch | Library grid view with animated glyph cards + keycaps |
| **Keycap chips** (⌘ + ⇧ + T) everywhere a shortcut appears | Same keycap component |
| **Per-app scope** (Global / Chrome / Finder…) with filter chips | `Gesture.scope` (bundle IDs) + filter chips; recogniser only considers gestures for the frontmost app |
| **Searchable, categorised action library** | ActionCatalog: 25 built-ins + Open/Quit specific app, website, file, Shortcuts, custom keys |
| **Logic preview** (Trigger → App → Action stepper) | "Sentence" summary: *Hold ⌥ · draw **T** · in **Safari** → **Open Terminal*** |
| Big "Active" power toggle | Status card + menu-bar toggle |
| Start (●) and end dots on glyphs | Start dot + animated stroke replay showing direction and stroke order |

## Where Curflow falls short (our opportunities)
1. **Shapes, not *your* handwriting.** Gestures come from a fixed library of ~direction-based
   shapes ("J Shape Rev", "K Shape Down"…); "Draw New" exists but recognition is about main
   direction. Users must memorise *their* names for *their* shapes.
   → **Sigil trains on the user's own samples** (3–8 per gesture, $P point-cloud, multi-stroke,
   any stroke order) — draw a real "T", "B", ✓, your initials.
2. **No feedback while learning.** No sample consistency, no confidence, no conflict warning.
   → Consistency meter, live confidence %, "looks like ‘T’ — may get mixed up" warning,
   **Practice mode** (recognise + show, don't run).
3. **Web-dashboard look.** Plus Jakarta Sans (Google font), Tailwind blue (#3B82F6) on
   #08090B, custom sidebar, dense 12-px text — reads like a web admin panel, not a Mac app.
   → Native SwiftUI: NavigationSplitView, SF Pro / SF Rounded, SF Symbols, system
   materials, standard Settings scene, menu-bar extra, keyboard shortcuts, VoiceOver labels.
4. **Static glyphs.** Thumbnails are flat polylines.
   → Glowing ink in each gesture's own hue, ghosted samples, hover-to-replay stroke animation.
5. **No on-screen ink.** (Not shown on their site.)
   → Full-screen click-through overlay draws your ink on screen as you draw, then a result
   badge (✓ name · 94%) — you *see* what the Mac saw.
6. **Accessibility required for everything.** → Sigil reads the trackpad without it; only
   keyboard-shortcut actions ask for Accessibility, and the picker badges those actions.
7. **Shortcut-centric actions** (AppleScript & sequences "coming soon").
   → Open/Quit a *specific* app, open website/file, run any Shortcuts.app shortcut today.
8. **Busy 3-column editor** (Activation 1/2, Simple/Advanced, category group).
   → Two calm steps: *Draw it* (live canvas) → *Name it & pick what it does*.
9. **Paid + trial.** → Free, open source, no account, notarizable DMG with checksums.

## Gaps we still have vs Curflow (honest)
- Mouse (right-click-drag) trigger — trackpad only for now.
- Repeat mode (click to repeat last action while holding the trigger).
- Action sequences (multiple actions per gesture).
- Polished marketing/onboarding video.

## Design decisions taken from this study
1. Library **grid of gesture cards** as the main view (list/grid toggle), with scope filter chips.
2. **Animated glyph** component: stroke draws on, start dot, hue glow; replays on hover.
3. **Keycap** component for every shortcut.
4. **Scope picker** (Everywhere / chosen apps with icons) in the detail view and creation flow.
5. **Starter templates** ("Start from a template": ✓ check, ○ circle, arrows, L, Z…) so a new
   user has working gestures in one click, then personalises by adding their own samples.
6. **First-run onboarding**: Welcome → "Try it" practice canvas → pick starters.
