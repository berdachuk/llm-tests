#!/usr/bin/env bash
# Resume after LCB low finished and the pipeline stopped on a same-path copy.
set -euo pipefail
ROOT=/home/berdachuk/projects-llm-test/llm-tests
RES="$ROOT/basalt-results/20261219-swift-xhigh-effort"
URL=http://127.0.0.1:18098
MODEL=qwen4-35b-a3b-swift-nvfp4
KEY=$(tr -d '\n' </home/berdachuk/.config/opencode/secrets/basalt-local.token)
LOG="$RES/suite.log"
CAP=32768
cd "$ROOT"

log() { echo "$*" | tee -a "$LOG"; }

if ! curl -fsS -m 5 -H "Authorization: Bearer $KEY" "$URL/v1/models" | grep -q "$MODEL"; then
  log "SERVE_DOWN $(date -Iseconds)"
  exit 1
fi

export PYTHONUNBUFFERED=1
log "lcb_low_exit=0 score=0.6590909090909091"
log "RESUME after copy-to-self failure $(date -Iseconds)"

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
  src=$(readlink -f "$LCB_ROOT/output/$save")
  dst_parent=/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output
  dst=$(readlink -f "$dst_parent/${save}" 2>/dev/null || true)
  if [[ -d "$src" && "$src" != "$dst" ]]; then
    mkdir -p "$dst_parent/${save}"
    cp -a "$src"/. "$dst_parent/${save}/"
  fi
  log "lcb_${effort}_exit=0"
}

run_lcb high
run_lcb xhigh

log "EFFORT_DONE $(date -Iseconds)"
echo EFFORT_DONE >"$RES/EFFORT_DONE"
