#!/usr/bin/env bash
# ============================================================================
#  setup-signing.sh — RUN THIS ONCE (by you, it touches your keychain).
#
#  Creates a stable self-signed code-signing identity called "Handy Dev".
#  Why: ad-hoc-signed builds get a new signature hash every rebuild, and macOS
#  ties Accessibility/Microphone grants to that hash — so every rebuild silently
#  revokes the grant. A stable signing identity fixes that: rebuilds signed with
#  the same cert keep their permissions.
#
#  This does NOT need an Apple Developer account and costs nothing. It only makes
#  the grant survive on THIS Mac — it does not remove Gatekeeper warnings for
#  other people (that needs a paid Developer ID + notarization).
# ============================================================================
set -euo pipefail
CERT_NAME="Handy Dev"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning 2>/dev/null | grep -q "$CERT_NAME"; then
  echo "✓ Code-signing identity '$CERT_NAME' already exists — nothing to do."
  security find-identity -v -p codesigning | grep "$CERT_NAME"
  exit 0
fi

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cfg" <<EOF
[req]
distinguished_name = dn
x509_extensions    = ext
prompt             = no
[dn]
CN = $CERT_NAME
[ext]
basicConstraints     = critical,CA:false
keyUsage             = critical,digitalSignature
extendedKeyUsage     = critical,codeSigning
EOF

echo "==> Generating self-signed code-signing cert…"
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cfg" >/dev/null 2>&1
openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -out "$TMP/id.p12" -passout pass: -name "$CERT_NAME" >/dev/null 2>&1

echo "==> Importing into your login keychain (allows codesign to use it)…"
security import "$TMP/id.p12" -k "$KEYCHAIN" -P "" \
  -T /usr/bin/codesign -T /usr/bin/security >/dev/null

echo "==> Trusting it for code signing (you may be prompted for your login password)…"
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$TMP/cert.pem" 2>/dev/null \
  || echo "   (trust step needs a GUI prompt; if signing later errors, open Keychain Access →"
echo "        find 'Handy Dev' → Get Info → Trust → Code Signing: Always Trust)"

echo
if security find-identity -v -p codesigning | grep -q "$CERT_NAME"; then
  echo "✓ Done. Identity ready:"
  security find-identity -v -p codesigning | grep "$CERT_NAME"
  echo "Now re-run the sign-and-install step and you'll only re-grant Accessibility once more."
else
  echo "✗ Identity not visible yet — the trust prompt may still be pending. Re-run if needed."
fi
