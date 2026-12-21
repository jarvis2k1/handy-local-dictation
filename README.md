# Smart Local Dictation

A local, cloud-free Wispr Flow replacement for macOS (Apple Silicon). Global hotkey →
Whisper transcription → local LLM cleanup → paste at cursor. **Nothing leaves the
machine.** Built on [Handy](https://github.com/cjpais/Handy) (MIT).

Two hotkeys: one pastes the **raw** transcript, one pastes the **cleaned** version
(fillers removed, punctuation fixed, proper nouns preserved, language kept as-is).

## Repository layout — and what your team builds vs. gets

```
Smart Local Dictation/
├── README.md            ← you are here
├── SETUP.md             ← full reproduce guide (M5 Max primary, M4 Pro/16-32GB notes)
├── ZERO-EGRESS.md       ← the no-network proof + how to re-verify
├── Handy/               ← the app. Fork of Handy. Users BUILD this from source.
├── handy-config/        ← the prompt, dictionary, exact settings to apply
├── patches/             ← the single source change (updater → off)
└── local-llm-server/    ← the LOCAL MODEL BACKEND. Users PROVISION this themselves.
```

### The separation you asked for

The **model backend is deliberately a separate component** (`local-llm-server/`).
Reason: the app is identical for everyone and is safe to check in, but the model
weights are large and machine-specific — that's "the part they don't have." So:

- **Check in:** `Handy/` (or your fork), `handy-config/`, `patches/`, the docs, and
  `local-llm-server/` **scripts only**.
- **Never checked in** (already covered by `.gitignore`): model weights, the Python
  venv, and each person's `model.env`.
- **Each user runs** `local-llm-server/install.sh`, which provisions their own
  model + server on their own machine. They pick a model size that fits their RAM
  (a 4B is plenty for cleanup — they do **not** need the 35B).

The app and the backend are decoupled by a single contract: the backend exposes
`http://127.0.0.1:1234/v1` (OpenAI-compatible), and the app is pointed at it. Anyone
can swap the backend (mlx_lm, LM Studio, a different model) without touching the app.

## Quick start

```bash
# 0. Fetch + patch the Handy app (clones upstream at a pinned commit)
./bootstrap.sh

# 1. Build the app
cd Handy && bun install && CMAKE_POLICY_VERSION_MINIMUM=3.5 bun run tauri build

# 2. Stand up your local model server
cd ../local-llm-server && ./install.sh && $EDITOR model.env && ./install.sh && ./serve.sh

# 3. Wire the app to it  →  handy-config/settings-apply.md
```

`Handy/` is not committed — `bootstrap.sh` clones upstream Handy at the pinned
commit and applies `patches/`. This keeps the repo small and upstream-trackable.

Full details, per-machine model choices, and troubleshooting: **[SETUP.md](SETUP.md)**.
Zero-egress proof: **[ZERO-EGRESS.md](ZERO-EGRESS.md)**.

## Status (verified on this build host — MacBook Pro M5 Max, macOS 26.5.1)

- ✅ Handy built from source → `Handy.app` (upstream v0.10.3 + `patches/`)
- ✅ Local backend serving Qwen3.6-35B-A3B (MLX 8-bit) on loopback
- ✅ Cleanup verified end-to-end in **German and English**, proper nouns preserved,
  no thinking-token leakage
- ✅ Zero external sockets at idle and during inference; updater disabled
- ⏳ Final GUI leg (press hotkey → dictate into a real field → paste) needs a human at
  the keyboard with mic + Accessibility granted — see SETUP.md step 3.
