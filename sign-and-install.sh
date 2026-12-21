#!/usr/bin/env bash
# ============================================================================
#  sign-and-install.sh — sign the built Handy.app with the stable code-signing
#  identity and install it to /Applications. Safe to run after every rebuild;
#  the signature stays stable, so the Accessibility/Microphone grants persist.
#
#  Prerequisite: run ./setup-signing.sh once first.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"
APP="Handy/src-tauri/target/release/bundle/macos/Handy.app"

# Any stable identity works: macOS ties the Accessibility grant to it, so it
# survives rebuilds. Prefer SIGN_IDENTITY, then an Apple Development cert,
# then the self-signed "Handy Dev" from ./setup-signing.sh.
IDS=$(security find-identity -v -p codesigning 2>/dev/null)
CERT_NAME="${SIGN_IDENTITY:-}"
[[ -z "$CERT_NAME" ]] && CERT_NAME=$(sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' <<<"$IDS" | head -1)
[[ -z "$CERT_NAME" ]] && grep -q '"Handy Dev"' <<<"$IDS" && CERT_NAME="Handy Dev"
[[ -n "$CERT_NAME" ]] || { echo "No signing identity. Run ./setup-signing.sh first."; exit 1; }
[[ -d "$APP" ]] || { echo "Build not found at $APP — build Handy first."; exit 1; }

echo "==> Signing with '$CERT_NAME'…"
codesign --force --deep --sign "$CERT_NAME" "$APP"
codesign -dv "$APP" 2>&1 | grep -E "Authority|Identifier|Signature" || true

echo "==> Installing to /Applications…"
# Quit a running instance so the bundle isn't busy.
osascript -e 'quit app "Handy"' 2>/dev/null || true
sleep 1
if [[ -d "/Applications/Handy.app" ]]; then
  BACKUP="$HOME/Applications/Handy-previous.app"
  mkdir -p "$HOME/Applications"; rm -rf "$BACKUP"
  mv "/Applications/Handy.app" "$BACKUP"
  echo "    previous build kept at $BACKUP"
fi
cp -R "$APP" "/Applications/Handy.app"
echo "✓ Installed. Launch it: open -a Handy"
echo "  First launch after the FIRST signed install: re-grant Accessibility once"
echo "  (System Settings → Privacy & Security → Accessibility). After that, rebuilds keep it."
