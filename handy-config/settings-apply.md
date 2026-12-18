# Applying the Handy configuration

Two ways. **Use the UI (Part A) — it's the reliable path.** Part B (editing the
JSON store directly) is for scripting a fleet and documents the exact keys.

The endpoint everything points at:

```
http://127.0.0.1:1234/v1          # matches local-llm-server/model.env PORT
```

Start `local-llm-server` first (`./serve.sh`) so the model list populates.

---

## Part A — via the Handy UI

### 1. ASR model + language

**Pick by whether you want a live word-by-word preview.** This is the key fact:

- **Streaming models** show text *as you speak* (Live overlay). Use one of these if the
  live preview matters: **Voxtral Mini 4B Realtime** (highest live accuracy, but heavy —
  noticeable lag; loads ~3 GB on first use) or **Nemotron Streaming 3.5** (snappy, DE+EN,
  slightly lower accuracy). Not whisper-family, so the custom dictionary does **not**
  bias the ASR stage — proper nouns are fixed at the LLM-cleanup step instead.
- **Batch models** (Whisper Turbo/Large, Parakeet, Canary, Cohere) give the highest
  accuracy and — for whisper-family ones — let the custom dictionary bias the ASR via
  `initial_prompt`. But there is **no live preview**: you see the recording pill, then the
  finished text. Whisper is batch by design; it can't stream.

The reference machine has several pre-installed so you can switch freely in the **Models**
panel (✓ = installed): Voxtral Realtime, Whisper Turbo (id `turbo`),
Nemotron Streaming 3.5, Cohere Transcribe, Whisper Large v3, Parakeet TDT v3, Canary 1B
v2, Canary 180M Flash. Current default = **Voxtral** (for the live preview).

- **Language**: `Auto` (detects DE vs EN per utterance).
- **Translate to English**: **OFF**. (Critical — German stays German.)

### 2. Custom dictionary (ASR gets first crack at proper nouns — whisper models only)
- **Custom Words** panel → add each line from `custom-words.txt`.
- On **whisper-family** models these feed `initial_prompt` *and* a fuzzy post-correction
  pass. On streaming/non-whisper models only the fuzzy pass + the LLM keep-verbatim list
  apply — still effective, just not at the ASR stage.

> **⚠️ Never put short/acronym terms in the ASR dictionary.** Handy's fuzzy corrector
> uses Levenshtein + **Soundex** at a loose default threshold (`word_correction_threshold`
> = 0.18, *lower = looser*). Short R-heavy acronyms are Soundex-identical to common words
> and get force-replaced everywhere: **ARR** ate "are/air/err", **MRR** ate "more/mir".
> This corrupts non-whisper (streaming) output on every sentence. So `custom-words.txt`
> deliberately **excludes ARR and MRR** — they live only in the cleanup prompt's
> keep-verbatim list, where the LLM applies them with context and never mis-fires.
> Rule of thumb: dictionary = long, distinctive, multi-word terms only.

### 3. Post-processing provider → your local server
- **Post-Processing** panel → enable it.
- Provider: **Custom**.
- **Base URL**: `http://127.0.0.1:1234/v1`
- **Model**: pick from the list (it queries `/v1/models`), e.g.
  `lmstudio-community/Qwen3.6-35B-A3B-MLX-8bit`. If the field is free-text, paste
  the exact `MODEL_ID` from `model.env`.
- **API key**: any non-empty dummy, e.g. `local-no-key` (a local server ignores it,
  but Handy may require the field non-empty).

### 4. Cleanup prompt
- **Post-Processing → Prompts** → create a prompt (or edit the default), paste the
  full contents of `cleanup-prompt.txt`, and select it.
- Keep the `${output}` placeholder — Handy substitutes the transcript there.

### 5. Two hotkeys
- **Shortcuts** panel:
  - `Transcribe` (raw, no LLM) → bind e.g. **⌥Space**.
  - `Transcribe with Post-Process` (cleaned) → bind e.g. **⌥⇧Space**.

### 6. Zero-egress hygiene
- **Updates**: turn **OFF** "check for updates" (this build already defaults it off).
- No analytics toggles exist in Handy — there is nothing else to disable.

---

## Part B — editing the store directly (fleet scripting)

Store file (macOS, non-portable install):

```
~/Library/Application Support/com.pais.handy/settings_store.json
```

Quit Handy before editing. The relevant keys (exact field names from
`settings.rs`) inside the top-level `"settings"` object:

```jsonc
{
  "settings": {
    // Current default = Voxtral (streaming, live preview). For a batch model use
    // "turbo" (built-in Whisper Turbo; the copied ggml-large-v3-turbo.bin maps to it).
    // Any installed id from `handy --list-models` (✓) is valid here.
    "selected_model": "handy-computer/Voxtral-Mini-4B-Realtime-2602-gguf/Voxtral-Mini-4B-Realtime-2602-Q5_K_M.gguf",
    "selected_language": "auto",
    "overlay_style": "live",   // live word-by-word panel (only streams for streaming models)
    "translate_to_english": false,

    "custom_words": [
      "Acme Robotics","Your Product Name","Key Customer GmbH","Series A","MLX","Qwen"
    ],

    "post_process_enabled": true,
    "post_process_provider_id": "custom",

    // Override the "custom" entry's base_url inside post_process_providers:
    "post_process_providers": [
      /* …keep the other default entries… */
      { "id": "custom", "label": "Custom",
        "base_url": "http://127.0.0.1:1234/v1",
        "allow_base_url_edit": true,
        "models_endpoint": "/models",
        "supports_structured_output": false }
    ],

    "post_process_models": {
      "custom": "lmstudio-community/Qwen3.6-35B-A3B-MLX-8bit"
    },

    // post_process_api_keys is a SecretMap; set the custom key via the UI once
    // (values are stored per Handy's secret handling, not plain here).

    "post_process_selected_prompt_id": "handy-cleanup",
    "post_process_prompts": [
      { "id": "handy-cleanup", "name": "Transcript cleanup",
        "prompt": "<paste cleanup-prompt.txt here, escaped as JSON>" }
    ],

    "update_checks_enabled": false
  }
}
```

Notes:
- `post_process_api_keys` is a `SecretMap` — set the dummy key through the UI once
  rather than writing it here.
- Leaving `supports_structured_output: false` on the custom provider keeps it in
  **legacy mode** (prompt with `${output}` substituted, plain-text reply). That's
  what you want with a local MLX server — no strict-JSON-schema dependency.
