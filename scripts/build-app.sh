#!/usr/bin/env bash
# Builds Spire.app into build/.
# Usage: scripts/build-app.sh [debug|release]
# Set SPIRE_SIGN_IDENTITY to a signing identity name to keep macOS permissions
# between builds. Without it the app is signed ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."

config="${1:-debug}"
swift build -c "$config" --product Spire
bin="$(swift build -c "$config" --show-bin-path)/Spire"

app="build/Spire.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/Spire"
cp Resources/Info.plist "$app/Contents/Info.plist"

codesign --force --sign "${SPIRE_SIGN_IDENTITY:--}" "$app"
echo "Built $app"
