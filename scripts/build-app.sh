#!/bin/bash
# Builds BRB.app into ./build. Pass --install to copy it to ~/Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")/.."

# Universal binary: runs on Apple silicon and Intel Macs.
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)/BRB"

APP="build/BRB.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BRB"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Ad-hoc signature so camera / Touch ID / login-item APIs behave.
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  pkill -x BRB 2>/dev/null || true
  rm -rf "$HOME/Applications/BRB.app"
  # The app used to be called PlugGuard.
  pkill -x PlugGuard 2>/dev/null || true
  rm -rf "$HOME/Applications/PlugGuard.app"
  cp -R "$APP" "$HOME/Applications/"
  open "$HOME/Applications/BRB.app"
  echo "Installed to ~/Applications/BRB.app and launched"
fi
