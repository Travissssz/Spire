#!/usr/bin/env bash
# Builds MyTab.app into build/.
# Usage: scripts/build-app.sh [debug|release]
# Set MYTAB_SIGN_IDENTITY to a signing identity name to keep macOS permissions
# between builds. Without it the app is signed ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."

config="${1:-debug}"
swift build -c "$config" --product MyTab
bin="$(swift build -c "$config" --show-bin-path)/MyTab"

app="build/MyTab.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/MyTab"
cp Resources/Info.plist "$app/Contents/Info.plist"

codesign --force --sign "${MYTAB_SIGN_IDENTITY:--}" "$app"
echo "Built $app"
