#!/usr/bin/env bash
# ============================================================================
#  bootstrap.sh — fetch the Handy app and apply our zero-egress patch.
#  The Handy fork is NOT vendored in this repo; we clone upstream at a pinned
#  commit and apply patches/ on top. Keeps this repo small and upstream-trackable.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"

HANDY_REPO="https://github.com/cjpais/Handy"
HANDY_COMMIT="38825767cf933f59b90209c3f3c5f1e3bbe98766"   # v0.9.1 + 2 (pinned)

if [[ -d Handy/.git ]]; then
  echo "==> Handy/ already exists — leaving it as-is (delete it to re-bootstrap)."
  exit 0
fi

echo "==> Cloning Handy at pinned commit ${HANDY_COMMIT:0:10}"
git clone "$HANDY_REPO" Handy
git -C Handy checkout --quiet "$HANDY_COMMIT"

# Apply every patch in order. They are independent (different files), but keep the
# numeric order so new patches stack predictably.
for PATCH in patches/*.patch; do
  echo "==> Applying $PATCH"
  git -C Handy apply --check "../$PATCH" || { echo "PATCH FAILED to apply: $PATCH"; exit 1; }
  git -C Handy apply "../$PATCH"
done

echo "==> Done. Build with:"
echo "     cd Handy && bun install && CMAKE_POLICY_VERSION_MINIMUM=3.5 bun run tauri build"
