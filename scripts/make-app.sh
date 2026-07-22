#!/usr/bin/env bash
# Assembles PitchWingman.app from an already-built SwiftPM product and
# ad-hoc codesigns it with entitlements so macOS grants mic/screen/speech
# permission prompts (a bare `swift run` binary cannot get these).
#
# Usage: scripts/make-app.sh [debug|release]   (default: debug)

set -euo pipefail

CONFIG="${1:-debug}"
if [[ "$CONFIG" != "debug" && "$CONFIG" != "release" ]]; then
	echo "error: config must be 'debug' or 'release' (got '$CONFIG')" >&2
	exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

BUILD_DIR=".build/${CONFIG}"
BINARY="${BUILD_DIR}/PitchWingman"
APP_NAME="PitchWingman.app"
APP_DIR="${REPO_ROOT}/${APP_NAME}"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
RESOURCES_DIR="${APP_DIR}/Contents/Resources"

echo "==> Building app bundle (${CONFIG}) at ${APP_DIR}"

if [[ ! -f "$BINARY" ]]; then
	echo "error: built binary not found at ${BINARY}" >&2
	echo "       run 'swift build' (or 'swift build -c release') first." >&2
	exit 1
fi

echo "==> Cleaning any previous ${APP_NAME}"
rm -rf "$APP_DIR"

echo "==> Creating bundle structure"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

echo "==> Copying executable: ${BINARY} -> ${MACOS_DIR}/PitchWingman"
cp "$BINARY" "${MACOS_DIR}/PitchWingman"
chmod +x "${MACOS_DIR}/PitchWingman"

# NOTE: We deliberately do NOT copy the SwiftPM resource .bundle into the app.
# The generated Bundle.module accessor resolves deck.json from the absolute
# .build path (its fallback), which exists on this machine. A resource .bundle
# has no Info.plist, so codesign rejects it ("bundle format unrecognized") and
# leaves the app with a broken/entitlement-less signature — which breaks mic
# and screen-recording permissions. Keeping it out lets codesign succeed cleanly.
echo "==> Skipping resource-bundle copy (Bundle.module loads deck.json from .build; keeps codesign clean)"

echo "==> Copying Info.plist"
cp "${SCRIPT_DIR}/Info.plist" "${APP_DIR}/Contents/Info.plist"

echo "==> Ad-hoc codesigning with entitlements"
codesign --force --deep --sign - \
	--entitlements "${SCRIPT_DIR}/PitchWingman.entitlements" \
	"$APP_DIR"

echo "==> Done."
echo "==> App bundle: ${APP_DIR}"
