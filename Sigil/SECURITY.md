# Sigil security

## What Sigil does

Sigil reads raw trackpad touches while you hold a trigger key, matches the drawn
shape against your saved gestures, and runs the associated action. This document
describes what it can and cannot do, and how to verify what you install.

## Threat model

Assets: your gesture data, your Accessibility grant, and the integrity of the
actions Sigil can trigger. Main risks: a tampered download, a malformed or
malicious data file, an action that executes unintended code, and abuse of the
Accessibility permission.

## Controls

- **No network, no telemetry.** Sigil makes no network connections itself and
  contains no analytics or update checker. (Opening a `http/https` URL hands it
  to your default browser.)
- **No shell.** There is no `/bin/sh -c`, no `osascript`, no string-built
  commands. Subprocesses are limited to three fixed system binaries, each run
  with an argument vector (never parsed by a shell): `/usr/bin/shortcuts`
  (`run <name>` / `list` — the shortcut name is a single argv element),
  `/usr/bin/pmset displaysleepnow` (Sleep Display) and Mission Control's own
  binary with argument `1` (Show Desktop), and `/usr/bin/tccutil reset
  Accessibility io.github.hashiramasenjuhari.sigil` — only when the user clicks
  "Already on? Fix it", and only ever for Sigil's own bundle ID.
- **Stable signing.** CI signs every build with the same self-signed identity
  (stored as encrypted repository secrets, imported into a throwaway keychain),
  so macOS keeps Sigil's Accessibility permission across updates. It does not
  replace Developer ID + notarization for Gatekeeper.
- **URL allow-list.** Only `http` and `https` URLs with a host are accepted; other
  schemes (`file:`, `javascript:`, custom handlers) are rejected when saving and
  when loading.
- **Apps and files** are opened through `NSWorkspace`; app paths must be `.app`
  bundles.
- **Data at rest.** Gestures are stored as JSON in
  `~/Library/Application Support/Sigil` (directory `0700`, file `0600`), written
  atomically so a crash cannot leave a half-written file.
- **Corrupt-file handling.** An unreadable `gestures.json` is renamed aside to
  `gestures-unreadable-<timestamp>.json` and Sigil starts empty with a warning. If
  the rename fails, the store goes read-only rather than overwriting your data.
- **Input validation on load.** Names are length-limited, samples with too few or
  non-finite points are dropped, and every action is re-validated; invalid
  actions become "do nothing".
- **Hardened runtime.** Release builds are signed with `--options runtime` and no
  entitlement exceptions (`Resources/Sigil.entitlements` is empty): no JIT, no
  unsigned memory, no library-validation bypass.
- **Signed, notarized, stapled releases.** The release path signs with a
  Developer ID certificate, notarizes the DMG with Apple and staples the ticket
  (`scripts/build.sh` with `SIGN_ID` and `NOTARY_PROFILE`).
- **Checksums.** Every DMG ships with a SHA-256 file.

## Why Sigil is not sandboxed

The App Sandbox is incompatible with what the app is for:

- it loads the private `MultitouchSupport.framework` to read raw touches;
- it posts synthetic keyboard events (`CGEvent`) for keyboard-shortcut actions;
- it launches arbitrary user-chosen apps, files and Shortcuts.

Instead, Sigil minimises its own surface: no network, no shell, fixed subprocess,
validated inputs, owner-only data files, and the hardened runtime.

## Private API risk

`MultitouchSupport` is undocumented and can change or disappear in any macOS
release, causing Sigil to stop receiving touches. It is loaded dynamically
(`dlopen`), so a missing or changed framework degrades to "trackpad unavailable"
rather than a crash. The framework only yields touch coordinates; Sigil reads no
keystrokes and no screen content.

## Accessibility scope

Accessibility is requested only for actions that send keyboard shortcuts. Sigil
uses it solely to post the key events you configured. It does not read other
apps' UI or keystrokes. You can revoke it at any time in System Settings >
Privacy & Security > Accessibility; everything except keyboard-shortcut actions
keeps working. Note that Sigil detects whether the trigger modifier is held, which
does not require this permission.

## Reporting a vulnerability

Please report privately, not in a public issue: use GitHub's "Report a
vulnerability" (Security tab) on the repository
`HashiramaSenjuhari/mac-trackpad-gestures`, or contact the maintainer directly.
Include the Sigil version (Settings ▸ bottom, or the `VERSION` file), macOS version and reproduction
steps.

## Verifying a download

```sh
# 1. Checksum (run in the folder holding both files)
shasum -a 256 -c Sigil-<version>.dmg.sha256

# 2. Gatekeeper / notarization (Developer ID releases)
spctl --assess --type open --context context:primary-signature -v Sigil-<version>.dmg
xcrun stapler validate Sigil-<version>.dmg

# 3. After installing: signature details
codesign --verify --strict --verbose=2 /Applications/Sigil.app
codesign -dv --verbose=4 /Applications/Sigil.app
```

Check that `Authority=` shows your expected Developer ID, `flags` includes
`runtime`, and the identifier is `io.github.hashiramasenjuhari.sigil`. Ad-hoc
builds show `Signature=adhoc` and will not pass `spctl`; build those yourself
from source if you want to trust them.
