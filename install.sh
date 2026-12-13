#!/bin/zsh
# Install Lectern on macOS 15+.
#
# Works either from a cloned checkout:
#   ./install.sh
# or directly from GitHub:
#   curl -fsSL https://raw.githubusercontent.com/neelbangera/lectern/main/install.sh | zsh
#
# Options:
#   --prefix <dir>   Install directory (default: /Applications, falls back to ~/Applications)
#   --skip-deps      Accepted for backwards compatibility (no external tools required)
#   --sign-local     Create a self-signed local certificate so keychain prompts stay approved
#   --repo <url>     Git repository URL when run outside a checkout
#   --ref <ref>      Git branch or tag to install when run outside a checkout (default: main)
set -euo pipefail

APP_DIR="/Applications"
SKIP_DEPS=0
SIGN_LOCAL=0
REPO_URL="${LECTERN_REPO_URL:-https://github.com/neelbangera/lectern.git}"
REPO_REF="${LECTERN_REPO_REF:-main}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix)
      if [[ $# -lt 2 ]]; then
        echo "error: --prefix requires a directory" >&2
        exit 2
      fi
      APP_DIR="$2"
      shift 2
      ;;
    --skip-deps)
      SKIP_DEPS=1
      shift
      ;;
    --sign-local)
      SIGN_LOCAL=1
      shift
      ;;
    --repo)
      REPO_URL="$2"
      shift 2
      ;;
    --ref)
      REPO_REF="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "error: unknown option: $1" >&2
      exit 2
      ;;
  esac
done

echo "==> Checking system requirements"
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "error: Lectern requires macOS 15 or newer." >&2
  exit 1
fi

MACOS_VERSION="$(sw_vers -productVersion)"
MACOS_MAJOR="${MACOS_VERSION%%.*}"
if (( MACOS_MAJOR < 15 )); then
  echo "error: Lectern requires macOS 15.0 or newer (found macOS $MACOS_VERSION)." >&2
  exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" != "arm64" ]]; then
  echo "Warning: Intel Mac detected ($ARCH). Playback and Leccap transcripts work, but local Parakeet temporary transcripts require Apple Silicon." >&2
fi

if ! command -v swift >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
  echo "error: Xcode Command Line Tools (swift and git) are required." >&2
  echo "Install them with:" >&2
  echo "  xcode-select --install" >&2
  echo "Then re-run this installer." >&2
  exit 1
fi

# No Homebrew or external CLI tools (ffmpeg/uv) are required:
# - Audio extraction/compression uses Apple's built-in AVFoundation & afconvert.
# - Local Parakeet transcription automatically downloads a SHA-256-verified standalone `uv` on first use.

# Locate checkout or clone into a temporary directory that is deleted on exit.
SOURCE_DIR=""
TMP_CLONE=""
cleanup() {
  if [[ -n "$TMP_CLONE" && -d "$TMP_CLONE" ]]; then
    rm -rf "$TMP_CLONE"
  fi
}
trap cleanup EXIT

SCRIPT_DIR="${0:A:h}"
if [[ -f "$SCRIPT_DIR/Package.swift" && -x "$SCRIPT_DIR/tools/build-app.sh" ]]; then
  SOURCE_DIR="$SCRIPT_DIR"
elif [[ -f "$PWD/Package.swift" && -x "$PWD/tools/build-app.sh" ]]; then
  SOURCE_DIR="$PWD"
else
  TMP_CLONE="$(mktemp -d /tmp/lectern-install.XXXXXX)"
  echo "==> Cloning Lectern ($REPO_REF) into temporary build folder"
  git clone --depth 1 --branch "$REPO_REF" "$REPO_URL" "$TMP_CLONE/lectern"
  SOURCE_DIR="$TMP_CLONE/lectern"
fi

cd "$SOURCE_DIR"

BUILD_ENV=()
if [[ "$SIGN_LOCAL" -eq 1 ]]; then
  echo "==> Setting up local signing certificate"
  tools/make-signing-cert.sh
  BUILD_ENV+=(LECTERN_SIGNING_IDENTITY="Lectern Local Signing")
fi

echo "==> Building Lectern (first build compiles GRDB and takes a few minutes)"
env "${BUILD_ENV[@]}" tools/build-app.sh release --clean-release --install --app-dir "$APP_DIR"

INSTALLED_PATH="$APP_DIR/Lectern.app"
if [[ ! -d "$INSTALLED_PATH" && -d "$HOME/Applications/Lectern.app" ]]; then
  INSTALLED_PATH="$HOME/Applications/Lectern.app"
fi

cat <<EOF

Lectern is installed at:
  $INSTALLED_PATH

Your personal data is stored strictly outside this repository:
  ~/Library/Application Support/Lectern/   (database, credentials, transcripts, quizzes)
  ~/Library/Caches/Lectern/                (temporary video cache)

Next steps:
  1. Launch Lectern:  open "$INSTALLED_PATH"
  2. Sign in with your UMich account and pick your courses.
  3. (Optional) Connect Google Drive slides in Settings -> Accounts (see docs/SETUP.md).
  4. (Optional) Install LibreOffice (https://www.libreoffice.org) if you need .pptx slide conversion.
  5. (Optional) Install Claude Code for in-player lecture questions.
EOF
