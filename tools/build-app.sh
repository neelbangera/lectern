#!/bin/zsh
# Build Lectern and wrap the binary in a minimal Lectern.app bundle.
# Only Command Line Tools are installed (no Xcode), so the bundle is made by hand
# and signed ad hoc.
#
# Usage: tools/build-app.sh [debug|release]   (default: release)
# Output: build/Lectern.app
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

codesign --force --sign - "$APP"
echo "Built $APP"
