# Smart Local Dictation — local, cloud-free Wispr Flow replacement

A fully local dictation tool: **global hotkey → Whisper ASR → local LLM cleanup →
paste at cursor.** No cloud ASR, no cloud LLM, no telemetry. Audio and transcript
never leave the machine.

Built on [Handy](https://github.com/cjpais/Handy) (MIT). The LLM cleanup runs
against a local OpenAI-compatible server you host yourself.

---

## Architecture — two separable parts

```
┌──────────────────────────────┐        http://127.0.0.1:1234/v1        ┌────────────────────────┐
│  Handy.app  (this repo)       │  ───── OpenAI /chat/completions ─────► │  local-llm-server/     │
│  hotkey · Whisper ASR · paste │                                        │  mlx_lm.server or      │
│  → the SAME app for everyone  │  ◄──── cleaned text ──────────────────  │  LM Studio (you host)  │
└──────────────────────────────┘                                        └────────────────────────┘
        checked into shared repo                                   each person provisions their own
```

- **`Handy/`** — the app. Identical for everyone; built from source and shared.
- **`local-llm-server/`** — the **model backend**, kept deliberately separate. Each
  person installs it on their own machine (weights are large and never checked in).
  See [`local-llm-server/README.md`](local-llm-server/README.md).
- **`handy-config/`** — the prompt, dictionary, and exact settings to apply.
- **`patches/`** — the one source change (updater default → off).

> **Giving this to the team:** check in `Handy/` (or your fork), `handy-config/`,
> `patches/`, this `SETUP.md`, and `local-llm-server/` **scripts only**. The
> `.gitignore` in `local-llm-server/` already excludes `model.env`, `.venv/`, and
> weights. Each user runs `local-llm-server/install.sh` to stand up their own
> model — that's the part "they don't have," and it provisions itself.

---

## Prerequisites (all user-local, no sudo)

```bash
# Rust (build Handy)
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
# Bun (frontend)
curl -fsSL https://bun.sh/install | bash
# uv (for the mlx backend) — optional but recommended
brew install uv
# cmake is required by whisper/transcribe build deps
brew install cmake
```

Open a new shell (or `source ~/.cargo/env` and add `~/.bun/bin` to PATH).

Verified build host for this setup: **MacBook Pro M5 Max, 128 GB, macOS 26.5.1**,
rustc 1.97, bun 1.3.14, cmake 4.0.

---

## Part 1 — Build Handy

`Handy/` is not in this repo. Fetch + patch it first:

```bash
./bootstrap.sh          # clones upstream Handy at the pinned commit, applies patches/
cd Handy
bun install
CMAKE_POLICY_VERSION_MINIMUM=3.5 bun run tauri build --bundles app
cd .. && ./sign-and-install.sh   # stable signature → permissions survive rebuilds
```

`CMAKE_POLICY_VERSION_MINIMUM=3.5` is needed because a native audio/whisper
dependency ships pre-3.5 CMake policy. Output:

```
Handy/src-tauri/target/release/bundle/macos/Handy.app
```

`sign-and-install.sh` signs it with your Apple Development certificate (or the
self-signed one from `./setup-signing.sh`) and installs it to `/Applications`,
keeping the previous build at `~/Applications/Handy-previous.app`. An unsigned
(ad-hoc) build gets a new identity on every rebuild, and macOS then silently
drops the Accessibility grant — hotkeys stop working. On the first signed
install, grant **Microphone** and **Accessibility** permissions (System Settings →
Privacy & Security) — Accessibility is required to paste at the cursor system-wide.

### The one patch (already applied in this tree)
[`patches/0001-updater-default-off.patch`](patches/0001-updater-default-off.patch)
flips `default_update_checks_enabled()` from `true` to `false`, so a fresh install
makes **no** background network call. No other source change is needed — Handy's
built-in **Custom** post-process provider already accepts an arbitrary
OpenAI-compatible base URL + model, which is all we require. Rationale: keep the
diff to a single line so it stays trivially upstream-able; everything else is
configuration.

---

## Part 2 — Local model backend

Full detail in [`local-llm-server/README.md`](local-llm-server/README.md). Short version:

```bash
cd local-llm-server
./install.sh            # copies model.env.example -> model.env, then exits
$EDITOR model.env       # set BACKEND / MODEL_ID / PORT for your box (see table below)
./install.sh            # installs mlx-lm into a venv (or checks LM Studio)
./serve.sh              # starts server on http://127.0.0.1:1234/v1
./healthcheck.sh        # in another terminal: verifies + cleanup smoke test
```

---

## Part 3 — Wire Handy to the backend

Follow [`handy-config/settings-apply.md`](handy-config/settings-apply.md). In short:

1. **ASR model** → **Whisper Large v3 Turbo**, then select it. Either download it in
   the Models panel (Q8_0, ~886 MB), **or** copy it over LAN with zero internet
   — drop `ggml-large-v3-turbo.bin` into Handy's models dir and
   it auto-discovers as a whisper model (keeps the dictionary `initial_prompt` channel):
   ```bash
   DEST="$HOME/Library/Application Support/com.pais.handy/models"; mkdir -p "$DEST"
   scp <lan-host>:'path/to/ggml-large-v3-turbo.bin' "$DEST/"
   ```
2. **Language** = Auto, **Translate to English** = OFF.
3. **Custom Words** → paste every line of [`handy-config/custom-words.txt`](handy-config/custom-words.txt).
4. **Post-Processing** → enable → provider **Custom** → Base URL
   `http://127.0.0.1:1234/v1` → Model = your `MODEL_ID` → API key `local-no-key`.
5. **Prompts** → paste [`handy-config/cleanup-prompt.txt`](handy-config/cleanup-prompt.txt), select it.
6. **Shortcuts** → bind two:
   - **Transcribe** (raw) → `⌥Space`
   - **Transcribe with Post-Process** (cleaned) → `⌥⇧Space`
7. **Updates** → off (already default in this build).

---

## Choosing the ASR model — live preview vs. accuracy

**Whisper cannot show a live transcript.** It's a batch model: it transcribes only
after you release the hotkey, so you get a recording indicator, then the finished text.
To watch words appear *as you speak* you need a **streaming** model.

| Want | Use | Notes |
|---|---|---|
| **Live word-by-word** | **Voxtral Mini 4B Realtime** or **Nemotron Streaming 3.5** | Streaming. Voxtral = best live accuracy but heavy/laggy (~3 GB, loads on first use); Nemotron = snappy, DE+EN, a bit less accurate. |
| **Max accuracy, no live** | **Whisper Turbo / Large v3**, **Cohere**, **Parakeet**, **Canary** | Batch. Whisper-family also lets the custom dictionary bias the ASR (`initial_prompt`). |

The **final pasted text is LLM-cleaned regardless** of ASR model, so output quality holds
up even with a streaming model — the live preview just shows the raw stream first.
The reference setup defaults to **Voxtral** (live). Switch anytime in Handy's Models panel.

### Adding models to the switcher

Handy lists all 65 catalog models; only downloaded ones are switch-ready (✓). Download
the same way Handy does — pull the default-quant GGUF into the shared HF cache and Handy
auto-discovers it onto its catalog entry (correct id + streaming caps):

```bash
# from local-llm-server/.venv (has huggingface_hub); repo id + filename come from
# Handy/src-tauri/src/catalog/catalog.json (fields `id` and default_quant file).
python - <<'PY'
from huggingface_hub import hf_hub_download
hf_hub_download(repo_id="handy-computer/nemotron-3.5-asr-streaming-0.6b-gguf",
                filename="nemotron-3.5-asr-streaming-0.6b-Q8_0.gguf")
PY
```

Confirm with `Handy/src-tauri/target/release/handy --list-models` (✓ = installed).
The reference machine has: Voxtral Realtime, Whisper Turbo, Nemotron Streaming 3.5, Cohere
Transcribe, Whisper Large v3, Parakeet TDT v3, Canary 1B v2, Canary 180M Flash.

---

## Cleanup-LLM & quant choices per machine

ASR models are small (0.2–4 GB) and run on any Apple Silicon box; pick per the
live-vs-accuracy table above. What changes by machine is the **cleanup LLM** in
`local-llm-server/model.env`:

| Box | RAM | `MODEL_ID` for cleanup | Why |
|---|---|---|---|
| **M5 Max (this build host)** | 128 GB | `lmstudio-community/Qwen3.6-35B-A3B-MLX-8bit` | Reuses a resident model; A3B = only ~3B active, so it's fast despite 37 GB resident. Plenty of headroom. |
| **M4 Pro Mac Mini** | 64 GB | Same 35B-A3B-8bit works (~37 GB), **or** `Qwen3-8B-4bit` if you also run other big models | 35B fits but leaves less room; the 8B is a comfortable, near-identical-quality alternative for cleanup. |
| **Smaller laptop** | 16–32 GB | `mlx-community/Qwen3-4B-Instruct-2507-4bit` (or `Qwen3-8B-4bit` at 32 GB) | Cleanup doesn't need a big model. 4-bit 4B ≈ 3 GB, runs anywhere. |
| **Non-thinking preference** | any | `mlx-community/Mistral-7B-Instruct-v0.3-4bit` | No `<think>` tokens at all; simplest to reason about. |

**Quant guidance:** for the cleanup task, 4-bit is visually indistinguishable from
8-bit — the model is only fixing fillers/punctuation, not reasoning hard. Go 8-bit
only if you're reusing a model you already keep resident (the large-RAM case). On the
incoming M5 Max there is no reason to go below 8-bit for the 35B since RAM is ample;
on a 16 GB smaller box, **stay at 4-bit and ≤8B**.

> ⚠️ **Slug verification:** exact `mlx-community/...` repo names should be confirmed
> at <https://huggingface.co/mlx-community> — I could not reach HuggingFace from the
> build host to verify the smaller-box preset slugs. The 35B slug above is verified
> present in this box's HF cache.

---

## Zero-egress: the property and how to verify it

**Property:** after the one-time model downloads, the entire pipeline (record →
transcribe → clean → paste) makes **zero outbound network connections.**

**Why it holds (from the source):**
- Handy has exactly two HTTP call sites: model download (`managers/model.rs`, only on
  explicit "download model" clicks) and post-processing (`llm_client.rs`, which goes
  to *your* base URL → loopback). No analytics/telemetry crates exist in the tree
  (`posthog`/`sentry`/`segment`/etc. — none).
- The only default-on background call was the GitHub updater; the patch disables it.
- `local-llm-server` binds `127.0.0.1` only and `serve.sh` refuses non-loopback hosts.

**How to verify on your machine:**

1. **Live socket check while dictating.** With the server running and Handy idle,
   dictate a post-processed phrase, then:
   ```bash
   # Watch every connection Handy and the model server open:
   sudo lsof -nP -iTCP -a -c Handy -c python        # python = mlx_lm.server
   # Expect ONLY: Handy ↔ 127.0.0.1:1234 and the server's own 127.0.0.1 listen.
   ```
   Or watch continuously with `nettop`:
   ```bash
   nettop -P -l 0 | grep -Ei 'handy|python|mlx'     # no non-loopback remote addrs
   ```
2. **Pull the plug.** Turn off Wi-Fi / unplug Ethernet after the models are
   downloaded. Dictate. It still fully works — proof nothing external is needed.
3. **Little Snitch / LuLu (strongest).** Install [LuLu](https://objective-see.org/products/lulu.html)
   (free) or Little Snitch, set default-deny, and run the flow. The only prompts
   you should ever see are the initial model downloads (`blob.handy.computer`,
   `huggingface.co`); deny-all afterward and dictation is unaffected. Add an
   explicit rule blocking `github.com` for Handy to belt-and-suspenders the updater.

See [`ZERO-EGRESS.md`](ZERO-EGRESS.md) for the full audit + the exact command output
captured on this box.

---

## Running the backend on login (optional)

`~/Library/LaunchAgents/com.example.local-llm.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.example.local-llm</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>-lc</string>
    <string>/ABSOLUTE/PATH/TO/local-llm-server/serve.sh</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardErrorPath</key><string>/tmp/local-llm.err</string>
  <key>StandardOutPath</key><string>/tmp/local-llm.out</string>
</dict></plist>
```

```bash
launchctl load ~/Library/LaunchAgents/com.example.local-llm.plist
```

---

## Troubleshooting

- **Cleaned text has `<think>…</think>`** → see "Thinking-model leakage" in
  `local-llm-server/README.md`. Fastest fix: switch `MODEL_ID` to Mistral-7B-4bit.
- **Post-process does nothing / pastes raw text** → the LLM call failed and Handy
  fell back to the raw transcript (by design). Check the server is up
  (`./healthcheck.sh`) and Base URL/model match `model.env`.
- **No paste at cursor** → grant Accessibility permission to Handy.
- **Build fails in a native dep** → ensure `CMAKE_POLICY_VERSION_MINIMUM=3.5` is set
  and `cmake` is installed.
- **Proper nouns still mis-transcribed** → they must be in Custom Words *and* the
  cleanup prompt's keep-verbatim list (both are already populated here).
