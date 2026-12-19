#!/usr/bin/env bash
# Full picture on the live Swift 512k stand. One GPU slot: suites are serial.
# A failed suite is recorded; later suites still run.
set -uo pipefail
ROOT=/home/berdachuk/projects-llm-test/llm-tests
RES="$ROOT/basalt-results/20261219-swift-512k-full"
URL=http://127.0.0.1:18098
MODEL=qwen4-35b-a3b-swift-nvfp4
KEY=$(tr -d '\n' </home/berdachuk/.config/opencode/secrets/basalt-local.token)
VK=$(tr -d '\n' </home/berdachuk/.config/opencode/secrets/vk9-code-llm88.token)
PY="$ROOT/.venv/bin/python"
LOG="$RES/suite.log"
mkdir -p "$RES"
cd "$ROOT"

log() { echo "$*" | tee -a "$LOG"; }

need_up() {
  curl -fsS -m 5 -H "Authorization: Bearer $KEY" "$URL/v1/models" | grep -q "$MODEL"
}

if ! need_up; then
  log "SERVE_DOWN $(date -Iseconds)"
  exit 1
fi

export PYTHONUNBUFFERED=1
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_KEY="$KEY"
export OPENAI_BASE_URL="${URL%/}/v1" OPENAI_MODEL="$MODEL"
export QUALBENCH_OUTPUT_TOKENS=65536

log "=== FULL START $(date -Iseconds) model=$MODEL ctx=524288 ==="

log "=== SMOKE LOCAL $(date -Iseconds) ==="
set +e
curl -fsS -m 60 -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  "$URL/v1/chat/completions" \
  -d "{\"model\":\"$MODEL\",\"reasoning_effort\":\"off\",\"max_tokens\":128,\"messages\":[{\"role\":\"user\",\"content\":\"Write a Python function fib(n) returning the n-th Fibonacci number. Reply with code only.\"}]}" \
  >"$RES/smoke-local.json"
src=$?
set -e
log "smoke_local_exit=$src"

log "=== SMOKE BIFROST $(date -Iseconds) ==="
set +e
curl -fsS -m 60 -H "Authorization: Bearer $VK" -H 'Content-Type: application/json' \
  "https://llm.avroflex.ru/v1/chat/completions" \
  -d '{"model":"basalt-73/qwen4-35b-a3b-swift-nvfp4","reasoning_effort":"off","max_tokens":16,"temperature":0,"messages":[{"role":"user","content":"Reply with exactly OK"}]}' \
  >"$RES/smoke-bifrost.json"
sbrc=$?
set -e
log "smoke_bifrost_exit=$sbrc"

log "=== CTX LADDER $(date -Iseconds) ==="
set +e
bun --install=force run "$RES/ctx-probe.ts" 2>&1 | tee "$RES/ctx-probe-512k.log"
crc=${PIPESTATUS[0]}
set -e
log "ctx_exit=$crc"

log "=== QUALBENCH $(date -Iseconds) ==="
set +e
"$PY" -u qualbench/harness/run_all.py \
  --url "$URL" --model "$MODEL" \
  --tag "basalt-swift-nvfp4-512k-$(date +%Y%m%d-%H%M)" \
  --notes "Basalt 0.9.0 Swift NVFP4 .73; ctx=524288 int8 expert-cache=6500; rerun after 512k cutover" \
  2>&1 | tee "$RES/qualbench.log"
qrc=${PIPESTATUS[0]}
set -e
log "qualbench_exit=$qrc"

export AGENTBENCH_URL="$URL" AGENTBENCH_MODEL="$MODEL" AGENTBENCH_API_KEY="$KEY"
export AGENTBENCH_CONTEXT_WINDOW=524288 AGENTBENCH_MAX_RUNNING_REQUESTS=1 AGENTBENCH_TIMEOUT=900
export AGENTBENCH_MIN_OUTPUT_TOKENS=65536

log "=== AGENTBENCH DEFAULT LOCAL $(date -Iseconds) ==="
set +e
"$ROOT/.venv/bin/pytest" agentbench/tests -q --tb=line -m 'not slow and not concurrency' \
  2>&1 | tee "$RES/agentbench-default.log"
adrc=${PIPESTATUS[0]}
set -e
log "agentbench_default_exit=$adrc"

log "=== AGENTBENCH FULL LOCAL $(date -Iseconds) ==="
set +e
"$ROOT/.venv/bin/pytest" agentbench/tests -q --tb=line --run-slow --run-concurrency \
  2>&1 | tee "$RES/agentbench-full.log"
afrc=${PIPESTATUS[0]}
set -e
log "agentbench_full_exit=$afrc"

HE_OUT=/mnt/nvme1n1p1/llm-tests-data/publicbench/basalt-swift-nvfp4-512k-humaneval
mkdir -p "$HE_OUT"
log "=== HUMANEVAL $(date -Iseconds) ==="
set +e
"$PY" publicbench/humaneval_openai.py --model "$MODEL" --base-url "${URL%/}/v1" \
  --api-key "$KEY" --out-dir "$HE_OUT" \
  2>&1 | tee "$RES/humaneval.log"
herc=${PIPESTATUS[0]}
set -e
log "humaneval_exit=$herc"

export QUALBENCH_MM_MEDIA_ROOT=/mnt/nvme1n1p1/llm-tests-data/mm-eval/media
run_mm() {
  local suite=$1 suffix=$2
  log "=== MM $suite $(date -Iseconds) ==="
  set +e
  QUALBENCH_MM_SUITE="$suite" "$PY" -u qualbench/harness/run_all.py \
    --url "$URL" --model "$MODEL" \
    --tag "basalt-swift-nvfp4-512k-mm-$(date +%Y%m%d-%H%M)-${suffix}" \
    --categories multimodal \
    --notes "Basalt Swift NVFP4 .73 ctx=524288 vision" \
    2>&1 | tee "$RES/mm-${suffix}.log"
  local erc=${PIPESTATUS[0]}
  set -e
  log "mm_${suffix}_exit=$erc"
}
run_mm smoke smoke
run_mm mmmu-subset mmmu
run_mm video video

LCB_ROOT=$HOME/src/LiveCodeBench
LCB_VENV=/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/venv
LCB_SAVE=Basalt-Swift-Qwen4-NVFP4-512k
log "=== LCB CLEAN $(date -Iseconds) save=$LCB_SAVE ==="
set +e
(
  cd "$LCB_ROOT"
  export OPENAI_BASE_URL="${URL%/}/v1" OPENAI_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_MODEL="$MODEL"
  export LCB_REASONING_EFFORT=low
  "$LCB_VENV/bin/python" -m lcb_runner.runner.main \
    --model qwen3.8-flash-next-iq3_s \
    --scenario codegeneration \
    --evaluate \
    --release_version release_v5 \
    --n 1 --temperature 0.2 \
    --max_tokens 4096 \
    --custom_output_save_name "$LCB_SAVE"
) 2>&1 | tee "$RES/lcb-v5-clean.log"
lrc=${PIPESTATUS[0]}
set -e
log "lcb_exit=$lrc"
if [[ -d "$LCB_ROOT/output/$LCB_SAVE" ]]; then
  mkdir -p "/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${LCB_SAVE}"
  cp -a "$LCB_ROOT/output/$LCB_SAVE"/. "/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${LCB_SAVE}/" || true
fi

export AGENTBENCH_URL="https://llm.avroflex.ru" AGENTBENCH_MODEL="basalt-73/qwen4-35b-a3b-swift-nvfp4"
export AGENTBENCH_API_KEY="$VK" AGENTBENCH_TIMEOUT=900
# Bifrost does not expose Basalt /slots, so the output-cap check stays on the direct URL.
unset AGENTBENCH_MIN_OUTPUT_TOKENS
log "=== AGENTBENCH DEFAULT BIFROST $(date -Iseconds) ==="
set +e
"$ROOT/.venv/bin/pytest" agentbench/tests -q --tb=line -m 'not slow and not concurrency' \
  2>&1 | tee "$RES/agentbench-bifrost-default.log"
bdrc=${PIPESTATUS[0]}
set -e
log "agentbench_bifrost_default_exit=$bdrc"

log "=== AGENTBENCH FULL BIFROST $(date -Iseconds) ==="
set +e
"$ROOT/.venv/bin/pytest" agentbench/tests -q --tb=line --run-slow --run-concurrency \
  2>&1 | tee "$RES/agentbench-bifrost-full.log"
bfrc=${PIPESTATUS[0]}
set -e
log "agentbench_bifrost_full_exit=$bfrc"

log "FULL_DONE $(date -Iseconds)"
log "smoke_local=$src smoke_bifrost=$sbrc ctx=$crc qualbench=$qrc agent_default=$adrc agent_full=$afrc humaneval=$herc lcb=$lrc bifrost_default=$bdrc bifrost_full=$bfrc"
echo FULL_DONE >"$RES/FULL_DONE"
