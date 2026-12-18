#!/usr/bin/env bash
# ============================================================================
#  local-llm-server / healthcheck.sh
#  Confirms the endpoint is up, lists models, and runs a real cleanup round-trip
#  using the actual cleanup prompt (so it also proves thinking is suppressed).
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck disable=SC1091
source ./model.env
: "${HOST:=127.0.0.1}"; : "${PORT:=1234}"
BASE="http://${HOST}:${PORT}/v1"
PROMPT_FILE="../handy-config/cleanup-prompt.txt"

echo "==> GET ${BASE}/models"
curl -s -m 10 "${BASE}/models" | python3 -m json.tool | head -12 || { echo "FAILED"; exit 1; }

echo "==> POST ${BASE}/chat/completions (real cleanup prompt)"
python3 - "$BASE" "$MODEL_ID" "$PROMPT_FILE" <<'PY'
import json, sys, urllib.request, time
base, model, pf = sys.argv[1], sys.argv[2], sys.argv[3]
raw = "uh so the revenue is like twenty five percent up you know and we should talk to the customer"
prompt = open(pf).read().replace("${output}", raw)
body = json.dumps({"model": model, "messages": [{"role":"user","content":prompt}],
                   "reasoning_effort":"none", "temperature":0}).encode()
req = urllib.request.Request(base+"/chat/completions", data=body,
        headers={"Content-Type":"application/json","Authorization":"Bearer local-no-key"})
t=time.time(); d=json.load(urllib.request.urlopen(req, timeout=600)); dt=time.time()-t
m=d["choices"][0]["message"]
reasoning = m.get("reasoning") or ""
print(f"   finish={d['choices'][0]['finish_reason']}  {dt:.1f}s")
print(f"   RAW    : {raw}")
print(f"   CLEANED: {m.get('content')}")
if reasoning.strip():
    print("   WARN: model emitted reasoning — check MLX_CHAT_TEMPLATE_ARGS enable_thinking:false")
else:
    print("   OK: no reasoning leaked")
PY
echo "==> OK"
