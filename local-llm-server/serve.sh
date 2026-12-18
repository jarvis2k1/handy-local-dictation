#!/usr/bin/env bash
# ============================================================================
#  local-llm-server / serve.sh
#  Starts the configured backend, bound to loopback only. Foreground process;
#  Ctrl-C to stop. See README for running it as a launchd agent.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"

if [[ ! -f model.env ]]; then
  echo "No model.env — run ./install.sh first."; exit 1
fi
# shellcheck disable=SC1091
source ./model.env

: "${HOST:=127.0.0.1}"
: "${PORT:=1234}"

if [[ "${HOST}" != "127.0.0.1" && "${HOST}" != "localhost" ]]; then
  echo "REFUSING to start: HOST='${HOST}' is not loopback. Zero-egress requires"
  echo "127.0.0.1. Edit model.env if you truly intend to expose this."
  exit 1
fi

echo "==> Endpoint will be: http://${HOST}:${PORT}/v1   (model: ${MODEL_ID})"

case "${BACKEND}" in
  mlx)
    # shellcheck disable=SC1091
    source .venv/bin/activate
    # Offline hardening: block HF revalidation calls once the model is cached.
    export HF_HUB_OFFLINE="${HF_HUB_OFFLINE:-1}"
    export HF_HUB_DISABLE_TELEMETRY=1
    export HF_HUB_DISABLE_IMPLICIT_TOKEN=1

    # Optional server-wide chat-template args (e.g. disable Qwen thinking).
    cta=()
    if [[ -n "${MLX_CHAT_TEMPLATE_ARGS:-}" ]]; then
      cta=(--chat-template-args "${MLX_CHAT_TEMPLATE_ARGS}")
    fi

    # mlx_lm.server speaks OpenAI /v1/chat/completions + /v1/models.
    # shellcheck disable=SC2086
    exec python -m mlx_lm server \
      --model "${MODEL_ID}" \
      --host "${HOST}" \
      --port "${PORT}" \
      --max-tokens "${MLX_MAX_TOKENS:-4096}" \
      "${cta[@]}" \
      ${MLX_EXTRA_ARGS}
    ;;
  lmstudio)
    lms server start --port "${PORT}" >/dev/null 2>&1 || true
    echo "==> Loading ${MODEL_ID} into LM Studio…"
    lms load "${MODEL_ID}" --identifier handy-cleanup --yes || {
      echo "load failed — check 'lms ls' that the model is downloaded."; exit 1; }
    echo "==> LM Studio serving on http://${HOST}:${PORT}/v1 (Ctrl-C leaves server running; use ./stop.sh)"
    # LM Studio server runs as a background daemon; keep foreground alive for parity.
    echo "Press Ctrl-C to detach (server keeps running). Use 'lms server stop' to stop."
    tail -f /dev/null
    ;;
  *)
    echo "ERROR: unknown BACKEND='${BACKEND}'"; exit 1 ;;
esac
