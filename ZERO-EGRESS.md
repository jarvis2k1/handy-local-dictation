# Zero-egress audit

**Claim:** after the one-time model downloads, the entire dictation pipeline
(record → transcribe → clean → paste) makes **zero outbound network connections.**

This document records (1) the source audit, (2) the two changes that close the only
default-on egress, and (3) the runtime evidence captured on the build host
(MacBook Pro M5 Max, macOS 26.5.1) on 2026-07-11.

---

## 1. Source audit — every outbound path in Handy

Method: grepped the whole tree for HTTP clients, external hosts, and telemetry SDKs.

- **Telemetry/analytics: none.** No `posthog`, `sentry`, `segment`, `mixpanel`,
  `amplitude`, or `datadog` in `Cargo.toml` or the source. Nothing to disable.
- **Exactly two `reqwest` call sites exist:**
  1. `src-tauri/src/managers/model.rs` — ASR model download. Fires **only** when the
     user explicitly downloads a model (from `blob.handy.computer` / HuggingFace).
     Idle app never calls it.
  2. `src-tauri/src/llm_client.rs` — post-processing. Sends to the **configured base
     URL**. We point it at `http://127.0.0.1:1234/v1` → loopback, never leaves the box.
- **One default-on background call:** the Tauri updater, which polls
  `github.com/cjpais/Handy/releases/latest/download/latest.json`. Gated by the
  setting `update_checks_enabled`, whose Rust default was `true`.

## 2. Changes that close the egress

See [`patches/0001-disable-updater-egress.patch`](patches/0001-disable-updater-egress.patch):

- `default_update_checks_enabled()` → `false`. A fresh install performs **no**
  update poll. (The user can still opt in manually from the footer.)
- `createUpdaterArtifacts` → `false`. The build no longer emits/sign updater
  artifacts (also makes `bun run tauri build` exit cleanly without a signing key).

On the backend side (`local-llm-server`):

- `serve.sh` exports `HF_HUB_OFFLINE=1`, `HF_HUB_DISABLE_TELEMETRY=1`,
  `HF_HUB_DISABLE_IMPLICIT_TOKEN=1`. Without offline mode, `mlx_lm` revalidates the
  repo against `huggingface.co` on load (observed below). With it, that stops.
- `serve.sh` **refuses to start** on any non-loopback `HOST`.

## 3. Runtime evidence (captured on the build host)

**Handy at idle — no sockets at all (no updater poll):**

```
$ lsof -nP -iTCP -a -p <handy_pid>
(no TCP sockets at all)
```

**mlx_lm server — loopback listener only, zero external sockets:**

```
$ lsof -nP -iTCP -a -p <mlx_pid>
COMMAND    PID USER   FD   TYPE     DEVICE  NODE NAME
python3.1 6203 user    4u  IPv4  0xee57...   TCP 127.0.0.1:1234 (LISTEN)
```

**HuggingFace calls in the server log — before vs after offline hardening:**

```
# before (HF_HUB_OFFLINE unset): mlx_lm revalidates on load
GET https://huggingface.co/api/models/lmstudio-community/Qwen3.6-35B-A3B-MLX-8bit/... 200 OK

# after (HF_HUB_OFFLINE=1): grep -c huggingface.co server.log  ->  0
```

**During a live cleanup inference — no external ESTABLISHED sockets:**

```
$ lsof -nP -iTCP -sTCP:ESTABLISHED | grep -Ei 'python|handy' | grep -v 127.0.0.1
NONE — no external sockets for python/handy during inference
```

## 4. How to re-verify yourself (belt & suspenders)

1. **Pull the network** after models are downloaded. Dictate. It still works.
2. **`lsof`/`nettop`** as above — the only sockets are `127.0.0.1:1234`.
3. **LuLu / Little Snitch** with default-deny. The only prompts you should ever see
   are the initial model downloads; deny everything else and dictation is
   unaffected. Add an explicit block for `github.com` on `Handy` to be certain the
   updater never fires.

## 5. Residual, by-design network use (all one-time, all opt-in)

| What | When | Host | How to avoid |
|---|---|---|---|
| ASR model download | you click "download" in Handy | blob.handy.computer / HF | pre-seed the file, then never again |
| LLM model download | first `install.sh` / `serve.sh` | huggingface.co | one-time; then `HF_HUB_OFFLINE=1` |
| (removed) updater | — | github.com | patched off + build emits no artifacts |

Nothing in the steady-state dictation loop touches the network.
