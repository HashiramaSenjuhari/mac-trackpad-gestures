#!/usr/bin/env bash
# Build, bundle, sign and (optionally) notarize Sigil.
#
# Environment:
#   UNIVERSAL=1          build arm64 + x86_64
#   SIGN_ID="Developer ID Application: Name (TEAMID)"   sign with this identity
#                        (unset => ad-hoc signature, fine for local use)
#   NOTARY_PROFILE=name  notarytool keychain profile; submits + staples the DMG
#                        (requires SIGN_ID)
set -euo pipefail

say() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

cd "$(dirname "$0")/.."
ROOT="$PWD"
DIST="$ROOT/dist"

[[ "$(uname -s)" == "Darwin" ]] || die "this script must run on macOS"
[[ -f VERSION ]] || die "VERSION file missing"
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
[[ -n "$VERSION" ]] || die "VERSION is empty"
if [[ -n "${NOTARY_PROFILE:-}" && -z "${SIGN_ID:-}" ]]; then
    die "NOTARY_PROFILE requires SIGN_ID (Developer ID signature)"
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

say "Sigil $VERSION (build $BUILD)"

# --- 1. compile --------------------------------------------------------------
ARCH_FLAGS=()
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
    say "Building release (universal: arm64 + x86_64)"
else
    say "Building release (native arch)"
fi
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"
BIN="$BIN_DIR/Sigil"
[[ -x "$BIN" ]] || die "binary not found at $BIN"
say "Binary: $BIN"

# --- 2. assemble the .app -----------------------------------------------------
APP="$DIST/Sigil.app"
say "Assembling $APP"
rm -rf "$APP" "$DIST/Sigil-$VERSION.dmg" "$DIST/Sigil-$VERSION.dmg.sha256"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Sigil"
chmod 755 "$APP/Contents/MacOS/Sigil"

sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD/g" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# --- 3. icon ------------------------------------------------------------------
say "Rendering icon"
ICON_PNG="$WORK/icon-1024.png"
swift scripts/make-icon.swift "$ICON_PNG"
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
make_icon() { # <pixels> <name>
    sips -z "$1" "$1" "$ICON_PNG" --out "$ICONSET/$2" >/dev/null
}
make_icon 16   icon_16x16.png
make_icon 32   icon_16x16@2x.png
make_icon 32   icon_32x32.png
make_icon 64   icon_32x32@2x.png
make_icon 128  icon_128x128.png
make_icon 256  icon_128x128@2x.png
make_icon 256  icon_256x256.png
make_icon 512  icon_256x256@2x.png
make_icon 512  icon_512x512.png
cp "$ICON_PNG" "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# --- 4. sign the app ------------------------------------------------------------
ENTITLEMENTS="$ROOT/Resources/Sigil.entitlements"
if [[ -n "${SIGN_ID:-}" ]]; then
    # SIGN_TIMESTAMP=0 for self-signed identities (Apple's timestamp service is for Developer ID).
    TS_FLAG="--timestamp"
    if [[ "${SIGN_TIMESTAMP:-1}" == "0" ]]; then TS_FLAG="--timestamp=none"; fi
    say "Signing app with: $SIGN_ID (hardened runtime, $TS_FLAG)"
    codesign --force --options runtime "$TS_FLAG" \
        --entitlements "$ENTITLEMENTS" --sign "$SIGN_ID" "$APP"
else
    say "Signing app ad-hoc (hardened runtime) - set SIGN_ID for distribution"
    codesign --force --options runtime \
        --entitlements "$ENTITLEMENTS" --sign - "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

# --- 5. DMG ----------------------------------------------------------------------
DMG="$DIST/Sigil-$VERSION.dmg"
say "Creating $DMG"
STAGE="$WORK/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/Sigil.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Sigil" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null

if [[ -n "${SIGN_ID:-}" ]]; then
    say "Signing DMG"
    codesign --force "$TS_FLAG" --sign "$SIGN_ID" "$DMG"
    codesign --verify --verbose=2 "$DMG"
fi

# --- 6. notarize -----------------------------------------------------------------
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    say "Submitting to Apple notary service (profile: $NOTARY_PROFILE)"
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    say "Stapling"
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
    say "Gatekeeper assessment"
    spctl --assess --type open --context context:primary-signature -v "$DMG"
else
    say "Skipping notarization (NOTARY_PROFILE not set)"
fi

# --- 7. checksum -------------------------------------------------------------------
( cd "$DIST" && shasum -a 256 "Sigil-$VERSION.dmg" > "Sigil-$VERSION.dmg.sha256" )

say "Done"
echo "  app:      $APP"
echo "  dmg:      $DMG"
echo "  checksum: $(cat "$DIST/Sigil-$VERSION.dmg.sha256")"
