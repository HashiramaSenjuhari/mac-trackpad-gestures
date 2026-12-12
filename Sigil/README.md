# Sigil

Draw a shape on your trackpad, run an action.

Hold **⌥**, draw a shape with one finger, release. Sigil recognises the gesture
you drew and runs the action you attached to it: open an app, a URL or a file,
run a Shortcut, or send a keyboard shortcut. It lives in the menu bar, works
fully offline, and keeps everything on your Mac.

Requires macOS 14 (Sonoma) or later.

## Features

- **Gesture library** - create, rename, reorder, enable/disable and delete
  gestures. Each gesture holds several recorded samples, so recognition adapts
  to how you actually draw.
- **Live ink recorder** - record samples with a live preview of your stroke and
  a consistency indicator, plus a warning when a new gesture looks too similar
  to an existing one.
- **Full-screen ink overlay** - while you draw, a click-through overlay shows
  your stroke glowing on screen and then the matched gesture and confidence.
- **Action picker** - choose what a gesture does, by category:
  - Apps - open any installed application
  - Web - open a URL (http/https)
  - Files - open a file or folder
  - Shortcuts - run a macOS Shortcut by name
  - System - common system actions (via keyboard shortcuts)
  - Keyboard - send any key combination
- **Practice mode** - recognise and show results without running anything.
- **Menu-bar app** that can also show in the Dock (toggle in Settings).

## Install

1. Download `Sigil-<version>.dmg` (from a release or the CI artifact
   `sigil-dmg`).
2. Open the DMG and drag **Sigil** to **Applications**.
3. Launch Sigil.

**Gatekeeper and ad-hoc builds.** Builds that are not signed with a Developer ID
and notarized (for example, anything you build yourself without `SIGN_ID`) are
blocked on first launch. Either right-click the app and choose **Open**, then
confirm, or remove the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Sigil.app
```

Notarized releases open normally. See [SECURITY.md](SECURITY.md) for how to
verify a download.

## Permissions

| Permission | Needed for | Notes |
| --- | --- | --- |
| Trackpad input | Reading your drawing | No permission prompt. |
| Accessibility | Actions that send **keyboard shortcuts** | Only requested when you use such an action. Grant it in System Settings > Privacy & Security > Accessibility. |

Opening apps, URLs and files and running Shortcuts need no special permission.
Sigil never asks for network, camera, microphone, contacts or disk access.

## Usage

1. Make sure Sigil is enabled (menu-bar icon).
2. **Hold ⌥** (configurable in Settings: ⌥, ⌃⌥ or fn).
3. **Draw** your shape on the trackpad with one finger.
4. **Release** the trigger key. The recognised gesture runs.

Turn on **Practice mode** to rehearse: Sigil shows what it recognised, with a
confidence value, without running the action. The **Sensitivity** setting trades
strictness for tolerance.

## Building

Needs macOS 14+ and Xcode (or the Command Line Tools) with Swift 5.9+.

```sh
./scripts/build.sh            # native arch -> dist/Sigil.app, dist/Sigil-<version>.dmg (+ .sha256)
UNIVERSAL=1 ./scripts/build.sh  # arm64 + x86_64
swift test                    # unit tests (SigilCore)
```

Without `SIGN_ID` the app is signed ad-hoc (with the hardened runtime).

### Signing and notarization

```sh
# Once: store notarization credentials in the keychain
xcrun notarytool store-credentials sigil-notary \
    --apple-id you@example.com --team-id TEAMID --password <app-specific-password>

# Every release
SIGN_ID="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE=sigil-notary \
UNIVERSAL=1 ./scripts/build.sh
```

With `NOTARY_PROFILE` set, the script submits the DMG, waits, staples the ticket
and runs `spctl --assess`. The version comes from the `VERSION` file; the build
number is the git commit count.

For development you can run the app with demo data and a specific screen:
`SIGIL_DEMO=1 SIGIL_DEMO_SCREEN=main|recorder|picker|settings|overlay`. Demo mode
uses a throwaway data folder and never touches your real gestures.

## Continuous integration

`.github/workflows/sigil.yml` builds, tests, packages and smoke-tests the app on
`macos-15`. The smoke test launches each demo screen and fails if the app
crashes. Artifacts: `sigil-dmg` (DMG + SHA-256), `sigil-screenshots`,
`sigil-logs` (app logs and any crash reports).

## Project layout

```
Package.swift
VERSION
Resources/     Info.plist template, entitlements
scripts/       build.sh, make-icon.swift
Sources/SigilCore/   gesture models, recogniser, store, validation (Foundation only)
Sources/Sigil/       app: engine (touch input, actions), UI (SwiftUI)
Tests/SigilCoreTests/
```

## Limitations

- Sigil reads raw touches through Apple's **private** `MultitouchSupport`
  framework. It can change or break in any macOS update.
- Only the **built-in trackpad** is supported (no Magic Trackpad or mice).
- Accessibility grants are tied to the code signature: **re-signing an ad-hoc
  build resets the grant**, and you must re-enable it. Developer ID builds keep
  it across updates.
- Because of the private framework, Sigil cannot be distributed on the Mac App
  Store.

See [SECURITY.md](SECURITY.md) for the security model.
