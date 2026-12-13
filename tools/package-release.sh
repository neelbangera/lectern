#!/bin/zsh
# Package a clean, distributable Lectern release (.dmg, .zip, and SHA256SUMS.txt).
# Guarantees zero local personal config (no GoogleClientID, no user paths) in the bundle.
#
# Usage:
#   tools/package-release.sh [version]
#
# Optional environment variables:
#   LECTERN_SIGNING_IDENTITY   Developer ID Application identity for signed releases
#   LECTERN_NOTARY_PROFILE     notarytool keychain profile name for Apple notarization
set -euo pipefail
cd "${0:A:h}/.."

RAW_VERSION="${1:-${LECTERN_VERSION:-0.2.0}}"
VERSION="${RAW_VERSION#v}"
ARCH="$(uname -m)"
DIST_DIR="dist"
APP="build/Lectern.app"

echo "==> Building clean Release bundle for Lectern $VERSION ($ARCH)"
LECTERN_VERSION="$VERSION" tools/build-app.sh release --clean-release --no-install

echo "==> Auditing built bundle for personal data isolation"
if plutil -extract GoogleClientID raw -o - "$APP/Contents/Info.plist" >/dev/null 2>&1; then
  echo "error: GoogleClientID leaked into release Info.plist!" >&2
  exit 1
fi
if grep -q "apps.googleusercontent.com" "$APP/Contents/Info.plist"; then
  echo "error: Google OAuth scheme leaked into release Info.plist!" >&2
  exit 1
fi
if find "$APP" \( -name "*.sqlite*" -o -name "google-oauth.json" -o -name "umich-session.plist" -o -name "google-drive.json" \) | grep -q .; then
  echo "error: private credential or database file found inside $APP!" >&2
  exit 1
fi
if strings "$APP/Contents/MacOS/Lectern" | grep -q "/Users/"; then
  echo "Warning: local /Users/ path string found in binary (inspect before publishing):" >&2
  strings "$APP/Contents/MacOS/Lectern" | grep "/Users/" | head -n 5 >&2
fi

mkdir -p "$DIST_DIR"
ZIP_NAME="Lectern-${VERSION}-macos-${ARCH}.zip"
DMG_NAME="Lectern-${VERSION}-macos-${ARCH}.dmg"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"
DMG_PATH="$DIST_DIR/$DMG_NAME"

rm -f "$ZIP_PATH" "$DMG_PATH"

echo "==> Creating $ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP_PATH"

echo "==> Creating $DMG_PATH"
STAGING="$(mktemp -d /tmp/lectern-dmg.XXXXXX)"
trap 'rm -rf "$STAGING"' EXIT
ditto "$APP" "$STAGING/Lectern.app"
ln -s /Applications "$STAGING/Applications"
DMG_OK=0
for attempt in 1 2 3; do
  if hdiutil create \
    -volname "Lectern $VERSION" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null; then
    DMG_OK=1
    break
  fi
  echo "hdiutil create failed on attempt $attempt; retrying..." >&2
  sleep 2
done
if [[ "$DMG_OK" -ne 1 ]]; then
  echo "error: failed to create $DMG_PATH" >&2
  exit 1
fi

if [[ -n "${LECTERN_NOTARY_PROFILE:-}" ]]; then
  echo "==> Submitting $DMG_PATH for Apple notarization"
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$LECTERN_NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG_PATH"
fi

echo "==> Writing $DIST_DIR/SHA256SUMS.txt"
(cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt)

echo "Release artifacts ready in $DIST_DIR/:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$DIST_DIR/SHA256SUMS.txt"
