#!/usr/bin/env bash
# Effort check on the live Swift 512k stand. One slot, suites serial.
# A failed suite stops the pipeline.
set -euo pipefail
ROOT=/home/berdachuk/projects-llm-test/llm-tests
RES="$ROOT/basalt-results/20261219-swift-xhigh-effort"
URL=http://127.0.0.1:18098
MODEL=qwen4-35b-a3b-swift-nvfp4
KEY=$(tr -d '\n' </home/berdachuk/.config/opencode/secrets/basalt-local.token)
PY="$ROOT/.venv/bin/python"
LOG="$RES/suite.log"
CAP=32768
mkdir -p "$RES"
cd "$ROOT"

log() { echo "$*" | tee -a "$LOG"; }

if ! curl -fsS -m 5 -H "Authorization: Bearer $KEY" "$URL/v1/models" | grep -q "$MODEL"; then
  log "SERVE_DOWN $(date -Iseconds)"
  exit 1
fi

export PYTHONUNBUFFERED=1
export OPENAI_BASE_URL="${URL%/}/v1" OPENAI_MODEL="$MODEL"
export OPENAI_API_KEY="$KEY" OPENAI_KEY="$KEY"

log "=== EFFORT START $(date -Iseconds) model=$MODEL cap=$CAP ==="

log "=== SMOKE XHIGH $(date -Iseconds) ==="
curl -fsS -m 120 -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  "$URL/v1/chat/completions" \
  -d "{\"model\":\"$MODEL\",\"reasoning_effort\":\"xhigh\",\"temperature\":0,\"max_tokens\":512,\"messages\":[{\"role\":\"user\",\"content\":\"Reply with exactly OK\"}]}" \
  >"$RES/smoke-xhigh.json"
"$PY" - "$RES/smoke-xhigh.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
msg = data["choices"][0]["message"]
content = (msg.get("content") or "").strip()
reasoning = (msg.get("reasoning_content") or msg.get("reasoning") or "").strip()
usage = data.get("usage") or {}
print(f"smoke content={content!r} reasoning_chars={len(reasoning)} finish={data['choices'][0].get('finish_reason')} usage={usage}")
if not content and not reasoning:
    raise SystemExit("smoke returned neither content nor reasoning")
PY

run_he() {
  local effort=$1
  local out="/mnt/nvme1n1p1/llm-tests-data/publicbench/basalt-swift-nvfp4-512k-humaneval-${effort}-32k"
  mkdir -p "$out"
  log "=== HUMANEVAL $effort cap=$CAP $(date -Iseconds) ==="
  "$PY" publicbench/humaneval_openai.py --model "$MODEL" --base-url "${URL%/}/v1" \
    --api-key "$KEY" --out-dir "$out" --max-tokens "$CAP" --reasoning-effort "$effort" \
    2>&1 | tee "$RES/humaneval-${effort}.log"
  log "humaneval_${effort}_exit=0"
}

run_he low
run_he high
run_he xhigh

LCB_ROOT=$HOME/src/LiveCodeBench
LCB_VENV=/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/venv

run_lcb() {
  local effort=$1
  local save="Basalt-Swift-Qwen4-NVFP4-512k-${effort}-32k"
  log "=== LCB $effort cap=$CAP save=$save $(date -Iseconds) ==="
  (
    cd "$LCB_ROOT"
    export OPENAI_BASE_URL="${URL%/}/v1" OPENAI_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_MODEL="$MODEL"
    export LCB_REASONING_EFFORT="$effort"
    "$LCB_VENV/bin/python" -m lcb_runner.runner.main \
      --model qwen3.8-flash-next-iq3_s \
      --scenario codegeneration \
      --evaluate \
      --release_version release_v5 \
      --n 1 --temperature 0.2 \
      --max_tokens "$CAP" \
      --openai_timeout 600 \
      --custom_output_save_name "$save"
  ) 2>&1 | tee "$RES/lcb-${effort}.log"
  # LCB writes through output/ into the data dir. Copy only if they differ.
  src=$(readlink -f "$LCB_ROOT/output/$save")
  dst=$(readlink -f "/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${save}" 2>/dev/null || true)
  if [[ -d "$src" && "$src" != "$dst" ]]; then
    mkdir -p "/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${save}"
    cp -a "$src"/. "/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${save}/"
  fi
  log "lcb_${effort}_exit=0"
}

run_lcb low
run_lcb high
run_lcb xhigh

log "EFFORT_DONE $(date -Iseconds)"
echo EFFORT_DONE >"$RES/EFFORT_DONE"
