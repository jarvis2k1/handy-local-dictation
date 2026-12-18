#!/usr/bin/env bash
# ============================================================================
#  local-llm-server / install.sh
#  Provisions the chosen serving backend. Downloads NO model weights itself;
#  the model is fetched on first `serve.sh` run (mlx) or via LM Studio.
#  Everything is user-local. No sudo.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"

if [[ ! -f model.env ]]; then
  cp model.env.example model.env
  echo "Created model.env from the example. Review it, then re-run ./install.sh"
  exit 0
fi
# shellcheck disable=SC1091
source ./model.env

echo "==> Backend: ${BACKEND}"

case "${BACKEND}" in
  mlx)
    # Pin a known-good mlx-lm. NOTE: as of 2026-07 the current mlx-lm requires
    # transformers>=5.0.0, and the only such release on PyPI is a pre-release
    # (5.13.x) whose AutoTokenizer.register() rejects mlx-lm's string-keyed
    # NewlineTokenizer registration → import crashes. We install it, then apply a
    # tiny idempotent shim (guard that one registration in a try/except). The
    # NewlineTokenizer is unused by Qwen3-MoE / Mistral, so skipping it is safe.
    MLX_LM_VERSION="${MLX_LM_VERSION:-0.31.3}"
    if command -v uv >/dev/null 2>&1; then
      echo "==> Creating venv with uv"
      uv venv .venv >/dev/null
      # shellcheck disable=SC1091
      source .venv/bin/activate
      uv pip install --pre "mlx-lm==${MLX_LM_VERSION}"
    else
      echo "==> uv not found; using python3 -m venv"
      python3 -m venv .venv
      # shellcheck disable=SC1091
      source .venv/bin/activate
      pip install --upgrade pip
      pip install --pre "mlx-lm==${MLX_LM_VERSION}"
    fi

    echo "==> Applying NewlineTokenizer import shim (upstream mlx-lm/transformers skew)"
    python - <<'PY'
import importlib.util, os
# Locate the package WITHOUT importing it (importing crashes pre-shim).
spec = importlib.util.find_spec("mlx_lm")
pkg_dir = spec.submodule_search_locations[0]
p = os.path.join(pkg_dir, "tokenizer_utils.py")
s = open(p).read()
needle = 'AutoTokenizer.register("NewlineTokenizer", fast_tokenizer_class=NewlineTokenizer)'
if needle in s and "ZERO_EGRESS_SHIM" not in s:
    s = s.replace(needle,
        "try:  # ZERO_EGRESS_SHIM: transformers>=5.13 register() rejects str keys; "
        "NewlineTokenizer is unused here, safe to skip\n    " + needle +
        "\nexcept Exception:\n    pass")
    open(p, "w").write(s)
    print("   shim applied")
else:
    print("   shim already present or upstream fixed — nothing to do")
PY
    python -c "import mlx_lm, importlib.metadata as m; print('==> mlx-lm', m.version('mlx-lm'), 'transformers', m.version('transformers'), 'import OK')"

    # One-time model fetch (the only network the backend ever needs). Doing it
    # here means serve.sh can always run with HF_HUB_OFFLINE=1 afterwards. If the
    # model is already cached (large-RAM box), this just verifies and returns fast.
    echo "==> Fetching model '${MODEL_ID}' into ~/.cache/huggingface/hub (one-time)…"
    HF_HUB_DISABLE_TELEMETRY=1 python - "$MODEL_ID" <<'PY'
import sys
from huggingface_hub import snapshot_download
path = snapshot_download(sys.argv[1])
print("   cached at:", path)
PY
    echo "==> Done. serve.sh will run fully offline (HF_HUB_OFFLINE=1)."
    ;;
  lmstudio)
    if ! command -v lms >/dev/null 2>&1; then
      echo "ERROR: 'lms' not on PATH. Install LM Studio (https://lmstudio.ai),"
      echo "       then run its CLI bootstrap: ~/.lmstudio/bin/lms bootstrap"
      exit 1
    fi
    echo "==> LM Studio CLI found: $(lms version 2>/dev/null || echo present)"
    echo "==> Ensure '${MODEL_ID}' is downloaded in LM Studio (Discover tab or: lms get \"${MODEL_ID}\")."
    ;;
  *)
    echo "ERROR: unknown BACKEND='${BACKEND}' (expected mlx or lmstudio)"; exit 1 ;;
esac

echo "==> install.sh done. Start the server with ./serve.sh"
