#!/bin/zsh
# Build a debug Lectern.app and open it against a separate development database.
#
# Usage: tools/run-dev.sh [folder]
#   No folder: makes a new unique temporary folder and prints it.
#   A folder from an earlier run: opens the app on that database, so a relaunch skips onboarding.
#
# The app reads LECTERN_DEV_HOME and then uses stub sign-ins and fake sample courses, so a
# development run never touches ~/Library/Application Support/Lectern. Quit the app first
# (the script doesn't), since each run opens a new instance.
set -euo pipefail
cd "${0:A:h}/.."

DEV_HOME="${1:-$(mktemp -d -t lectern-dev)}"
mkdir -p "$DEV_HOME"
tools/build-app.sh debug
open -n --env "LECTERN_DEV_HOME=$DEV_HOME" build/Lectern.app
echo "Development folder: $DEV_HOME"
