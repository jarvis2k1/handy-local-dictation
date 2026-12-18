# local-llm-server

The **local model backend** for the dictation tool. It exposes an
OpenAI-compatible endpoint at `http://127.0.0.1:${PORT}/v1` that the Handy app
calls for transcript cleanup. **Everything runs on your machine. Nothing leaves it.**

This directory is intentionally **separate** from the Handy app: the app is the
same for everyone and is checked into the shared repo, but the model backend is
something each person provisions on their own machine (the model weights are large
and never checked in). Clone/copy this folder, run two scripts, done.

> **You do not need the 35B model.** Transcript cleanup is a light task; a 4B
> model does it well. The 35B default in `model.env.example` only exists so a large-RAM box
> can reuse the model he already keeps resident. Pick a size that fits your RAM.

---

## Requirements

- Apple Silicon Mac (M1 or newer).
- One of:
  - **mlx** backend: Python 3.10+ and ideally [`uv`](https://github.com/astral-sh/uv)
    (`brew install uv`). The installer falls back to `python3 -m venv`.
  - **lmstudio** backend: [LM Studio](https://lmstudio.ai) installed, with its CLI
    bootstrapped (`~/.lmstudio/bin/lms bootstrap`).
- RAM headroom for your chosen model (4-bit 4B ≈ 3 GB, 8-bit 35B-A3B ≈ 37 GB).

## Setup (3 steps)

```bash
cd local-llm-server
./install.sh                 # 1st run copies model.env.example -> model.env, then exits
$EDITOR model.env            # choose BACKEND, MODEL_ID, PORT
./install.sh                 # installs the backend (venv + mlx-lm, or checks LM Studio)
./serve.sh                   # starts the server (foreground; downloads model on first run)
```

In another terminal:

```bash
./healthcheck.sh             # confirms /v1/models and runs a tiny cleanup round-trip
```

Then point Handy at `http://127.0.0.1:<PORT>/v1` — see `../handy-config/settings-apply.md`.

## Which backend?

| | **mlx** (`mlx_lm.server`) | **lmstudio** |
|---|---|---|
| Install | pip/uv, headless | GUI app + CLI |
| Reads HF cache directly | ✅ (`~/.cache/huggingface`) | ✗ (own model store) |
| Scriptable / launchd-friendly | ✅ | partial |
| Best for | servers, team fleet | people who already use LM Studio |

On a box where the Qwen3.6-35B weights are already in the HF cache, so **mlx** serves
them with zero re-download. Use **lmstudio** only if you already manage models there.

## Run it on login (optional, macOS launchd)

Create `~/Library/LaunchAgents/com.example.local-llm.plist` pointing at
`serve.sh` (see the template in `../SETUP.md`). Loopback-bound, so it never
listens on the network.

## Thinking-model leakage (Qwen3.x)

Qwen3.x are reasoning models. The cleanup prompt starts with `/no_think` and Handy
sends `reasoning_effort: "none"`, which suppresses reasoning for the custom
provider. If your build/model still emits `<think>…</think>` into the output:

1. Confirm `/no_think` is at the top of the selected prompt.
2. Or switch `MODEL_ID` to a non-thinking instruct model
   (`mlx-community/Mistral-7B-Instruct-v0.3-4bit`) — cleaner and faster for this task.

## Zero-egress notes

- `serve.sh` **refuses to start** unless `HOST` is loopback (`127.0.0.1`). Do not
  set `0.0.0.0`.
- The only network the backend ever touches is the **one-time model download**
  from HuggingFace on first run. After that, unplug the network and it still works.
- No API keys, no cloud, no telemetry. `mlx_lm` and LM Studio's local server make
  no outbound calls while serving.

## Files

```
model.env.example   copy to model.env (git-ignored); single config source
install.sh          provisions the backend
serve.sh            starts it, loopback-only
healthcheck.sh      /v1/models + a cleanup smoke test
.gitignore          excludes model.env, .venv, logs (never commit secrets/weights)
```
