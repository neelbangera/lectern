#!/bin/zsh
# Build Lectern and wrap the binary in a minimal Lectern.app bundle.
# Only Command Line Tools are installed (no Xcode), so the bundle is made by hand
# and signed ad hoc.
#
# Usage: tools/build-app.sh [debug|release]   (default: release)
# Output: build/Lectern.app, copied to /Applications from the main checkout
set -euo pipefail
cd "${0:A:h}/.."

CONFIG="${1:-release}"
swift build -c "$CONFIG" --product Lectern
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
BIN="$BIN_DIR/Lectern"

APP="build/Lectern.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Lectern"
# SwiftPM resources, such as the word-frequency list. The bundle must exist:
# skipping it would crash at runtime, not here.
cp -R "$BIN_DIR/Lectern_LecternTranscripts.bundle" "$APP/Contents/Resources/"
# The Parakeet helper for temporary transcripts, run with `uv run` from here.
mkdir -p "$APP/Contents/Resources/parakeet"
cp tools/parakeet/transcribe.py "$APP/Contents/Resources/parakeet/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Lectern</string>
  <key>CFBundleDisplayName</key><string>Lectern</string>
  <key>CFBundleIdentifier</key><string>com.neelbangera.lectern</string>
  <key>CFBundleExecutable</key><string>Lectern</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Google sign-in. The client ID stays out of git: it comes from the ignored config,
# at an absolute path because media/ is absent from worktrees. The app reads it from
# this Info.plist, so it never needs access to ~/Documents.
GOOGLE_CONFIG="$HOME/Documents/lectern/media/dev/google-oauth.json"
GOOGLE_ID="$(plutil -extract clientId raw -o - "$GOOGLE_CONFIG" 2>/dev/null || true)"
if [[ "$GOOGLE_ID" =~ '^[a-z0-9-]+\.apps\.googleusercontent\.com$' ]]; then
  GOOGLE_SCHEME="com.googleusercontent.apps.${GOOGLE_ID%.apps.googleusercontent.com}"
  plutil -insert GoogleClientID -string "$GOOGLE_ID" "$APP/Contents/Info.plist"
  plutil -insert CFBundleURLTypes -json "[{\"CFBundleURLName\":\"Google sign-in\",\"CFBundleURLSchemes\":[\"$GOOGLE_SCHEME\"]}]" "$APP/Contents/Info.plist"
else
  echo "No valid client ID in $GOOGLE_CONFIG; Google sign-in won't work in this build." >&2
fi

codesign --force --sign - "$APP"
echo "Built $APP"

# The owner opens Lectern from /Applications, so keep that copy current. Only the
# main checkout installs; worktree builds stay in their own build/ folder.
if [[ "$PWD" == "$HOME/Documents/lectern" ]]; then
  pkill -x Lectern 2>/dev/null || true
  rm -rf /Applications/Lectern.app
  ditto "$APP" /Applications/Lectern.app
  echo "Installed /Applications/Lectern.app"
fi
