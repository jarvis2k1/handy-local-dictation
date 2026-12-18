#!/usr/bin/env bash
# ============================================================================
#  sign-and-install.sh — sign the built Handy.app with the stable "Handy Dev"
#  identity and install it to /Applications. Safe to run after every rebuild;
#  the signature stays stable, so the Accessibility/Microphone grants persist.
#
#  Prerequisite: run ./setup-signing.sh once first.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"
CERT_NAME="Handy Dev"
APP="Handy/src-tauri/target/release/bundle/macos/Handy.app"

if ! security find-identity -v -p codesigning 2>/dev/null | grep -q "$CERT_NAME"; then
  echo "No '$CERT_NAME' identity. Run ./setup-signing.sh first."; exit 1
fi
[[ -d "$APP" ]] || { echo "Build not found at $APP — build Handy first."; exit 1; }

echo "==> Signing with '$CERT_NAME'…"
codesign --force --deep --sign "$CERT_NAME" "$APP"
codesign -dv "$APP" 2>&1 | grep -E "Authority|Identifier|Signature" || true

echo "==> Installing to /Applications…"
# Quit a running instance so the bundle isn't busy.
osascript -e 'quit app "Handy"' 2>/dev/null || true
sleep 1
rm -rf "/Applications/Handy.app"
cp -R "$APP" "/Applications/Handy.app"
echo "✓ Installed. Launch it: open -a Handy"
echo "  First launch after the FIRST signed install: re-grant Accessibility once"
echo "  (System Settings → Privacy & Security → Accessibility). After that, rebuilds keep it."
