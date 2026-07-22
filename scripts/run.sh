#!/usr/bin/env bash
# Builds PitchWingman (debug), wraps it into PitchWingman.app, and launches it.
#
# NOTE: first launch will prompt for microphone and screen-recording
# permissions. Screen Recording in particular requires the user to toggle
# it on for PitchWingman in System Settings > Privacy & Security > Screen
# Recording, then the app must be QUIT and RELAUNCHED (via this script, or
# by re-opening PitchWingman.app) for the grant to take effect — macOS does
# not apply a fresh Screen Recording grant to an already-running process.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

echo "==> swift build (debug)"
swift build

echo "==> Assembling PitchWingman.app"
bash "${SCRIPT_DIR}/make-app.sh" debug

echo "==> Launching PitchWingman.app"
open "${REPO_ROOT}/PitchWingman.app"
