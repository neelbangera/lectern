#!/bin/zsh
# Build Lectern and wrap the binary in a Lectern.app bundle.
# Only Command Line Tools are required (no full Xcode needed), so the bundle is
# assembled by hand and signed with LECTERN_SIGNING_IDENTITY, the local
# "Lectern Local Signing" certificate (for local builds), or ad hoc.
#
# Usage:
#   tools/build-app.sh [debug|release] [--install] [--no-install] [--clean-release] [--app-dir <dir>]
#
# Options:
#   debug | release    Swift build configuration (default: release)
#   --install          Install build/Lectern.app into /Applications (or --app-dir)
#   --no-install       Do not copy to /Applications
#   --clean-release    Distributable build: never read local files or dev
#                      signing certs, and do not install (keeps built-in public
#                      Google iOS OAuth client ID)
#   --app-dir <dir>    Target Applications directory for --install (default: /Applications)
set -euo pipefail
cd "${0:A:h}/.."

CONFIG="release"
INSTALL_MODE="auto"
CLEAN_RELEASE=0
APP_DIR="/Applications"

while [[ $# -gt 0 ]]; do
  case "$1" in
    debug|release)
      CONFIG="$1"
      shift
      ;;
    --install)
      INSTALL_MODE="yes"
      shift
      ;;
    --no-install)
      INSTALL_MODE="no"
      shift
      ;;
    --clean-release)
      CLEAN_RELEASE=1
      if [[ "$INSTALL_MODE" == "auto" ]]; then
        INSTALL_MODE="no"
      fi
      shift
      ;;
    --app-dir)
      if [[ $# -lt 2 ]]; then
        echo "error: --app-dir requires a directory argument" >&2
        exit 2
      fi
      APP_DIR="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "error: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

VERSION="${LECTERN_VERSION:-0.3.0}"
BUILD_NUMBER="${LECTERN_BUILD_NUMBER:-1}"
BUNDLE_ID="${LECTERN_BUNDLE_ID:-com.neelbangera.lectern}"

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

# The app icon, drawn by tools/make-app-icon.swift.
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Lectern</string>
  <key>CFBundleDisplayName</key><string>Lectern</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>Lectern</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Built-in public Google iOS OAuth client ID (PKCE, no client secret).
# Allows Google Drive slide sync to work out of the box in release builds;
# users can still override it with their own client ID in Settings.
DEFAULT_GOOGLE_CLIENT_ID="202219746848-bse3nci0hhctipab54615k0o47gigvs1.apps.googleusercontent.com"
GOOGLE_ID="${LECTERN_GOOGLE_CLIENT_ID:-}"

if [[ -z "$GOOGLE_ID" && "$CLEAN_RELEASE" -eq 0 ]]; then
  GOOGLE_CONFIG=""
  for candidate in \
    "${LECTERN_GOOGLE_OAUTH_CONFIG:-}" \
    "$HOME/Library/Application Support/Lectern/config/google-oauth.json" \
    "$PWD/media/dev/google-oauth.json" \
    "$HOME/Documents/lectern/media/dev/google-oauth.json"; do
    if [[ -n "$candidate" && -f "$candidate" ]]; then
      GOOGLE_CONFIG="$candidate"
      break
    fi
  done

  if [[ -n "$GOOGLE_CONFIG" ]]; then
    GOOGLE_ID="$(plutil -extract clientId raw -o - "$GOOGLE_CONFIG" 2>/dev/null || true)"
  fi
fi

if [[ -z "$GOOGLE_ID" ]]; then
  GOOGLE_ID="$DEFAULT_GOOGLE_CLIENT_ID"
fi

if [[ "$GOOGLE_ID" =~ '^[a-z0-9-]+\.apps\.googleusercontent\.com$' ]]; then
  GOOGLE_SCHEME="com.googleusercontent.apps.${GOOGLE_ID%.apps.googleusercontent.com}"
  plutil -insert GoogleClientID -string "$GOOGLE_ID" "$APP/Contents/Info.plist"
  plutil -insert CFBundleURLTypes -json "[{\"CFBundleURLName\":\"Google sign-in\",\"CFBundleURLSchemes\":[\"$GOOGLE_SCHEME\"]}]" "$APP/Contents/Info.plist"
else
  echo "Note: Google clientId '$GOOGLE_ID' is invalid; configure Google Drive later in Settings." >&2
fi

# Code signing.
if [[ -n "${LECTERN_SIGNING_IDENTITY:-}" ]]; then
  if [[ "$LECTERN_SIGNING_IDENTITY" == Developer\ ID\ Application:* ]]; then
    codesign --force --deep --options runtime --timestamp --sign "$LECTERN_SIGNING_IDENTITY" "$APP"
  else
    codesign --force --sign "$LECTERN_SIGNING_IDENTITY" "$APP"
  fi
elif [[ "$CLEAN_RELEASE" -eq 1 ]]; then
  codesign --force --deep --sign - "$APP"
else
  LOCAL_SIGNING_IDENTITY="Lectern Local Signing"
  if security find-certificate -c "$LOCAL_SIGNING_IDENTITY" >/dev/null 2>&1; then
    codesign --force --sign "$LOCAL_SIGNING_IDENTITY" "$APP"
  else
    echo "Note: signing ad hoc (run tools/make-signing-cert.sh once to keep macOS keychain approvals across rebuilds)." >&2
    codesign --force --sign - "$APP"
  fi
fi

echo "Built $APP (version $VERSION, $CONFIG)"

# Install into Applications when requested, or automatically from the owner's
# main checkout so existing local dev workflow stays unchanged.
SHOULD_INSTALL=0
if [[ "$INSTALL_MODE" == "yes" ]]; then
  SHOULD_INSTALL=1
elif [[ "$INSTALL_MODE" == "auto" && "$PWD" == "$HOME/Documents/lectern" ]]; then
  SHOULD_INSTALL=1
fi

if [[ "$SHOULD_INSTALL" -eq 1 ]]; then
  if [[ ! -w "$APP_DIR" ]]; then
    if [[ "$APP_DIR" == "/Applications" ]]; then
      APP_DIR="$HOME/Applications"
      mkdir -p "$APP_DIR"
      echo "Note: /Applications is not writable; installing to $APP_DIR instead." >&2
    else
      mkdir -p "$APP_DIR"
    fi
  fi
  TARGET="$APP_DIR/Lectern.app"
  pkill -x Lectern 2>/dev/null || true
  rm -rf "$TARGET"
  ditto "$APP" "$TARGET"
  xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
  echo "Installed $TARGET"
fi
