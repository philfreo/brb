#!/bin/bash
# Builds PlugGuard.app into ./build. Pass --install to copy it to ~/Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")/.."

# Universal binary: runs on Apple silicon and Intel Macs.
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)/PlugGuard"

APP="build/PlugGuard.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PlugGuard"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Ad-hoc signature so camera / Touch ID / login-item APIs behave.
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  pkill -x PlugGuard 2>/dev/null || true
  rm -rf "$HOME/Applications/PlugGuard.app"
  cp -R "$APP" "$HOME/Applications/"
  open "$HOME/Applications/PlugGuard.app"
  echo "Installed to ~/Applications/PlugGuard.app and launched"
fi
